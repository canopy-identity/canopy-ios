import Canopy
import Foundation

@testable import CanopyUI

/// The form's reads as the conformance bundle recorded them, so the form's tests run on the
/// answers the API gives rather than on hand-made ones.
enum FormFixtures {
  enum Missing: Error {
    case answer(call: String, inCase: String)
  }

  /// The data of the first successful answer to `call` in the case named `caseName`.
  static func recordedAnswer(_ call: String, inCase caseName: String) throws -> [String: Any] {
    guard
      let url = Bundle.module.url(forResource: "direct-conformance", withExtension: "json"),
      let bundle = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any],
      let cases = bundle["cases"] as? [[String: Any]],
      let found = cases.first(where: { $0["name"] as? String == caseName }),
      let steps = found["steps"] as? [[String: Any]]
    else {
      throw Missing.answer(call: call, inCase: caseName)
    }

    for step in steps {
      guard (step["call"] as? [String: Any])?["name"] as? String == call else {
        continue
      }

      for exchange in step["exchanges"] as? [[String: Any]] ?? [] {
        guard
          let response = exchange["response"] as? [String: Any],
          response["status"] as? Int == 200,
          let data = (response["body"] as? [String: Any])?["data"] as? [String: Any]
        else {
          continue
        }

        return data
      }
    }

    throw Missing.answer(call: call, inCase: caseName)
  }

  /// The sign-in form's words in the Environment's default language, as `get_text` answered.
  static func text() throws -> DirectAuthText {
    try decode(recordedAnswer("get_text", inCase: "config-reads"))
  }

  /// The recorded words, answered as if in `language`.
  static func text(language: String) throws -> DirectAuthText {
    var data = try recordedAnswer("get_text", inCase: "config-reads")

    data["language"] = language

    return try decode(data)
  }

  /// The look `get_theme` answered, with `change` applied to its JSON first: a recorded answer
  /// changed in one place, for the cases the recording does not show (a dark or a system look, a
  /// brand, fonts).
  static func theme(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> DirectAuthTheme {
    var data = try recordedAnswer("get_theme", inCase: "config-theme-reads")

    change(&data)

    return try decode(data)
  }

  /// The configuration `get_config` answered, with `change` applied to its JSON first.
  static func config(_ change: (inout [String: Any]) -> Void = { _ in }) throws
    -> DirectAuthConfig
  {
    var data = try recordedAnswer("get_config", inCase: "config-reads")

    change(&data)

    return try decode(data)
  }

  /// A route `resolve_sso` could answer, from its JSON.
  static func route(_ json: [String: Any]) throws -> SsoRoute {
    try decode(json)
  }

  /// An invitation `get_invitation` could answer: a new person's, with `change` applied.
  static func invitation(_ change: (inout [String: Any]) -> Void = { _ in }) throws
    -> InvitationInfo
  {
    var json: [String: Any] = [
      "email": "grace@example.test", "intent": "activate", "organization_name": NSNull(),
      "node_name": NSNull(), "role_name": NSNull(), "effective_from": NSNull(),
      "effective_to": NSNull(), "inviter_name": NSNull(), "proof_methods": ["session"],
      "first_name": "Grace", "last_name": "Hopper", "app_name": "Analytical Engine",
      "inviter_email": NSNull(), "requires_sso": false,
      "signup_fields": [
        ["key": "first_name", "type": "built_in", "required": true],
        ["key": "last_name", "type": "built_in", "required": false],
        ["key": "email", "type": "built_in", "required": true],
        ["key": "password", "type": "built_in", "required": true],
      ],
    ]

    change(&json)

    return try decode(json)
  }

  /// What `accept_invitation` could answer: a new person's, with `change` applied.
  static func accepted(_ change: (inout [String: Any]) -> Void = { _ in }) throws
    -> AcceptedInvitation
  {
    var json: [String: Any] = [
      "intent": "activate", "app_name": "Analytical Engine", "organization_name": NSNull(),
      "node_name": NSNull(), "role_name": NSNull(), "effective_from": NSNull(),
      "already_member": false,
    ]

    change(&json)

    return try decode(json)
  }

  /// A stand-in for the words, as the web form's tests use one: every key the form reads answers
  /// `T(key)`, followed by each placeholder the English text fills, so a test names the key it
  /// expects and sees the values filled in. Every refusal the recorded text words answers
  /// `R(code)`. A sign-up field's own wording is served only where a test adds it.
  static func standInText(adding extra: [String: String] = [:]) throws -> DirectAuthText {
    var data = try recordedAnswer("get_text", inCase: "config-reads")
    let english = data["texts"] as? [String: String] ?? [:]
    var texts: [String: String] = [:]

    for key in WordingKey.allCases {
      let names = placeholders(in: english[key.rawValue] ?? "")

      texts[key.rawValue] = (["T(\(key.rawValue))"] + names.map { "{{\($0)}}" }).joined(
        separator: " ")
    }

    data["texts"] = texts.merging(extra) { $1 }
    data["refusals"] = Dictionary(
      uniqueKeysWithValues: (data["refusals"] as? [String: String] ?? [:]).keys.map {
        ($0, "R(\($0))")
      })

    return try decode(data)
  }

  /// What `standInText` answers for `key`, with `values` filled in, in the order the English
  /// text names them.
  static func said(_ key: WordingKey, _ values: String...) -> String {
    (["T(\(key.rawValue))"] + values).joined(separator: " ")
  }

  /// The account form's words in the Environment's default language, as `get_text` answered
  /// a read naming the account form.
  static func accountText() throws -> DirectAuthText {
    try decode(recordedAnswer("get_text", inCase: "config-reads-account"))
  }

  /// The account form's stand-in words: the sign-in form's stand-in, with every key the account
  /// form reads of its own answering `T(key)` and the placeholders its English fills.
  static func accountStandInText(adding extra: [String: String] = [:]) throws -> DirectAuthText {
    let english = try accountText().texts
    var texts: [String: String] = [:]

    for key in AccountWordingKey.allCases {
      let names = placeholders(in: english[key.rawValue] ?? "")

      texts[key.rawValue] = (["T(\(key.rawValue))"] + names.map { "{{\($0)}}" }).joined(
        separator: " ")
    }

    return try standInText(adding: texts.merging(extra) { $1 })
  }

  /// What `accountStandInText` answers for `key`, with `values` filled in.
  static func said(_ key: AccountWordingKey, _ values: String...) -> String {
    (["T(\(key.rawValue))"] + values).joined(separator: " ")
  }

  /// The names `text` fills, `{{name}}` or a plural form's, in order and once each.
  private static func placeholders(in text: String) -> [String] {
    guard
      let pattern = try? NSRegularExpression(pattern: #"\{\{(\w+)\}\}|\{(\w+),\s*plural"#)
    else {
      return []
    }

    var names: [String] = []
    let whole = text as NSString

    for match in pattern.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
      for index in 1...2 where match.range(at: index).location != NSNotFound {
        let name = whole.substring(with: match.range(at: index))

        if !names.contains(name) {
          names.append(name)
        }
      }
    }

    return names
  }

  private static func decode<Value: Decodable>(_ object: [String: Any]) throws -> Value {
    try JSONDecoder().decode(Value.self, from: JSONSerialization.data(withJSONObject: object))
  }
}
