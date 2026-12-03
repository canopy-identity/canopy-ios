import Foundation

/// Any JSON value, for the parts of an answer the SDK reads loosely: a token's claims and an
/// error body whose shape is not guaranteed.
enum JSONValue: Sendable, Equatable, Codable {
  case null
  case bool(Bool)
  case number(Double)
  case string(String)
  case array([JSONValue])
  case object([String: JSONValue])

  init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()

    if container.decodeNil() {
      self = .null
    } else if let value = try? container.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? container.decode(Double.self) {
      self = .number(value)
    } else if let value = try? container.decode(String.self) {
      self = .string(value)
    } else if let value = try? container.decode([JSONValue].self) {
      self = .array(value)
    } else {
      self = .object(try container.decode([String: JSONValue].self))
    }
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()

    switch self {
    case .null:
      try container.encodeNil()
    case .bool(let value):
      try container.encode(value)
    case .number(let value):
      try container.encode(value)
    case .string(let value):
      try container.encode(value)
    case .array(let value):
      try container.encode(value)
    case .object(let value):
      try container.encode(value)
    }
  }

  /// The value of `key` when this is an object.
  subscript(key: String) -> JSONValue? {
    if case .object(let object) = self {
      return object[key]
    }

    return nil
  }

  var stringValue: String? {
    if case .string(let value) = self {
      return value
    }

    return nil
  }

  var numberValue: Double? {
    if case .number(let value) = self {
      return value
    }

    return nil
  }

  var boolValue: Bool? {
    if case .bool(let value) = self {
      return value
    }

    return nil
  }

  /// The strings of an array, or `nil` when this is not an array of strings only.
  var stringArray: [String]? {
    guard case .array(let values) = self else {
      return nil
    }

    let strings = values.compactMap(\.stringValue)

    return strings.count == values.count ? strings : nil
  }

  /// The value parsed from JSON text, or `nil` when the text is not JSON.
  static func parse(_ data: Data) -> JSONValue? {
    try? JSONDecoder().decode(JSONValue.self, from: data)
  }
}
