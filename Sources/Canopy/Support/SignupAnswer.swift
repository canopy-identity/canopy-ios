import Foundation

/// An answer to one of the Environment's own sign-up fields: text for a short or long text field,
/// a choice's `value` for a dropdown, a number for a number field, and a Boolean for a checkbox.
public enum SignupAnswer: Codable, Equatable, Hashable, Sendable {
  /// A text answer, or a dropdown's chosen `value`.
  case text(String)
  /// A number field's answer.
  case number(Double)
  /// A checkbox's answer.
  case flag(Bool)

  /// Read an answer as the API sends it: a JSON string, number or Boolean.
  public init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()

    if let flag = try? container.decode(Bool.self) {
      self = .flag(flag)
    } else if let number = try? container.decode(Double.self) {
      self = .number(number)
    } else {
      self = .text(try container.decode(String.self))
    }
  }

  /// Write the answer as the API reads it: a JSON string, number or Boolean.
  public func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()

    switch self {
    case .text(let text):
      try container.encode(text)
    case .number(let number):
      try container.encode(number)
    case .flag(let flag):
      try container.encode(flag)
    }
  }
}
