#if DEBUG
  import Canopy
  import Foundation

  /// What the account form's reads could answer, built from the JSON the API sends, so the
  /// catalog and the tests draw the security settings and the profile on the same values.
  enum AccountSamples {
    static let email = "ada@example.test"
    /// The dates the samples carry: each is written as a day.
    static let enrolled = "2026-03-14T09:30:00.000Z"
    static let used = "2026-11-02T16:05:00.000Z"
    static let seen = "2026-11-20T08:00:00.000Z"

    /// A user-agent string for each kind of device the session rows name.
    static let macChrome =
      "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) "
      + "Chrome/131.0.0.0 Safari/537.36"
    static let iPhoneSafari =
      "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like "
      + "Gecko) Version/18.1 Mobile/15E148 Safari/604.1"
    static let windowsFirefox =
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:133.0) Gecko/20100101 Firefox/133.0"

    static func decode<Value: Decodable>(_ object: Any) throws -> Value {
      try JSONDecoder().decode(Value.self, from: JSONSerialization.data(withJSONObject: object))
    }

    /// Ada's profile, with `change` applied to its JSON.
    static func profile(_ change: (inout [String: Any]) -> Void = { _ in }) throws
      -> AccountProfile
    {
      var json: [String: Any] = [
        "id": "00000000-0000-4000-8000-000000000001", "email": email, "first_name": "Ada",
        "last_name": "Lovelace", "avatar_url": NSNull(), "email_verified": true,
        "has_password": true, "email_managed_by_sso": false, "name_managed": false,
        "profile": [String: Any](), "version": 3, "created_at": enrolled,
      ]

      change(&json)

      return try decode(json)
    }

    /// What the person may do, as `get_security` answers for someone with a password and no
    /// second factor, with `change` applied.
    static func security(_ change: (inout [String: Any]) -> Void = { _ in }) throws
      -> AccountSecurity
    {
      var json: [String: Any] = [
        "two_step_enabled": false, "recovery_codes_remaining": 0, "can_add_second_factor": true,
        "second_factor_kinds": ["totp", "webauthn"], "can_add_sign_in_passkey": true,
        "can_set_password": false, "can_change_password": true, "can_change_email": true,
        "step_up_proofs": ["password"], "linkable_social_providers": [[String: Any]](),
      ]

      change(&json)

      return try decode(json)
    }

    /// A method the person holds: a second factor unless `secondFactor` is false (a sign-in
    /// passkey).
    static func factor(
      _ id: String, _ type: String, _ label: String, lastUsed: String? = used,
      secondFactor: Bool = true, allowed: Bool = true
    ) throws -> AccountFactor {
      try decode([
        "id": id, "type": type, "label": label, "enrolled_at": enrolled,
        "last_used_at": lastUsed as Any? ?? NSNull(), "webauthn_rp_id": NSNull(),
        "second_factor": secondFactor, "allowed": allowed, "counts_as_second_factor": secondFactor,
      ])
    }

    static func session(
      _ id: String, userAgent: String?, ip: String? = "203.0.113.7", current: Bool = false
    ) throws -> AccountSession {
      try decode([
        "id": id, "ip_address": ip as Any? ?? NSNull(),
        "user_agent": userAgent as Any? ?? NSNull(), "is_current": current, "created_at": used,
        "expires_at": seen,
      ])
    }

    static func device(_ id: String, label: String?) throws -> TrustedDevice {
      try decode([
        "id": id, "environment_id": "00000000-0000-4000-8000-0000000000e1",
        "label": label as Any? ?? NSNull(), "ip_address": "203.0.113.7", "created_at": enrolled,
        "last_seen_at": seen, "expires_at": seen,
      ])
    }

    static func link(_ id: String, kind: String, label: String, email: String? = email) throws
      -> LinkedAccount
    {
      try decode([
        "id": id, "label": label, "slug": kind, "kind": kind,
        "email": email as Any? ?? NSNull(), "linked_at": enrolled, "last_used_at": NSNull(),
      ])
    }

    /// A provider the person can link.
    static func provider(_ slug: String, kind: String, label: String) -> [String: Any] {
      ["slug": slug, "kind": kind, "label": label]
    }

    /// The security settings of someone with a password, this session alone, and nothing more.
    static func plain() throws -> AccountOverview {
      AccountOverview(
        security: try security(), profile: try profile(), factors: [], devices: [],
        sessions: [try session("s1", userAgent: iPhoneSafari, current: true)], sessionsTotal: 1,
        links: [])
    }

    /// The security settings with something in every list: a sign-in passkey, two second
    /// factors (one no longer accepted), recovery codes, sessions past the first page, two
    /// trusted devices, a linked account and a provider to link.
    static func full() throws -> AccountOverview {
      AccountOverview(
        security: try security {
          $0["two_step_enabled"] = true
          $0["recovery_codes_remaining"] = 8
          $0["step_up_proofs"] = ["totp", "webauthn", "recovery_code"]
          $0["linkable_social_providers"] = [provider("github", kind: "github", label: "GitHub")]
        },
        profile: try profile(),
        factors: [
          try factor("f1", "webauthn", "MacBook Touch ID", secondFactor: false),
          try factor("f2", "totp", "Authenticator"),
          try factor("f3", "webauthn", "YubiKey 5C", lastUsed: nil, allowed: false),
        ],
        devices: [
          try device("d1", label: macChrome),
          try device("d2", label: nil),
        ],
        sessions: [
          try session("s1", userAgent: iPhoneSafari, current: true),
          try session("s2", userAgent: macChrome),
          try session("s3", userAgent: windowsFirefox, ip: nil),
          try session("s4", userAgent: nil),
        ],
        sessionsTotal: 12,
        links: [try link("l1", kind: "google", label: "Google")])
    }

    /// The Environment's own fields a profile shows: one of each type, the person may see each,
    /// and change all but `locked`.
    static func profileFields(locked: Set<String> = ["employee_id"]) -> [[String: Any]] {
      func own(_ key: String, _ type: String, required: Bool = false, _ more: [String: Any] = [:])
        -> [String: Any]
      {
        [
          "key": key, "type": type, "required": required, "label": key.capitalized,
          "person_can_see": true, "person_can_edit": !locked.contains(key),
        ]
        .merging(more) { $1 }
      }

      return [
        ["key": "first_name", "type": "built_in", "required": true],
        ["key": "last_name", "type": "built_in", "required": false],
        ["key": "email", "type": "built_in", "required": true],
        own("company", "short_text", required: true, ["max_length": 80]),
        own("about", "long_text", ["max_length": 500]),
        own(
          "team", "dropdown",
          [
            "choices": [
              ["value": "eng", "label": "Engineering"], ["value": "ops", "label": "Operations"],
            ]
          ]),
        own("seats", "number", ["min": 1, "max": 50]),
        own("newsletter", "checkbox"),
        own("employee_id", "short_text"),
        ["key": "password", "type": "built_in", "required": true],
      ]
    }

    /// The answers saved for `profileFields`.
    static var answers: [String: Any] {
      [
        "company": "Analytical Engines", "team": "eng", "seats": 4, "newsletter": true,
        "employee_id": "E-1815",
      ]
    }
  }
#endif
