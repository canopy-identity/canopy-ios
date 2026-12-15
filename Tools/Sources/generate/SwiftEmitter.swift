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
/// The listed schemas, and every schema they refer to through `$ref`, each
/// become a `Codable`, `Equatable`, `Sendable` struct, with no runtime library
/// behind them beyond the SDK's own `JSONValue` and `SignupAnswer`. The listed
/// ones come first, in the order listed, then those they refer to, in the
/// order they are reached.
///
/// A type is internal unless it is public: a schema named in `publicNames`,
/// or one a public schema refers to, is emitted `public`, with `public`
/// members and a documentation comment on each. Its Swift name is the one
/// `publicNames` gives, else the schema's name without its `ResponseDto` or
/// `Dto` suffix. A key and value that both end in `*` in `publicNames` are a
/// prefix rule: a public schema it does not name, whose name starts with the
/// key's prefix, takes the value's prefix in its place before the suffix is
/// dropped (`IdentityAuthTheme*` to `DirectAuthTheme*` names
/// `IdentityAuthThemeColorsDto` `DirectAuthThemeColors`); the longest prefix
/// that matches wins. An internal type is named after its schema without its
/// `Dto` suffix. Two schemas that would make the same name stop the generator:
/// give one a name in `publicNames`.
///
/// What it handles:
///
/// - an object schema with `properties` and `required`;
/// - properties of type `string`, `number` (`Double`), `integer` (`Int`),
///   `boolean` and `array`, a `$ref` to another schema, an `allOf` holding a
///   single `$ref` (how the document attaches a description or `nullable` to
///   a reference), and a `string` with an `enum`, alone or as an array's
///   items, which becomes a nested open type (below);
/// - an object property with `additionalProperties`: `true` and no
///   `properties` as `[String: JSONValue]` (internal types only), a string
///   schema as `[String: String]`, and a `oneOf` of string, number and boolean
///   as `[String: SignupAnswer]`, or `[String: SignupAnswer?]` when it is
///   `nullable`;
/// - `nullable`, and a property not in `required`, both as an optional;
/// - `description`, as a documentation comment; `example`, `default`,
///   `format`, `minItems`, `maxItems`, `minLength`, `maxLength` and `pattern`,
///   which say nothing about decoding, are ignored.
///
/// A string `enum` is never emitted as a Swift `enum`. A Swift enum refuses
/// to decode a value it does not list, so the day the API adds a value, every
/// response carrying it would fail to decode in apps already shipped. Instead
/// it becomes a `RawRepresentable` struct over `String` with one static
/// constant per value the document names: a value the document does not name
/// still decodes, and encodes back unchanged, and code compares against the
/// named constants as it would against enum cases; a value that is a Swift
/// keyword names its constant in backticks. Its name is the property's,
/// capitalized, without a final `s` when the property is an array, and `Kind`
/// for a property named `type`.
///
/// Anything else throws `UnsupportedSchema`.
struct SwiftEmitter {
  /// The keywords a schema may carry, beyond those that decide its type.
  private static let ignoredKeywords: Set<String> = [
    "description", "example", "default", "format", "minItems", "maxItems", "minLength",
    "maxLength", "pattern",
  ]

  /// Words written in capitals inside a Swift name, as the API Design
  /// Guidelines ask: `node_id` becomes `nodeID`, `jwks_uri` becomes `jwksURI`.
  private static let acronyms: Set<String> = ["id", "uri", "url"]

  private static let lineLength = 100

  private static let referencePrefix = "#/components/schemas/"

  let schemas: [(key: String, value: JSON)]
  /// Every schema emitted, in the order emitted.
  let order: [String]
  /// The Swift type name of each emitted schema.
  let names: [String: String]
  /// The schemas emitted as public types.
  let publicSchemas: Set<String>

  init(document: JSON, listed: [String], publicNames: [String: String]) throws {
    guard case .object(let schemas) = document["components"]?["schemas"] else {
      throw UnsupportedSchema(location: "document", reason: "it has no components.schemas")
    }

    self.schemas = schemas

    let lookup = Dictionary(
      schemas.map { ($0.key, $0.value) }, uniquingKeysWith: { first, _ in first })

    order = try Self.closure(of: listed, in: lookup)

    var exact: [String: String] = [:]
    var prefixes: [(from: String, to: String)] = []

    for (key, value) in publicNames {
      guard key.hasSuffix("*") || value.hasSuffix("*") else {
        exact[key] = value

        continue
      }

      guard key.hasSuffix("*"), value.hasSuffix("*"), key.count > 1, value.count > 1 else {
        throw UnsupportedSchema(
          location: key,
          reason: "a prefix rule in the public map ends both its key and its value with *"
        )
      }

      prefixes.append((String(key.dropLast()), String(value.dropLast())))
    }

    prefixes.sort { $0.from.count > $1.from.count }

    for name in exact.keys.sorted() where !order.contains(name) {
      throw UnsupportedSchema(
        location: name,
        reason: "named public, but no listed schema refers to it; list it in Tools/sources.json"
      )
    }

    publicSchemas = Set(try Self.closure(of: exact.keys.sorted(), in: lookup))

    for rule in prefixes
    where !publicSchemas.contains(where: { exact[$0] == nil && $0.hasPrefix(rule.from) }) {
      throw UnsupportedSchema(
        location: "\(rule.from)*",
        reason: "a prefix rule in the public map that names no public schema"
      )
    }

    var names: [String: String] = [:]
    var owners: [String: String] = [:]

    for schema in order {
      let name: String

      if let given = exact[schema] {
        name = given
      } else if publicSchemas.contains(schema) {
        var renamed = schema

        if let rule = prefixes.first(where: { schema.hasPrefix($0.from) }) {
          renamed = rule.to + schema.dropFirst(rule.from.count)
        }

        if renamed.hasSuffix("ResponseDto") {
          name = String(renamed.dropLast("ResponseDto".count))
        } else {
          name = Self.typeName(renamed)
        }
      } else {
        name = Self.typeName(schema)
      }

      if let other = owners[name] {
        throw UnsupportedSchema(
          location: schema,
          reason: "makes the Swift name \(name), as \(other) does; give one a name in the "
            + "public map of Tools/sources.json"
        )
      }

      owners[name] = schema
      names[schema] = name
    }

    self.names = names
  }

  /// A schema's name without its `Dto` suffix.
  static func typeName(_ schema: String) -> String {
    schema.hasSuffix("Dto") ? String(schema.dropLast(3)) : schema
  }

  /// `roots` and every schema they refer to, in the order reached, breadth
  /// first, each property in the order the document declares it.
  private static func closure(of roots: [String], in lookup: [String: JSON]) throws -> [String] {
    var order: [String] = []
    var queue = roots
    var index = 0

    while index < queue.count {
      let name = queue[index]

      index += 1

      if order.contains(name) {
        continue
      }

      guard let schema = lookup[name] else {
        throw UnsupportedSchema(location: name, reason: "no schema of this name in the document")
      }

      order.append(name)
      queue += try references(in: schema, at: name)
    }

    return order
  }

  private static func references(in value: JSON, at location: String) throws -> [String] {
    switch value {
    case .object(let members):
      var found: [String] = []

      for (key, member) in members {
        if key == "$ref", case .string(let reference) = member {
          guard reference.hasPrefix(referencePrefix) else {
            throw UnsupportedSchema(
              location: location, reason: "a $ref outside components.schemas")
          }

          found.append(String(reference.dropFirst(referencePrefix.count)))
        } else {
          found += try references(in: member, at: location)
        }
      }

      return found
    case .array(let elements):
      return try elements.flatMap { try references(in: $0, at: location) }
    default:
      return []
    }
  }

  /// Every emitted schema as Swift, after `header`.
  func emit(header: String) throws -> String {
    var declarations: [String] = []

    for name in order {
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
    let isPublic = publicSchemas.contains(name)
    let access = isPublic ? "public " : ""
    let typeName = names[name] ?? Self.typeName(name)
    var lines: [String] = []
    var nested: [[String]] = []
    var nestedNames: Set<String> = []
    var codingKeys: [String] = []

    lines += Self.documentation(Self.description(of: schema), indent: "")
    lines += Self.documentation(
      "The OpenAPI schema `\(name)`.", indent: "", separated: !lines.isEmpty)
    lines.append("\(access)struct \(typeName): Codable, Equatable, Sendable {")

    for (key, property) in properties {
      let location = "\(name).\(key)"
      let swiftName = try Self.swiftName(key, at: location)
      let capitalized = Self.nestedName(for: swiftName)
      var swiftType: String

      if property["enum"] != nil {
        guard nestedNames.insert(capitalized).inserted else {
          throw UnsupportedSchema(location: location, reason: "a second nested type \(capitalized)")
        }

        nested.append(
          try openStringDeclaration(
            name: capitalized, schema: property, at: location, isPublic: isPublic))
        swiftType = capitalized
      } else if case .string("array") = property["type"], let items = property["items"],
        items["enum"] != nil
      {
        let nestedName = Self.nestedName(
          for: swiftName.hasSuffix("s") ? String(swiftName.dropLast()) : swiftName)

        guard nestedNames.insert(nestedName).inserted else {
          throw UnsupportedSchema(location: location, reason: "a second nested type \(nestedName)")
        }

        try Self.allowOnly(["type", "items", "nullable"], in: property, at: location)
        nested.append(
          try openStringDeclaration(
            name: nestedName, schema: items, at: "\(location)[]", isPublic: isPublic))
        swiftType = "[\(nestedName)]"
      } else {
        swiftType = try type(of: property, at: location, nullable: true, isPublic: isPublic)
      }

      if case .bool(true) = property["nullable"] {
        swiftType += "?"
      } else if !required.contains(key) {
        swiftType += "?"
      }

      lines += Self.documentation(
        Self.description(of: property)
          ?? (isPublic ? "The `\(key)` the API sends." : nil),
        indent: "  "
      )
      lines.append("  \(access)let \(swiftName): \(swiftType)")
      codingKeys.append(Self.codingKey(swiftName, for: key))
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

  private func openStringDeclaration(
    name: String, schema: JSON, at location: String, isPublic: Bool
  )
    throws -> [String]
  {
    try Self.allowOnly(["type", "enum", "nullable"], in: schema, at: location)

    guard case .string("string") = schema["type"] else {
      throw UnsupportedSchema(location: location, reason: "only a string enum is handled")
    }

    let access = isPublic ? "public " : ""
    let values = try Self.strings(schema["enum"] ?? .null, at: "\(location).enum")
    var lines = [
      "  /// An open set of values: those the document names are the constants below,",
      "  /// and any other value the API sends still decodes, as itself.",
      "  \(access)struct \(name): RawRepresentable, Codable, Equatable, Hashable, Sendable {",
    ]

    for value in values {
      let constantName = try Self.swiftName(value, at: "\(location).enum")

      if isPublic {
        lines.append("    /// `\(value)`.")
      }

      lines.append("    \(access)static let \(constantName) = \(name)(rawValue: \"\(value)\")")
    }

    lines.append("")

    if isPublic {
      lines.append("    /// The value as the API sends it.")
    }

    lines.append("    \(access)let rawValue: String")

    if isPublic {
      lines.append("")
      lines.append("    /// A value as the API sends it, whether or not a constant above names it.")
      lines.append("    public init(rawValue: String) {")
      lines.append("      self.rawValue = rawValue")
      lines.append("    }")
    }

    lines.append("  }")

    return lines
  }

  /// The Swift type of a property or an array's items, when it is not an
  /// enum. `nullable` is handled on a property only; the optional it makes is
  /// added by the caller.
  private func type(of schema: JSON, at location: String, nullable: Bool, isPublic: Bool) throws
    -> String
  {
    let nullableKeyword: Set<String> = nullable ? ["nullable"] : []

    if case .string(let reference) = schema["$ref"] {
      try Self.allowOnly(["$ref"], in: schema, at: location)

      let target = String(reference.dropFirst(Self.referencePrefix.count))

      guard let name = names[target] else {
        throw UnsupportedSchema(location: location, reason: "refers to \(target), not emitted")
      }

      return name
    }

    if case .array(let parts) = schema["allOf"] {
      try Self.allowOnly(Set(["allOf", "type"]).union(nullableKeyword), in: schema, at: location)

      if let declared = schema["type"], case .string("object") = declared {
        // A reference's type, said again.
      } else if schema["type"] != nil {
        throw UnsupportedSchema(location: location, reason: "an allOf of a type other than object")
      }

      guard parts.count == 1, let only = parts.first, only["$ref"] != nil else {
        throw UnsupportedSchema(
          location: location, reason: "an allOf is handled only around a single $ref")
      }

      return try type(of: only, at: location, nullable: false, isPublic: isPublic)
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

      return "[\(try type(of: items, at: "\(location)[]", nullable: false, isPublic: isPublic))]"
    case .string("object"):
      try Self.allowOnly(
        Set(["type", "additionalProperties"]).union(nullableKeyword), in: schema, at: location)

      return try mapType(of: schema["additionalProperties"], at: location, isPublic: isPublic)
    default:
      throw UnsupportedSchema(location: location, reason: "a schema of this type is not handled")
    }
  }

  /// The Swift type of an object whose fields the document does not name, from
  /// what its `additionalProperties` says each value is.
  private func mapType(of values: JSON?, at location: String, isPublic: Bool) throws -> String {
    switch values {
    case .bool(true):
      guard !isPublic else {
        throw UnsupportedSchema(
          location: location, reason: "a free-form object in a public schema is not handled")
      }

      return "[String: JSONValue]"
    case .some(let schema) where schema["type"] != nil:
      try Self.allowOnly(["type"], in: schema, at: "\(location){}")

      guard case .string("string") = schema["type"] else {
        throw UnsupportedSchema(
          location: "\(location){}", reason: "only string values are handled by type")
      }

      return "[String: String]"
    case .some(let schema) where schema["oneOf"] != nil:
      try Self.allowOnly(["oneOf", "nullable"], in: schema, at: "\(location){}")

      guard case .array(let variants) = schema["oneOf"] else {
        throw UnsupportedSchema(location: "\(location){}", reason: "a oneOf must be an array")
      }

      var types: [String] = []

      for variant in variants {
        try Self.allowOnly(["type"], in: variant, at: "\(location){}")

        guard case .string(let type) = variant["type"] else {
          throw UnsupportedSchema(location: "\(location){}", reason: "a oneOf variant with no type")
        }

        types.append(type)
      }

      guard types.sorted() == ["boolean", "number", "string"] else {
        throw UnsupportedSchema(
          location: "\(location){}",
          reason: "a oneOf is handled only as one of string, number and boolean"
        )
      }

      if case .bool(true) = schema["nullable"] {
        return "[String: SignupAnswer?]"
      }

      return "[String: SignupAnswer]"
    default:
      throw UnsupportedSchema(
        location: location,
        reason: "an inline object is handled only with additionalProperties"
      )
    }
  }

  /// The name of the open type a property's `enum` becomes: the property's
  /// name, capitalized. `Type` cannot name a member type in Swift, so a
  /// property named `type` makes `Kind`.
  private static func nestedName(for swiftName: String) -> String {
    let bare = swiftName.filter { $0 != "`" }
    let capitalized = String(bare.prefix(1)).uppercased() + bare.dropFirst()

    return capitalized == "Type" ? "Kind" : capitalized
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

  /// A JSON name or value as a lower camel case Swift name: `end_session_endpoint`
  /// becomes `endSessionEndpoint`, and `sans-serif` becomes `sansSerif`. A name
  /// already in camel case is kept.
  private static func swiftName(_ name: String, at location: String) throws -> String {
    let words = name.split(omittingEmptySubsequences: false) { $0 == "_" || $0 == "-" }
      .map(String.init)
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

    guard isIdentifier, !["Any", "Self", "Type"].contains(result) else {
      throw UnsupportedSchema(location: location, reason: "\"\(name)\" does not make a Swift name")
    }

    // A keyword names a member in backticks: `internal`, a transport.
    return swiftKeywords.contains(result) ? "`\(result)`" : result
  }

  /// Keywords that cannot name a property or a constant without backticks.
  private static let swiftKeywords: Set<String> = [
    "associatedtype", "case", "class", "default", "deinit", "enum", "extension", "func",
    "import", "init", "inout", "internal", "let", "operator", "private", "protocol", "public",
    "repeat", "return", "self", "static", "struct", "subscript", "super", "switch", "throw",
    "true", "false", "try", "typealias", "var", "where", "while", "for", "if", "in", "is",
    "nil", "as", "break", "continue", "defer", "do", "else", "fallthrough", "guard",
  ]

  /// A `CodingKeys` case, its raw value on a line of its own when the case does not fit the
  /// line length, as `swift format` breaks it.
  private static func codingKey(_ swiftName: String, for key: String) -> String {
    guard swiftName != key else {
      return "    case \(swiftName)"
    }

    let line = "    case \(swiftName) = \"\(key)\""

    guard line.count > lineLength else {
      return line
    }

    return "    case \(swiftName) =\n      \"\(key)\""
  }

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
