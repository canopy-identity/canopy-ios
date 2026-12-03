import Foundation

/// A JSON value that keeps an object's keys in the order they were written. The conformance
/// format encodes a token's claims "in the order the case writes them", which a dictionary
/// cannot keep. Two values compare equal regardless of key order.
enum JSON: Sendable, CustomStringConvertible {
  case null
  case bool(Bool)
  case number(Double)
  case string(String)
  case array([JSON])
  case object([Member])

  struct Member: Sendable {
    let key: String
    let value: JSON
  }

  subscript(key: String) -> JSON? {
    if case .object(let members) = self {
      return members.first { $0.key == key }?.value
    }

    return nil
  }

  var string: String? {
    if case .string(let value) = self {
      return value
    }

    return nil
  }

  var array: [JSON]? {
    if case .array(let value) = self {
      return value
    }

    return nil
  }

  var members: [Member]? {
    if case .object(let value) = self {
      return value
    }

    return nil
  }

  var keys: [String] { members?.map(\.key) ?? [] }

  static func object(_ pairs: KeyValuePairs<String, JSON>) -> JSON {
    .object(pairs.map { Member(key: $0.key, value: $0.value) })
  }

  /// The value as compact JSON text, keys in their order.
  var description: String {
    switch self {
    case .null:
      return "null"
    case .bool(let value):
      return value ? "true" : "false"
    case .number(let value):
      if value.rounded() == value, abs(value) < 1e15 {
        return String(Int64(value))
      }

      return String(value)
    case .string(let value):
      return JSON.quote(value)
    case .array(let values):
      return "[" + values.map(\.description).joined(separator: ",") + "]"
    case .object(let members):
      return "{" + members.map { "\(JSON.quote($0.key)):\($0.value)" }.joined(separator: ",")
        + "}"
    }
  }

  private static func quote(_ value: String) -> String {
    var out = "\""

    for scalar in value.unicodeScalars {
      switch scalar {
      case "\"":
        out += "\\\""
      case "\\":
        out += "\\\\"
      case "\n":
        out += "\\n"
      case "\r":
        out += "\\r"
      case "\t":
        out += "\\t"
      default:
        if scalar.value < 0x20 {
          out += String(format: "\\u%04x", scalar.value)
        } else {
          out.unicodeScalars.append(scalar)
        }
      }
    }

    return out + "\""
  }
}

extension JSON: Equatable {
  static func == (lhs: JSON, rhs: JSON) -> Bool {
    switch (lhs, rhs) {
    case (.null, .null):
      return true
    case (.bool(let a), .bool(let b)):
      return a == b
    case (.number(let a), .number(let b)):
      return a == b
    case (.string(let a), .string(let b)):
      return a == b
    case (.array(let a), .array(let b)):
      return a == b
    case (.object(let a), .object(let b)):
      guard a.count == b.count else {
        return false
      }

      return a.allSatisfy { member in rhs[member.key] == member.value }
    default:
      return false
    }
  }
}

/// A plain recursive-descent JSON reader, for the conformance cases and for the bodies the SDK
/// sends.
struct JSONReader {
  struct Failure: Error, CustomStringConvertible {
    let description: String
  }

  private let bytes: [UInt8]
  private var index = 0

  static func parse(_ data: Data) throws -> JSON {
    var reader = JSONReader(bytes: Array(data))
    let value = try reader.value()

    reader.skipSpace()

    guard reader.index == reader.bytes.count else {
      throw Failure(description: "Text after the JSON value at \(reader.index).")
    }

    return value
  }

  static func parse(_ text: String) throws -> JSON {
    try parse(Data(text.utf8))
  }

  private init(bytes: [UInt8]) {
    self.bytes = bytes
  }

  private mutating func skipSpace() {
    while index < bytes.count, [0x20, 0x0A, 0x0D, 0x09].contains(bytes[index]) {
      index += 1
    }
  }

  private mutating func value() throws -> JSON {
    skipSpace()

    guard index < bytes.count else {
      throw Failure(description: "Unexpected end of JSON.")
    }

    switch bytes[index] {
    case UInt8(ascii: "{"):
      return try object()
    case UInt8(ascii: "["):
      return try array()
    case UInt8(ascii: "\""):
      return .string(try string())
    case UInt8(ascii: "t"):
      try literal("true")

      return .bool(true)
    case UInt8(ascii: "f"):
      try literal("false")

      return .bool(false)
    case UInt8(ascii: "n"):
      try literal("null")

      return .null
    default:
      return try number()
    }
  }

  private mutating func literal(_ word: String) throws {
    let expected = Array(word.utf8)

    guard index + expected.count <= bytes.count,
      Array(bytes[index..<index + expected.count]) == expected
    else {
      throw Failure(description: "Expected \(word) at \(index).")
    }

    index += expected.count
  }

  private mutating func object() throws -> JSON {
    var members: [JSON.Member] = []

    index += 1
    skipSpace()

    if index < bytes.count, bytes[index] == UInt8(ascii: "}") {
      index += 1

      return .object(members)
    }

    while true {
      skipSpace()

      let key = try string()

      skipSpace()
      try expect(":")
      members.append(JSON.Member(key: key, value: try value()))
      skipSpace()

      if try separatorEnds("}") {
        return .object(members)
      }
    }
  }

  private mutating func array() throws -> JSON {
    var values: [JSON] = []

    index += 1
    skipSpace()

    if index < bytes.count, bytes[index] == UInt8(ascii: "]") {
      index += 1

      return .array(values)
    }

    while true {
      values.append(try value())
      skipSpace()

      if try separatorEnds("]") {
        return .array(values)
      }
    }
  }

  /// Read a `,` (more follows) or `close` (the container ends).
  private mutating func separatorEnds(_ close: Character) throws -> Bool {
    guard index < bytes.count else {
      throw Failure(description: "Unexpected end of JSON.")
    }

    let byte = bytes[index]

    index += 1

    if byte == UInt8(ascii: ",") {
      return false
    }

    if let ascii = close.asciiValue, byte == ascii {
      return true
    }

    throw Failure(description: "Expected , or \(close) at \(index - 1).")
  }

  private mutating func expect(_ character: Character) throws {
    guard index < bytes.count, let ascii = character.asciiValue, bytes[index] == ascii else {
      throw Failure(description: "Expected \(character) at \(index).")
    }

    index += 1
  }

  private mutating func string() throws -> String {
    try expect("\"")

    var scalars = String.UnicodeScalarView()
    var raw: [UInt8] = []

    func flush() throws {
      if raw.isEmpty {
        return
      }

      guard let text = String(bytes: raw, encoding: .utf8) else {
        throw Failure(description: "A string is not UTF-8.")
      }

      scalars.append(contentsOf: text.unicodeScalars)
      raw = []
    }

    while index < bytes.count {
      let byte = bytes[index]

      index += 1

      if byte == UInt8(ascii: "\"") {
        try flush()

        return String(scalars)
      }

      if byte != UInt8(ascii: "\\") {
        raw.append(byte)
        continue
      }

      try flush()

      guard index < bytes.count else {
        break
      }

      let escape = bytes[index]

      index += 1

      switch escape {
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
        throw Failure(description: "Unknown escape at \(index - 1).")
      }
    }

    throw Failure(description: "Unterminated string.")
  }

  private mutating func hex4() throws -> UInt32 {
    guard index + 4 <= bytes.count,
      let text = String(bytes: bytes[index..<index + 4], encoding: .ascii),
      let value = UInt32(text, radix: 16)
    else {
      throw Failure(description: "Bad \\u escape at \(index).")
    }

    index += 4

    return value
  }

  private mutating func unicodeEscape() throws -> Unicode.Scalar {
    let high = try hex4()

    if (0xD800...0xDBFF).contains(high) {
      try literal("\\u")

      let low = try hex4()
      let combined = 0x10000 + ((high - 0xD800) << 10) + (low - 0xDC00)

      if let scalar = Unicode.Scalar(combined) {
        return scalar
      }
    } else if let scalar = Unicode.Scalar(high) {
      return scalar
    }

    throw Failure(description: "Bad \\u escape.")
  }

  private mutating func number() throws -> JSON {
    let start = index

    while index < bytes.count, "+-0123456789.eE".utf8.contains(bytes[index]) {
      index += 1
    }

    guard let text = String(bytes: bytes[start..<index], encoding: .ascii),
      let value = Double(text)
    else {
      throw Failure(description: "Bad number at \(start).")
    }

    return .number(value)
  }
}
