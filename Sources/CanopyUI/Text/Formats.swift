import Foundation

/// Numbers, lists and dates as the language the form is shown in writes them, never the device's:
/// an English form on a French device writes 5,000, and a French one 5 000.
struct Formats: Sendable {
  /// The language the form is shown in, as the text read names it.
  let language: String

  init(language: String) {
    self.language = language
  }

  /// The locale the language names.
  var locale: Locale {
    Locale(identifier: language)
  }

  /// A number as the language writes it: 5,000 or 5.000 or 5 000, with every decimal it has.
  func number(_ value: Double) -> String {
    let formatter = NumberFormatter()

    formatter.locale = locale
    formatter.numberStyle = .decimal
    formatter.maximumFractionDigits = 20

    return formatter.string(from: NSNumber(value: value)) ?? String(value)
  }

  /// `names` as one "or" list in the language: "a password, a code, or SSO".
  func orList(_ names: [String]) -> String {
    names.formatted(.list(type: .or).locale(locale))
  }

  /// A day as an invitation shows it ("3 November 2026"), in the language, read in UTC from the
  /// ISO 8601 time the API sends. English writes the day first, as the hosted pages do. A value
  /// that is not such a time is shown as it came.
  func inviteDate(_ value: String) -> String {
    guard let date = Formats.parse(value) else {
      return value
    }

    let formatter = DateFormatter()

    formatter.locale = Locale(identifier: language == "en" ? "en-GB" : language)
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.setLocalizedDateFormatFromTemplate("dMMMMy")

    return formatter.string(from: date)
  }

  /// A day as the account form shows it ("Dec 8, 2026"), the language's medium date in
  /// `timeZone`, as the web form's `Intl.DateTimeFormat(language, { dateStyle: "medium" })`
  /// writes it in the device's own zone. A value that is not such a time is shown as it came.
  func mediumDate(_ value: String, timeZone: TimeZone = .current) -> String {
    guard let date = Formats.parse(value) else {
      return value
    }

    let formatter = DateFormatter()

    formatter.locale = locale
    formatter.timeZone = timeZone
    formatter.dateStyle = .medium
    formatter.timeStyle = .none

    return formatter.string(from: date)
  }

  /// An ISO 8601 time, with or without fractional seconds.
  static func parse(_ value: String) -> Date? {
    let precise = ISO8601DateFormatter()

    precise.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

    if let date = precise.date(from: value) {
      return date
    }

    let plain = ISO8601DateFormatter()

    plain.formatOptions = [.withInternetDateTime]

    if let date = plain.date(from: value) {
      return date
    }

    let day = ISO8601DateFormatter()

    day.formatOptions = [.withFullDate]

    return day.date(from: value)
  }
}
