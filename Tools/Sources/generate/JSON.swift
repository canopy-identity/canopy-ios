import Foundation

/// A parsed JSON value that keeps what Foundation's parser throws away: the
/// order of an object's keys, and a number exactly as it was written.
///
/// The order matters twice over. Generated structs list their properties in
/// the order the OpenAPI document declares them, and the conformance file is
/// written back in the order Canopy published it, so that a diff of either is
/// a readable record of what changed rather than a reshuffle.
indirect enum JSON {
  case object([(key: String, value: JSON)])
  case array([JSON])
  case string(String)
  case number(String)
  case bool(Bool)
  case null

  /// The value under `key`, when this is an object that has it.
  subscript(key: String) -> JSON? {
    guard case .object(let members) = self else {
      return nil
    }

    return members.first { $0.key == key }?.value
  }
}

/// Why a document could not be read as JSON.
struct JSONSyntaxError: Error, CustomStringConvertible {
  let offset: Int
  let reason: String

  var description: String {
    "not valid JSON at byte \(offset): \(reason)"
  }
}

/// A strict JSON parser (RFC 8259) over UTF-8 bytes.
struct JSONParser {
  private let bytes: [UInt8]
  private var index = 0

  private init(_ bytes: [UInt8]) {
    self.bytes = bytes
  }

  static func parse(_ bytes: [UInt8]) throws -> JSON {
    var parser = JSONParser(bytes)
    let value = try parser.value()

    parser.skipWhitespace()

    if parser.index != bytes.count {
      throw parser.error("unexpected content after the value")
    }

    return value
  }

  private func error(_ reason: String) -> JSONSyntaxError {
    JSONSyntaxError(offset: index, reason: reason)
  }

  private mutating func skipWhitespace() {
    while index < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[index]) {
      index += 1
    }
  }

  private mutating func expect(_ byte: UInt8) throws {
    guard index < bytes.count, bytes[index] == byte else {
      throw error("expected \"\(Character(Unicode.Scalar(byte)))\"")
    }

    index += 1
  }

  private mutating func literal(_ word: String) -> Bool {
    let utf8 = Array(word.utf8)

    guard index + utf8.count <= bytes.count, Array(bytes[index..<index + utf8.count]) == utf8
    else {
      return false
    }

    index += utf8.count

    return true
  }

  private mutating func value() throws -> JSON {
    skipWhitespace()

    guard index < bytes.count else {
      throw error("unexpected end of input")
    }

    switch bytes[index] {
    case UInt8(ascii: "{"):
      return try object()
    case UInt8(ascii: "["):
      return try array()
    case UInt8(ascii: "\""):
      return .string(try string())
    case UInt8(ascii: "-"), UInt8(ascii: "0")...UInt8(ascii: "9"):
      return .number(try number())
    default:
      if literal("true") {
        return .bool(true)
      }

      if literal("false") {
        return .bool(false)
      }

      if literal("null") {
        return .null
      }

      throw error("unexpected character")
    }
  }

  private mutating func object() throws -> JSON {
    try expect(UInt8(ascii: "{"))
    var members: [(key: String, value: JSON)] = []

    skipWhitespace()

    if index < bytes.count, bytes[index] == UInt8(ascii: "}") {
      index += 1

      return .object(members)
    }

    while true {
      skipWhitespace()
      let key = try string()

      skipWhitespace()
      try expect(UInt8(ascii: ":"))
      members.append((key: key, value: try value()))
      skipWhitespace()

      if index < bytes.count, bytes[index] == UInt8(ascii: ",") {
        index += 1
        continue
      }

      try expect(UInt8(ascii: "}"))

      return .object(members)
    }
  }

  private mutating func array() throws -> JSON {
    try expect(UInt8(ascii: "["))
    var elements: [JSON] = []

    skipWhitespace()

    if index < bytes.count, bytes[index] == UInt8(ascii: "]") {
      index += 1

      return .array(elements)
    }

    while true {
      elements.append(try value())
      skipWhitespace()

      if index < bytes.count, bytes[index] == UInt8(ascii: ",") {
        index += 1
        continue
      }

      try expect(UInt8(ascii: "]"))

      return .array(elements)
    }
  }

  private mutating func number() throws -> String {
    let start = index

    if bytes[index] == UInt8(ascii: "-") {
      index += 1
    }

    guard digits() > 0 else {
      throw error("a number needs digits")
    }

    if index < bytes.count, bytes[index] == UInt8(ascii: ".") {
      index += 1

      guard digits() > 0 else {
        throw error("a fraction needs digits")
      }
    }

    if index < bytes.count, bytes[index] == UInt8(ascii: "e") || bytes[index] == UInt8(ascii: "E") {
      index += 1

      if index < bytes.count, bytes[index] == UInt8(ascii: "+") || bytes[index] == UInt8(ascii: "-")
      {
        index += 1
      }

      guard digits() > 0 else {
        throw error("an exponent needs digits")
      }
    }

    return String(decoding: bytes[start..<index], as: UTF8.self)
  }

  private mutating func digits() -> Int {
    let start = index

    while index < bytes.count, (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(bytes[index]) {
      index += 1
    }

    return index - start
  }

  private mutating func string() throws -> String {
    try expect(UInt8(ascii: "\""))
    var scalars = String.UnicodeScalarView()
    var run = index

    // Unescaped runs are copied as bytes and decoded together, so that a
    // multi-byte character survives intact.
    func flush(upTo end: Int) throws {
      guard run < end else {
        return
      }

      guard let text = String(bytes: bytes[run..<end], encoding: .utf8) else {
        throw error("a string is not valid UTF-8")
      }

      scalars.append(contentsOf: text.unicodeScalars)
    }

    while true {
      guard index < bytes.count else {
        throw error("a string is not closed")
      }

      let byte = bytes[index]

      if byte == UInt8(ascii: "\"") {
        try flush(upTo: index)
        index += 1

        return String(scalars)
      }

      if byte < 0x20 {
        throw error("a control character must be escaped")
      }

      if byte != UInt8(ascii: "\\") {
        index += 1
        continue
      }

      try flush(upTo: index)
      index += 1

      guard index < bytes.count else {
        throw error("an escape is not finished")
      }

      let escaped = bytes[index]
      index += 1

      switch escaped {
      case UInt8(ascii: "\""):
        scalars.append("\"")
      case UInt8(ascii: "\\"):
        scalars.append("\\")
      case UInt8(ascii: "/"):
        scalars.append("/")
      case UInt8(ascii: "b"):
        scalars.append("\u{08}")
      case UInt8(ascii: "f"):
        scalars.append("\u{0C}")
      case UInt8(ascii: "n"):
        scalars.append("\n")
      case UInt8(ascii: "r"):
        scalars.append("\r")
      case UInt8(ascii: "t"):
        scalars.append("\t")
      case UInt8(ascii: "u"):
        scalars.append(try unicodeEscape())
      default:
        throw error("an unknown escape")
      }

      run = index
    }
  }

  /// The scalar of a `\u` escape, joining a surrogate pair into one.
  private mutating func unicodeEscape() throws -> Unicode.Scalar {
    let first = try hexQuad()

    if (0xD800...0xDBFF).contains(first) {
      guard literal("\\u") else {
        throw error("a high surrogate is not followed by a low one")
      }

      let second = try hexQuad()

      guard (0xDC00...0xDFFF).contains(second) else {
        throw error("a high surrogate is not followed by a low one")
      }

      let combined = 0x10000 + ((first - 0xD800) << 10) + (second - 0xDC00)

      guard let scalar = Unicode.Scalar(combined) else {
        throw error("an invalid surrogate pair")
      }

      return scalar
    }

    guard let scalar = Unicode.Scalar(first) else {
      throw error("a lone surrogate")
    }

    return scalar
  }

  private mutating func hexQuad() throws -> UInt32 {
    guard index + 4 <= bytes.count,
      let value = UInt32(String(decoding: bytes[index..<index + 4], as: UTF8.self), radix: 16)
    else {
      throw error("a \\u escape needs four hex digits")
    }

    index += 4

    return value
  }
}

extension JSON {
  /// The value written as `JSON.stringify(value, null, 2)` writes it, plus a
  /// final newline: two-space indentation, `": "` after a key, and empty
  /// objects and arrays as `{}` and `[]`.
  ///
  /// Writing a fixed form means the committed bytes depend on the content
  /// alone, not on how the source was formatted: the published copy is
  /// compact, a local one may not be. It is also the form the JavaScript SDK
  /// commits, so the two repositories' copies of a file can be compared with
  /// `diff`.
  func formatted() -> String {
    var output = ""

    write(into: &output, depth: 0)
    output += "\n"

    return output
  }

  private func write(into output: inout String, depth: Int) {
    let inner = String(repeating: "  ", count: depth + 1)
    let outer = String(repeating: "  ", count: depth)

    switch self {
    case .object(let members):
      guard !members.isEmpty else {
        output += "{}"

        return
      }

      output += "{\n"

      for (offset, member) in members.enumerated() {
        output += inner + JSON.quoted(member.key) + ": "
        member.value.write(into: &output, depth: depth + 1)
        output += offset < members.count - 1 ? ",\n" : "\n"
      }

      output += outer + "}"
    case .array(let elements):
      guard !elements.isEmpty else {
        output += "[]"

        return
      }

      output += "[\n"

      for (offset, element) in elements.enumerated() {
        output += inner
        element.write(into: &output, depth: depth + 1)
        output += offset < elements.count - 1 ? ",\n" : "\n"
      }

      output += outer + "]"
    case .string(let text):
      output += JSON.quoted(text)
    case .number(let text):
      output += text
    case .bool(let flag):
      output += flag ? "true" : "false"
    case .null:
      output += "null"
    }
  }

  /// A string as `JSON.stringify` quotes it: the short escapes where JSON has
  /// one, `\u00XX` for any other control character, everything else as is.
  private static func quoted(_ text: String) -> String {
    var output = "\""

    for scalar in text.unicodeScalars {
      switch scalar {
      case "\"":
        output += "\\\""
      case "\\":
        output += "\\\\"
      case "\u{08}":
        output += "\\b"
      case "\u{0C}":
        output += "\\f"
      case "\n":
        output += "\\n"
      case "\r":
        output += "\\r"
      case "\t":
        output += "\\t"
      default:
        if scalar.value < 0x20 {
          let hex = String(scalar.value, radix: 16)

          output += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
        } else {
          output.unicodeScalars.append(scalar)
        }
      }
    }

    return output + "\""
  }
}
