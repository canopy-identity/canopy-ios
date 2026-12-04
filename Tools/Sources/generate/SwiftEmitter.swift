/// A construct in the OpenAPI document that this generator does not handle.
///
/// The generator only knows the shapes the listed schemas use. Anything else
/// stops it, naming where, rather than emitting a type that decodes something
/// other than what the API sends.
struct UnsupportedSchema: Error, CustomStringConvertible {
  let location: String
  let reason: String

  var description: String {
    "\(location): \(reason)"
  }
}

/// Writes plain Swift types for named schemas of an OpenAPI 3.0 document.
///
/// Each schema becomes an internal `Codable`, `Equatable`, `Sendable` struct
/// named after the schema without its `Dto` suffix, with no runtime library
/// behind it beyond the SDK's own `JSONValue`. What it handles:
///
/// - an object schema with `properties` and `required`;
/// - properties of type `string`, `number` (`Double`), `integer` (`Int`),
///   `boolean` and `array`, a `$ref` to another listed schema, and a `string`
///   with an `enum`, which becomes a nested open type (below);
/// - a free-form object property (`type: object` with
///   `additionalProperties: true` and no `properties`), whose fields the
///   document does not name, as `[String: JSONValue]`;
/// - `nullable`, and a property not in `required`, both as an optional;
/// - `description`, as a documentation comment; `example`, `minItems` and
///   `maxItems`, which say nothing about decoding, are ignored.
///
/// A string `enum` is never emitted as a Swift `enum`. A Swift enum refuses
/// to decode a value it does not list, so the day the API adds a value, every
/// response carrying it would fail to decode in apps already shipped. Instead
/// it becomes a `RawRepresentable` struct over `String` with one static
/// constant per value the document names: a value the document does not name
/// still decodes, and encodes back unchanged, and code compares against the
/// named constants as it would against enum cases.
///
/// Anything else throws `UnsupportedSchema`.
struct SwiftEmitter {
  /// The keywords a schema may carry, beyond those that decide its type.
  private static let ignoredKeywords: Set<String> = [
    "description", "example", "minItems", "maxItems",
  ]

  /// Words written in capitals inside a Swift name, as the API Design
  /// Guidelines ask: `node_id` becomes `nodeID`, `jwks_uri` becomes `jwksURI`.
  private static let acronyms: Set<String> = ["id", "uri", "url"]

  private static let lineLength = 100

  let schemas: [(key: String, value: JSON)]
  let listed: [String]

  init(document: JSON, listed: [String]) throws {
    guard case .object(let schemas) = document["components"]?["schemas"] else {
      throw UnsupportedSchema(location: "document", reason: "it has no components.schemas")
    }

    self.schemas = schemas
    self.listed = listed
  }

  /// The Swift type name for a schema.
  static func typeName(_ schema: String) -> String {
    schema.hasSuffix("Dto") ? String(schema.dropLast(3)) : schema
  }

  /// Every listed schema as Swift, in the order listed, after `header`.
  func emit(header: String) throws -> String {
    var declarations: [String] = []

    for name in listed {
      guard let schema = schemas.first(where: { $0.key == name })?.value else {
        throw UnsupportedSchema(location: name, reason: "no schema of this name in the document")
      }

      declarations.append(try structDeclaration(name: name, schema: schema))
    }

    return header + declarations.joined(separator: "\n")
  }

  private func structDeclaration(name: String, schema: JSON) throws -> String {
    try Self.allowOnly(["type", "properties", "required"], in: schema, at: name)

    guard case .string("object") = schema["type"],
      case .object(let properties) = schema["properties"]
    else {
      throw UnsupportedSchema(
        location: name, reason: "only an object schema with properties is handled")
    }

    let required = try Self.strings(schema["required"] ?? .array([]), at: "\(name).required")
    let typeName = Self.typeName(name)
    var lines: [String] = []
    var nested: [[String]] = []
    var codingKeys: [String] = []

    lines += Self.documentation(Self.description(of: schema), indent: "")
    lines += Self.documentation(
      "The OpenAPI schema `\(name)`.", indent: "", separated: !lines.isEmpty)
    lines.append("struct \(typeName): Codable, Equatable, Sendable {")

    for (key, property) in properties {
      let location = "\(name).\(key)"
      let swiftName = try Self.swiftName(key, at: location)
      var swiftType: String

      if property["enum"] != nil {
        let nestedName = String(swiftName.prefix(1)).uppercased() + swiftName.dropFirst()

        nested.append(try openStringDeclaration(name: nestedName, schema: property, at: location))
        swiftType = nestedName
      } else {
        swiftType = try type(of: property, at: location, nullable: true)
      }

      if case .bool(true) = property["nullable"] {
        swiftType += "?"
      } else if !required.contains(key) {
        swiftType += "?"
      }

      lines += Self.documentation(Self.description(of: property), indent: "  ")
      lines.append("  let \(swiftName): \(swiftType)")
      codingKeys.append(
        swiftName == key ? "    case \(swiftName)" : "    case \(swiftName) = \"\(key)\"")
    }

    for declaration in nested {
      lines.append("")
      lines += declaration
    }

    lines.append("")
    lines.append("  enum CodingKeys: String, CodingKey {")
    lines += codingKeys
    lines.append("  }")
    lines.append("}")

    return lines.joined(separator: "\n") + "\n"
  }

  private func openStringDeclaration(name: String, schema: JSON, at location: String) throws
    -> [String]
  {
    try Self.allowOnly(["type", "enum", "nullable"], in: schema, at: location)

    guard case .string("string") = schema["type"] else {
      throw UnsupportedSchema(location: location, reason: "only a string enum is handled")
    }

    let values = try Self.strings(schema["enum"] ?? .null, at: "\(location).enum")
    var lines = [
      "  /// An open set of values: those the document names are the constants below,",
      "  /// and any other value the API sends still decodes, as itself.",
      "  struct \(name): RawRepresentable, Codable, Equatable, Hashable, Sendable {",
    ]

    for value in values {
      let constantName = try Self.swiftName(value, at: "\(location).enum")

      lines.append("    static let \(constantName) = \(name)(rawValue: \"\(value)\")")
    }

    lines.append("")
    lines.append("    let rawValue: String")
    lines.append("  }")

    return lines
  }

  /// The Swift type of a property or an array's items, when it is not an
  /// enum. `nullable` is handled on a property only; the optional it makes is
  /// added by the caller.
  private func type(of schema: JSON, at location: String, nullable: Bool) throws -> String {
    let nullableKeyword: Set<String> = nullable ? ["nullable"] : []

    if case .string(let reference) = schema["$ref"] {
      try Self.allowOnly(["$ref"], in: schema, at: location)

      let prefix = "#/components/schemas/"

      guard reference.hasPrefix(prefix) else {
        throw UnsupportedSchema(location: location, reason: "a $ref outside components.schemas")
      }

      let target = String(reference.dropFirst(prefix.count))

      guard listed.contains(target) else {
        throw UnsupportedSchema(
          location: location,
          reason: "refers to \(target), which is not listed; add it to Tools/sources.json"
        )
      }

      return Self.typeName(target)
    }

    if schema["enum"] != nil {
      throw UnsupportedSchema(location: location, reason: "an enum is handled only as a property")
    }

    switch schema["type"] {
    case .string("string"):
      try Self.allowOnly(Set(["type"]).union(nullableKeyword), in: schema, at: location)

      return "String"
    case .string("number"):
      try Self.allowOnly(Set(["type"]).union(nullableKeyword), in: schema, at: location)

      return "Double"
    case .string("integer"):
      try Self.allowOnly(Set(["type"]).union(nullableKeyword), in: schema, at: location)

      return "Int"
    case .string("boolean"):
      try Self.allowOnly(Set(["type"]).union(nullableKeyword), in: schema, at: location)

      return "Bool"
    case .string("array"):
      try Self.allowOnly(Set(["type", "items"]).union(nullableKeyword), in: schema, at: location)

      guard let items = schema["items"] else {
        throw UnsupportedSchema(location: location, reason: "an array without items")
      }

      return "[\(try type(of: items, at: "\(location)[]", nullable: false))]"
    case .string("object"):
      try Self.allowOnly(
        Set(["type", "additionalProperties"]).union(nullableKeyword), in: schema, at: location)

      guard case .bool(true) = schema["additionalProperties"] else {
        throw UnsupportedSchema(
          location: location,
          reason: "an inline object is handled only with additionalProperties: true"
        )
      }

      return "[String: JSONValue]"
    default:
      throw UnsupportedSchema(location: location, reason: "a schema of this type is not handled")
    }
  }

  /// Throws when `schema` carries a keyword outside `allowed` and the ignored
  /// ones: a keyword this generator does not know may change what the API
  /// sends, so it is not passed over in silence.
  private static func allowOnly(_ allowed: Set<String>, in schema: JSON, at location: String) throws
  {
    guard case .object(let members) = schema else {
      throw UnsupportedSchema(location: location, reason: "a schema must be an object")
    }

    for (key, _) in members where !allowed.contains(key) && !ignoredKeywords.contains(key) {
      throw UnsupportedSchema(location: location, reason: "the keyword \"\(key)\" is not handled")
    }
  }

  private static func strings(_ value: JSON, at location: String) throws -> [String] {
    guard case .array(let elements) = value else {
      throw UnsupportedSchema(location: location, reason: "expected an array of strings")
    }

    return try elements.map { element in
      guard case .string(let text) = element else {
        throw UnsupportedSchema(location: location, reason: "expected an array of strings")
      }

      return text
    }
  }

  private static func description(of schema: JSON) -> String? {
    guard case .string(let text) = schema["description"] else {
      return nil
    }

    return text
  }

  /// A JSON name as a lower camel case Swift name: `end_session_endpoint`
  /// becomes `endSessionEndpoint`. A name already in camel case is kept.
  private static func swiftName(_ name: String, at location: String) throws -> String {
    let words = name.split(separator: "_", omittingEmptySubsequences: false).map(String.init)
    var result = ""

    for (offset, word) in words.enumerated() {
      if offset == 0 {
        result += word
      } else if acronyms.contains(word) {
        result += word.uppercased()
      } else {
        result += word.prefix(1).uppercased() + word.dropFirst()
      }
    }

    let isIdentifier =
      result.first.map { $0.isASCII && ($0.isLetter || $0 == "_") } == true
      && result.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }

    guard isIdentifier, !swiftKeywords.contains(result) else {
      throw UnsupportedSchema(location: location, reason: "\"\(name)\" does not make a Swift name")
    }

    return result
  }

  /// Keywords that cannot name a property or an enum case without backticks.
  private static let swiftKeywords: Set<String> = [
    "associatedtype", "case", "class", "default", "deinit", "enum", "extension", "func",
    "import", "init", "inout", "internal", "let", "operator", "private", "protocol", "public",
    "repeat", "return", "self", "static", "struct", "subscript", "super", "switch", "throw",
    "true", "false", "try", "typealias", "var", "where", "while", "for", "if", "in", "is",
    "nil", "as", "break", "continue", "defer", "do", "else", "fallthrough", "guard", "Any",
    "Self", "Type",
  ]

  /// A description as `///` lines, wrapped to fit the line length.
  private static func documentation(_ text: String?, indent: String, separated: Bool = false)
    -> [String]
  {
    guard let text, !text.isEmpty else {
      return []
    }

    let prefix = indent + "/// "
    let width = lineLength - prefix.count
    var lines: [String] = separated ? [indent + "///"] : []

    for paragraph in text.split(separator: "\n", omittingEmptySubsequences: false) {
      var line = ""

      for word in paragraph.split(separator: " ") {
        if !line.isEmpty, line.count + 1 + word.count > width {
          lines.append(prefix + line)
          line = ""
        }

        line += line.isEmpty ? String(word) : " " + word
      }

      lines.append(line.isEmpty ? indent + "///" : prefix + line)
    }

    return lines
  }
}
