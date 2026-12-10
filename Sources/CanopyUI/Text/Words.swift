import Canopy
import Foundation

/// The only words the form carries itself: for when the Environment's could not be read.
enum FallbackWords {
  /// The language these words are in.
  static let language = "en"
  /// What the sign-in form says when its first load failed.
  static let message = "The sign-in form couldn't load."
  /// The account form's, the hosted pages' own English for anything that went wrong.
  static let accountMessage = "Something went wrong. Please try again."
  /// The button that loads the form again.
  static let retry = "Try again"
  /// The Cancel control, which only the phone form draws, for a form presented as a sheet.
  static let cancel = "Cancel"
}

/// A message for the form's alert slot, with the bold title some carry.
struct FormMessage: Equatable, Sendable {
  /// How the message is drawn.
  enum Tone: String, Equatable, Sendable {
    case error
    case success
    case warning
  }

  let tone: Tone
  let text: String
  let title: String?

  init(tone: Tone, text: String, title: String? = nil) {
    self.tone = tone
    self.text = text
    self.title = title
  }
}

/// A value filled into a placeholder: text, or a number a plural form counts by.
struct WordValue: Equatable, Sendable, ExpressibleByStringLiteral, ExpressibleByIntegerLiteral {
  /// The value as the placeholder shows it.
  let text: String
  /// The value as a plural form counts it: the number given, or the text read as a number.
  let number: Double

  init(_ text: String) {
    self.text = text
    self.number = Double(text.trimmingCharacters(in: .whitespaces)) ?? .nan
  }

  init(_ number: Int) {
    self.text = String(number)
    self.number = Double(number)
  }

  init(_ number: Double) {
    self.text = WordValue.written(number)
    self.number = number
  }

  init(stringLiteral value: String) {
    self.init(value)
  }

  init(integerLiteral value: Int) {
    self.init(value)
  }

  /// A number as a plural case names it and `#` shows it: whole numbers with no decimal point.
  static func written(_ number: Double) -> String {
    if number.isNaN {
      return "NaN"
    }

    if number.rounded() == number, abs(number) < 1e15 {
      return String(Int64(number))
    }

    return String(number)
  }
}

/// A placeholder's values, by name.
typealias WordVars = [String: WordValue]

/// The plural forms in `text` filled from `vars`: `{days, plural, =1 {# day} other {# days}}`
/// takes the case that names the count exactly, else `other`, with `#` as the count. A form whose
/// count has no value, or with no case that fits, is left as written.
private func plurals(_ text: String, _ vars: WordVars) -> String {
  // One character or one braced case at a time: a repeat inside the repeat would let a crafted
  // string take exponential time to refuse.
  replacing(pluralPattern, in: text) { match, groups in
    guard let name = groups[0], let value = vars[name], let cases = groups[1] else {
      return match
    }

    let count = WordValue.written(value.number)
    let exact = "=" + NSRegularExpression.escapedPattern(for: count) + #"\s*\{([^{}]*)\}"#

    if let chosen = firstGroup(exact, in: cases) {
      return chosen.replacingOccurrences(of: "#", with: count)
    }

    if let other = firstGroup(#"other\s*\{([^{}]*)\}"#, in: cases) {
      return other.replacingOccurrences(of: "#", with: count)
    }

    return match
  }
}

/// `text` with `vars` filled in; a placeholder with no value is left as written.
func interpolate(_ text: String, _ vars: WordVars) -> String {
  replacing(placeholderPattern, in: plurals(text, vars)) { match, groups in
    guard let name = groups[0], let value = vars[name] else {
      return match
    }

    return value.text
  }
}

/// The words in one language, read by key.
struct Words: Sendable {
  /// The text read for one language.
  let text: DirectAuthText

  init(_ text: DirectAuthText) {
    self.text = text
  }

  /// The text for `key`, or the key itself when there is none, as the hosted pages show it.
  func get(_ key: WordingKey, _ vars: WordVars = [:]) -> String {
    get(raw: key.rawValue, vars)
  }

  /// The text for a key the form builds from the Environment's own names (a sign-up field's
  /// wording), or the key itself when there is none.
  func get(raw key: String, _ vars: WordVars = [:]) -> String {
    guard let value = text.texts[key] else {
      return key
    }

    if vars.isEmpty {
      return value
    }

    return interpolate(value, vars)
  }

  /// What the form says when a request is refused: the sentence for the refusal's code, the
  /// generic one for a code it has none for or for a request that got no answer, and how long to
  /// wait when it was refused for asking too often.
  func refusal(_ error: any Error) -> FormMessage {
    let refused = error as? CanopyError

    if let refused, refused.status == 429 {
      let seconds = refused.retryAfterSeconds ?? 60
      let minutes = max(1, Int((seconds / 60).rounded(.up)))

      return FormMessage(
        tone: .error,
        text: get(.errorsTooManyAttemptsBody, ["minutes": WordValue(minutes)]),
        title: get(.errorsTooManyAttemptsTitle)
      )
    }

    let sentence = refused?.code.flatMap { text.refusals[$0] }

    return FormMessage(tone: .error, text: sentence ?? get(.commonGenericError))
  }
}

// MARK: - Patterns

private let pluralPattern = #"\{(\w+),\s*plural,\s*((?:[^{}]|\{[^{}]*\})*)\}"#
private let placeholderPattern = #"\{\{(\w+)\}\}"#

/// `text` with each match of `pattern` replaced by what `replace` returns for it, given the whole
/// match and its capture groups (`nil` for a group that took part in no match).
private func replacing(
  _ pattern: String,
  in text: String,
  _ replace: (String, [String?]) -> String
) -> String {
  // Each pattern is a constant this file wrote, so building it does not fail.
  guard let pattern = try? NSRegularExpression(pattern: pattern) else {
    return text
  }

  let whole = text as NSString
  var result = ""
  var last = 0

  for match in pattern.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
    let groups = (1..<match.numberOfRanges).map { index -> String? in
      let range = match.range(at: index)

      return range.location == NSNotFound ? nil : whole.substring(with: range)
    }

    result += whole.substring(with: NSRange(location: last, length: match.range.location - last))
    result += replace(whole.substring(with: match.range), groups)
    last = match.range.location + match.range.length
  }

  result += whole.substring(from: last)

  return result
}

/// The first capture group of the first match of `pattern` in `text`.
private func firstGroup(_ pattern: String, in text: String) -> String? {
  guard let expression = try? NSRegularExpression(pattern: pattern) else {
    return nil
  }

  let whole = text as NSString

  guard
    let match = expression.firstMatch(in: text, range: NSRange(location: 0, length: whole.length)),
    match.range(at: 1).location != NSNotFound
  else {
    return nil
  }

  return whole.substring(with: match.range(at: 1))
}
