#if DEBUG
  import Canopy
  import Foundation

  /// Every state the form's screen tests draw, by name, each built with the describers the tests
  /// use (`Screens.describe`) on a recorded configuration, wording and look, so each can be looked
  /// at on a device. Grouped by screen; a state's name is `FormCatalog.stateName`, with a variant
  /// after `~` where one state is shown more than one way (busy, with providers, and so on).
  struct FormCatalog {
    /// One state, with what the describers need beside it.
    struct Entry: Identifiable {
      /// `<group>/<state>`, unique in the catalog.
      let id: String
      let state: SignInState
      /// The configuration the state is drawn on.
      let flow: SignInFlow
      /// What is typed when the state is opened.
      let fields: FormFields
      let activity: Activity?
      let signedInEmail: String?
      let now: Date
      /// Whether the app asked for its own Cancel.
      let showsCancel: Bool

      var group: String {
        String(id.split(separator: "/").first ?? "")
      }

      var name: String {
        String(id.split(separator: "/").dropFirst().joined(separator: "/"))
      }

      /// The screen, as the describers draw it with `typed` in its fields, with Cancel where
      /// `showsCancel` says, or where the state's app asked for one when it says nothing.
      func content(_ typed: FormFields, showsCancel: Bool? = nil) -> ScreenContent {
        Screens(
          flow: flow, fields: typed, activity: activity,
          showsCancel: showsCancel ?? self.showsCancel,
          signedInEmail: signedInEmail, now: now
        ).describe(state)
      }
    }

    /// The states of one screen.
    struct Group: Identifiable {
      let id: String
      let entries: [Entry]
    }

    /// The form before it has a screen: loading, or its first load failed, drawn in the look
    /// when it is known (`themed`) and plainly when not.
    struct LoadEntry: Identifiable {
      /// `load/<state>`, unique in the catalog.
      let id: String
      let status: FormStatusView.Status
      let themed: Bool
    }

    enum Failure: Error {
      case unreadable(String)
    }

    let entries: [Entry]
    /// The account form's states.
    let accountEntries: [AccountEntry]
    /// The loading and failed-load states.
    let loads: [LoadEntry]
    /// The look the states are drawn in.
    let theme: DirectAuthTheme
    /// The wording the states are drawn in.
    let text: DirectAuthText

    var groups: [Group] {
      var order: [String] = []
      var byGroup: [String: [Entry]] = [:]

      for entry in entries {
        if byGroup[entry.group] == nil {
          order.append(entry.group)
        }

        byGroup[entry.group, default: []].append(entry)
      }

      return order.map { Group(id: $0, entries: byGroup[$0] ?? []) }
    }

    /// The account form's states, by screen.
    var accountGroups: [AccountGroup] {
      var order: [String] = []
      var byGroup: [String: [AccountEntry]] = [:]

      for entry in accountEntries {
        if byGroup[entry.group] == nil {
          order.append(entry.group)
        }

        byGroup[entry.group, default: []].append(entry)
      }

      return order.map { AccountGroup(id: $0, entries: byGroup[$0] ?? []) }
    }

    /// The account form's states of one screen.
    struct AccountGroup: Identifiable {
      let id: String
      let entries: [AccountEntry]
    }

    /// The account form's entry named `id`, if the catalog has it.
    func accountEntry(_ id: String) -> AccountEntry? {
      accountEntries.first { $0.id == id }
    }

    /// The entry named `id`, if the catalog has it.
    func entry(_ id: String) -> Entry? {
      entries.first { $0.id == id }
    }

    /// The catalog over a recorded configuration, wording and look, as the API answers them
    /// (`get_config`, `get_text`, `get_theme`): the configuration is changed per state for the
    /// ways in each shows. The account form's states are drawn with `accountText`, the words
    /// `get_text` answers for the account form.
    init(config: Data, text: Data, theme: Data, accountText: Data? = nil) throws {
      guard let base = try JSONSerialization.jsonObject(with: config) as? [String: Any] else {
        throw Failure.unreadable("config")
      }

      let decoder = JSONDecoder()
      let words = try decoder.decode(DirectAuthText.self, from: text)

      self.text = words
      self.theme = try decoder.decode(DirectAuthTheme.self, from: theme)

      var builder = Builder(base: base, words: Words(words))

      try builder.signIn()
      try builder.signUp()
      try builder.verify()
      try builder.reset()
      try builder.secondFactor()
      try builder.setUp()
      try builder.profile()
      try builder.invitation()
      try builder.signedIn()

      entries = builder.entries

      let footer = FormFooter(
        branding: try builder.branded(Builder.footerLinks, attribution: true).config.branding,
        words: Words(words))
      let accountWords = Words(try FormCatalog.accountText(words, own: accountText))
      var account = AccountBuilder(base: base, words: accountWords)

      try account.build()
      accountEntries = account.entries
      loads =
        FormCatalog.loads(Words(words), footer: footer)
        + FormCatalog.accountLoads(accountWords, footer: footer)
    }

    /// The loading and failed-load states, the failure in `words` where the look is known (it
    /// is read with them) and in the built-in English where it is not, and once with `footer`
    /// under it.
    static func loads(_ words: Words, footer: FormFooter?) -> [LoadEntry] {
      let error = CanopyError.unreachable(
        url: URL(fileURLWithPath: "/"), reason: "The catalog's failed load.")
      let worded = LoadFailure(
        error: error, message: words.get(.commonGenericError), retry: words.get(.captchaReload),
        cancel: words.get(.commonCancel))
      var footed = worded

      footed.footer = footer

      let plain = LoadFailure(
        error: error, message: FallbackWords.message, retry: FallbackWords.retry,
        cancel: FallbackWords.cancel)

      return [
        LoadEntry(id: "load/loading", status: .loading, themed: true),
        LoadEntry(id: "load/loading-plain", status: .loading, themed: false),
        LoadEntry(id: "load/failed", status: .failed(worded, showsCancel: true), themed: true),
        LoadEntry(
          id: "load/failed-no-cancel", status: .failed(worded, showsCancel: false), themed: true),
        LoadEntry(
          id: "load/failed-footer", status: .failed(footed, showsCancel: false), themed: true),
        LoadEntry(
          id: "load/failed-unthemed", status: .failed(plain, showsCancel: true), themed: false),
        LoadEntry(
          id: "load/failed-unthemed-no-cancel", status: .failed(plain, showsCancel: false),
          themed: false),
      ]
    }
  }

  // MARK: - Building the states

  extension FormCatalog {
    /// Builds the entries, screen by screen, each on the configuration its state needs.
    fileprivate struct Builder {
      let base: [String: Any]
      let words: Words
      var entries: [Entry] = []
      /// The moment invitation states are drawn at, so a start date is to come or past.
      let now = Date(timeIntervalSince1970: 1_800_000_000)

      static let email = "ada@example.test"
      /// A support, a terms and a privacy address the API takes.
      static let footerLinks = [
        "support_url": "mailto:help@example.test", "terms_url": "https://example.test/terms",
        "privacy_url": "https://example.test/privacy",
      ]
      static let otpauth =
        "otpauth://totp/Example:ada%40example.test?secret=JBSWY3DPEHPK3PXP&issuer=Example"

      /// The configuration with `change` applied, for an app with a return address unless
      /// `hasReturnURL` says otherwise.
      func flow(
        passkeysOnDevice: Bool = true, hasReturnURL: Bool = true,
        _ change: (inout [String: Any]) -> Void = { _ in }
      ) throws -> SignInFlow {
        var config = base

        // A phone app the Environment runs passkeys for; a state without them says so.
        config["native_passkeys_available"] = true
        change(&config)

        let decoded = try JSONDecoder().decode(
          DirectAuthConfig.self, from: JSONSerialization.data(withJSONObject: config))

        return SignInFlow(
          config: decoded, words: words,
          platform: FormPlatform(passkeys: passkeysOnDevice, webAuthn: true),
          hasReturnURL: hasReturnURL)
      }

      /// Adds `state` under its name, with `variant` after `~` where the name is taken.
      mutating func add(
        _ state: SignInState, _ flow: SignInFlow, variant: String? = nil,
        fields: FormFields = FormFields(), activity: FormAction? = nil,
        signedInEmail: String? = nil, showsCancel: Bool = false
      ) {
        let name = FormCatalog.stateName(state)
        let id = variant.map { "\(name)~\($0)" } ?? name

        entries.append(
          Entry(
            id: id, state: state, flow: flow, fields: fields,
            activity: activity.map { Activity(action: $0) }, signedInEmail: signedInEmail,
            now: now, showsCancel: showsCancel))
      }

      /// The configuration with the branding's `links` and `attribution` set.
      func branded(_ links: [String: String], attribution: Bool) throws -> SignInFlow {
        try flow {
          var branding = $0["branding"] as? [String: Any] ?? [:]

          for (key, address) in links {
            branding[key] = address
          }

          branding["attribution"] = attribution
          $0["branding"] = branding
        }
      }

      /// `state` with the footer under its card: every link and the mark, some links alone,
      /// the mark alone, and addresses the API would not take, which draw nothing.
      mutating func footers(_ state: SignInState) throws {
        let every = Self.footerLinks

        add(state, try branded(every, attribution: true), variant: "footer")
        add(
          state, try branded(["terms_url": every["terms_url"] ?? ""], attribution: false),
          variant: "footer-terms")
        add(state, try branded(every, attribution: false), variant: "footer-links")
        add(state, try branded([:], attribution: true), variant: "footer-attribution")
        add(
          state,
          try branded(
            ["support_url": "help@example.test", "terms_url": "http://example.test/terms"],
            attribution: false),
          variant: "footer-refused")
      }

      /// A refusal's message, in the recorded words.
      func refusal(_ code: String, status: Int = 400) -> FormMessage {
        words.refusal(
          CanopyError.refused(
            code: code, description: nil, status: status, retryAfterSeconds: nil, details: nil))
      }

      func decode<Value: Decodable>(_ object: Any) throws -> Value {
        try JSONDecoder().decode(Value.self, from: JSONSerialization.data(withJSONObject: object))
      }

      static var providers: [[String: Any]] {
        [
          ["slug": "google", "kind": "google", "display_name": "Google"],
          ["slug": "github", "kind": "github", "display_name": "GitHub"],
          ["slug": "microsoft", "kind": "microsoft", "display_name": "Microsoft"],
          ["slug": "apple", "kind": "apple", "display_name": "Apple"],
          ["slug": "acme", "kind": "oidc", "display_name": "Acme SSO"],
        ]
      }

      /// The person signed in on the screens after the first step.
      func identity() throws -> DirectIdentity {
        try decode([
          "id": "00000000-0000-4000-8000-000000000001", "email": Self.email, "first_name": "Ada",
          "last_name": "Lovelace",
        ])
      }

      static var everyKind: [[String: Any]] {
        func own(_ key: String, _ type: String, required: Bool = false, _ more: [String: Any])
          -> [String: Any]
        {
          [
            "key": key, "type": type, "required": required, "label": key.capitalized,
            "person_can_see": true,
          ]
          .merging(more) { $1 }
        }

        return [
          ["key": "first_name", "type": "built_in", "required": true],
          ["key": "last_name", "type": "built_in", "required": false],
          ["key": "email", "type": "built_in", "required": true],
          own(
            "company", "short_text", required: true,
            ["max_length": 80, "help_text": "Where you work"]),
          ["key": "password", "type": "built_in", "required": true],
          own("about", "long_text", ["max_length": 500]),
          own(
            "team", "dropdown",
            [
              "choices": [
                ["value": "eng", "label": "Engineering"], ["value": "ops", "label": "Operations"],
              ]
            ]),
          own("seats", "number", ["min": 1, "max": 50]),
          own(
            "terms", "checkbox", required: true,
            ["label": "I accept the [terms](https://example.test/terms)"]),
        ]
      }

      // MARK: Sign in

      mutating func signIn() throws {
        let password = try flow { $0["allow_self_signup"] = true }
        let everyWay = try flow {
          $0["allow_self_signup"] = true
          $0["email_otp_login_enabled"] = true
          $0["passkey_login_enabled"] = true
          $0["social_providers"] = Self.providers
        }
        let code = try flow {
          $0["password_login_enabled"] = false
          $0["email_otp_login_enabled"] = true
          $0["allow_self_signup"] = true
        }
        let providersOnly = try flow {
          $0["password_login_enabled"] = false
          $0["sso_login_enabled"] = false
          $0["social_providers"] = Self.providers
        }
        let sso = try flow {
          $0["password_login_enabled"] = false
          $0["allow_self_signup"] = false
        }
        let nothing = try flow {
          $0["password_login_enabled"] = false
          $0["email_otp_login_enabled"] = false
          $0["passkey_login_enabled"] = false
          $0["sso_login_enabled"] = false
          $0["allow_self_signup"] = false
          $0["social_providers"] = [[String: Any]]()
        }
        let typed = FormFields(email: Self.email, password: "correct horse")

        func login(_ page: LoginPage, alert: FormMessage? = nil) -> SignInState {
          SignInState(.login(page), alert: alert)
        }

        add(login(LoginPage(view: .password)), password)
        add(login(LoginPage(view: .password)), everyWay, variant: "every-way")
        try footers(login(LoginPage(view: .password)))
        add(
          login(LoginPage(view: .password)), password, variant: "busy", fields: typed,
          activity: .signInWithPassword)
        add(
          login(
            LoginPage(view: .password), alert: refusal("auth.invalid_credentials", status: 401)),
          password, fields: typed)
        add(
          login(
            LoginPage(view: .password),
            alert: FormMessage(tone: .success, text: words.get(.resetPasswordSuccess))),
          password)

        var invalid = login(LoginPage(view: .password))

        invalid.invalid = [InvalidInput(key: .email, problem: .format, action: .signInWithPassword)]
        add(invalid, password, fields: FormFields(email: "ada"))

        add(
          login(
            LoginPage(
              view: .password, narrowing: Narrowing(allowed: ["password"], ssoAvailable: false))),
          everyWay, fields: FormFields(email: Self.email))
        add(
          login(
            LoginPage(
              view: .password,
              narrowing: Narrowing(allowed: ["email_otp"], ssoAvailable: false, ruledOutShown: true)
            ),
            alert: FormMessage(
              tone: .error,
              text: words.get(
                .refusalsMethodNotAllowedUse,
                ["methods": WordValue(stringLiteral: words.get(.loginWaysEmailOtp))]))),
          everyWay, fields: FormFields(email: Self.email))

        add(login(LoginPage(view: .code)), code)
        add(login(LoginPage(view: .code), alert: refusal("auth.rate_limited", status: 429)), code)
        add(
          login(LoginPage(view: .code, otpSent: true)), code,
          fields: FormFields(email: Self.email))
        add(
          login(
            LoginPage(view: .code, otpSent: true), alert: refusal("auth.email_otp_login_invalid")),
          code, fields: FormFields(email: Self.email))

        add(login(LoginPage(view: .providers)), providersOnly)
        add(login(LoginPage(view: .sso)), sso)
        add(
          login(LoginPage(view: .sso)), sso, variant: "checking",
          fields: FormFields(email: Self.email), activity: .continueWithSso)
        add(
          login(LoginPage(view: .sso, ssoNotFound: true)), sso,
          fields: FormFields(email: Self.email))
        add(
          login(LoginPage(view: .sso, ssoEmail: Self.email)), sso,
          fields: FormFields(email: Self.email))
        add(
          login(LoginPage(view: .sso, ssoEmail: Self.email, ssoNotFound: true)), sso,
          fields: FormFields(email: Self.email))
        add(
          login(LoginPage(view: .sso, ssoEmail: Self.email, ssoRecoveryOpen: true)), sso,
          fields: FormFields(email: Self.email))
        add(
          login(LoginPage(view: .sso, ssoRecoveryOpen: true)), sso,
          fields: FormFields(email: Self.email))

        // The app's own Cancel, an app with no return address (no single sign-on or social
        // buttons), and an Environment offering no way to sign in.
        add(login(LoginPage(view: .password)), password, variant: "cancel", showsCancel: true)
        add(
          login(LoginPage(view: .password)),
          try flow(hasReturnURL: false) {
            $0["allow_self_signup"] = true
            $0["email_otp_login_enabled"] = true
            $0["passkey_login_enabled"] = true
            $0["social_providers"] = Self.providers
          }, variant: "no-return-url")
        add(login(LoginPage(view: .sso)), nothing, variant: "nothing")
      }

      // MARK: Sign up

      mutating func signUp() throws {
        let open = try flow {
          $0["allow_self_signup"] = true
          $0["signup_fields"] = Self.everyKind
        }
        let few = try flow {
          $0["allow_self_signup"] = true
          $0["social_providers"] = Array(Self.providers.prefix(2))
        }
        let closed = try flow { $0["allow_self_signup"] = false }
        let decoder = self

        func problem(_ key: String, _ code: String) throws -> SignupFieldProblem {
          try decoder.decode(["key": key, "code": code, "message": ""])
        }

        add(SignInState(.register(RegisterPage())), open)
        add(SignInState(.register(RegisterPage())), few, variant: "providers")
        add(
          SignInState(.register(RegisterPage())), open, variant: "busy",
          fields: FormFields(email: Self.email, password: "correct horse", firstName: "Ada"),
          activity: .submitSignUp)
        add(SignInState(.register(RegisterPage()), alert: refusal("auth.password_breached")), open)
        add(
          SignInState(.register(RegisterPage(problems: [try problem("company", "required")]))), open
        )
        add(
          SignInState(
            .register(
              RegisterPage(problems: [
                try problem("company", "required"), try problem("terms", "required"),
              ]))),
          open)
        add(SignInState(.register(RegisterPage(unavailable: true))), closed)
      }

      // MARK: Verifying an address

      mutating func verify() throws {
        let flow = try flow()

        for reason in [VerifyFirstPage.Reason.signIn, .signUp] {
          let page = SignInState(.verifyFirst(VerifyFirstPage(email: Self.email, reason: reason)))

          add(page, flow)

          var refused = page

          refused.alert = refusal("auth.email_verification_code_invalid")
          add(refused, flow)
        }

        let resent = words.get(
          flow.config.authLinksBaseURL != nil
            ? .formVerifyCodeAndLinkResent : .formVerifyCodeResent,
          ["email": .init(Self.email)])

        add(
          SignInState(
            .verifyFirst(VerifyFirstPage(email: Self.email, reason: .signUp)),
            alert: FormMessage(tone: .success, text: "\(resent) \(words.get(.deliveryTip))")),
          flow)

        for outcome in [nil, VerifyEmailPage.Outcome.verified, .invalid, .expired, .replaced] {
          add(SignInState(.verifyEmail(VerifyEmailPage(token: "link", outcome: outcome))), flow)
        }

        add(
          SignInState(
            .verifyEmail(VerifyEmailPage(token: "link")),
            alert: refusal("server_error", status: 500)),
          flow)
      }

      // MARK: Resetting a password

      mutating func reset() throws {
        let flow = try flow()

        add(SignInState(.forgotPassword), flow)
        add(SignInState(.forgotPassword, alert: refusal("auth.rate_limited", status: 429)), flow)
        add(SignInState(.resetPassword(ResetPasswordPage(token: "link"))), flow)
        add(
          SignInState(
            .resetPassword(ResetPasswordPage(token: "link")),
            alert: refusal("auth.password_breached")),
          flow)

        for refusal in [LinkRefusal.invalid, .expired, .used, .replaced] {
          add(
            SignInState(
              .resetPassword(ResetPasswordPage(token: "link", outcome: .refused(refusal)))), flow)
        }

        let code = ResetPasswordCodePage(email: Self.email)

        add(SignInState(.resetPasswordCode(code)), flow)
        add(
          SignInState(.resetPasswordCode(code), alert: refusal("auth.rate_limited", status: 429)),
          flow)

        var mismatch = code

        mismatch.errorField = .confirmPassword
        add(SignInState(.resetPasswordCode(mismatch)), flow)

        var refused = code

        refused.errorField = .code
        add(
          SignInState(
            .resetPasswordCode(refused), alert: refusal("auth.password_reset_code_invalid")), flow)

        var updated = code

        updated.updated = true
        add(SignInState(.resetPasswordCode(updated)), flow)
      }

      // MARK: The second factor

      mutating func secondFactor() throws {
        let flow = try flow { $0["mfa_trusted_device_days"] = 30 }
        let every: [MfaFactor] = [.webauthn, .totp, .emailOtp, .recoveryCode]

        func challenge(
          _ active: MfaFactor, _ factors: [MfaFactor],
          _ change: (inout MfaChallengePage) -> Void = { _ in }
        ) -> MfaChallengePage {
          var page = MfaChallengePage(challengeToken: "challenge", factors: factors, active: active)

          change(&page)

          return page
        }

        let codeRefused = refusal("auth.mfa_code_invalid")

        add(SignInState(.mfaChallenge(challenge(.totp, [.totp]))), flow)
        add(SignInState(.mfaChallenge(challenge(.totp, every))), flow)
        add(
          SignInState(
            .mfaChallenge(
              challenge(.totp, every) {
                $0.fieldError = true
                $0.emailOtpSent = true
              }), alert: codeRefused),
          flow)
        add(
          SignInState(
            .mfaChallenge(challenge(.totp, [.totp]) { $0.ended = true }),
            alert: refusal("auth.mfa_challenge_locked", status: 423)),
          flow)
        add(SignInState(.mfaChallenge(challenge(.emailOtp, every))), flow)
        add(
          SignInState(.mfaChallenge(challenge(.emailOtp, every) { $0.emailOtpSent = true })), flow)
        add(
          SignInState(
            .mfaChallenge(challenge(.emailOtp, every) { $0.emailOtpSent = true }),
            alert: refusal("auth.rate_limited", status: 429)),
          flow)
        add(
          SignInState(
            .mfaChallenge(
              challenge(.emailOtp, every) {
                $0.emailOtpSent = true
                $0.fieldError = true
              }), alert: codeRefused),
          flow)
        add(SignInState(.mfaChallenge(challenge(.recoveryCode, every))), flow)
        add(
          SignInState(
            .mfaChallenge(
              challenge(.recoveryCode, every) {
                $0.emailOtpSent = true
                $0.fieldError = true
              }), alert: codeRefused),
          flow)
        add(SignInState(.mfaChallenge(challenge(.webauthn, every))), flow)
        add(
          SignInState(.mfaChallenge(challenge(.webauthn, every))), flow, variant: "waiting",
          activity: .verifyMfaWebAuthn)
        add(
          SignInState(.mfaChallenge(challenge(.webauthn, every) { $0.webauthnFailed = true })), flow
        )
        // A challenge that offers only a key the device cannot use: the way back, and why.
        add(
          SignInState(.mfaChallenge(challenge(.webauthn, []))),
          try self.flow {
            $0["mfa_trusted_device_days"] = 30
            $0["native_passkeys_available"] = false
          }, variant: "unsupported")
      }

      // MARK: Setting up a factor

      mutating func setUp() throws {
        let flow = try flow()
        let totp: MfaEnrollmentTotp = try decode([
          "otpauth_uri": Self.otpauth, "manual_entry_key": "JBSWY3DPEHPK3PXP",
        ])

        func enroll(
          _ active: MfaEnrollmentFactor, _ factors: [MfaEnrollmentFactor],
          _ change: (inout MfaEnrollPage) -> Void = { _ in }
        ) -> SignInState {
          var page = MfaEnrollPage(
            enrollmentToken: "enrollment", factors: factors, totp: active == .totp ? totp : nil,
            active: active)

          change(&page)

          return SignInState(.mfaEnroll(page))
        }

        add(enroll(.totp, [.totp]), flow)
        add(enroll(.totp, [.totp, .webauthn]), flow)

        var refused = enroll(.totp, [.totp])

        refused.alert = refusal("auth.mfa_code_invalid")
        add(refused, flow)
        add(enroll(.totp, [.totp]) { $0.appNotOpened = true }, flow)

        add(enroll(.totp, [.totp, .webauthn]) { $0.expired = true }, flow)
        add(enroll(.webauthn, [.webauthn]), flow)
        add(enroll(.webauthn, [.totp, .webauthn]), flow)
        add(enroll(.webauthn, [.webauthn]) { $0.webauthnFailed = true }, flow)
        // Only a key is offered, on a device that cannot add one: why, and the way back.
        add(
          enroll(.webauthn, [.webauthn]),
          try self.flow { $0["native_passkeys_available"] = false }, variant: "unsupported")

        let signedIn = SignedInStep(
          identity: try identity(), mfaEnrollmentPending: nil,
          recoveryCodes: Self.recoveryCodes, deviceRemembered: nil)

        add(
          SignInState(
            .mfaEnrollmentCodes(MfaEnrollmentCodesPage(next: .signedIn(signedIn), verify: true))),
          flow)
        add(
          SignInState(
            .mfaEnrollmentCodes(
              MfaEnrollmentCodesPage(next: .signedIn(signedIn), ackError: true, verify: true))),
          flow)
      }

      static let recoveryCodes = [
        "7KD2-9QWE", "M3XP-4LZA", "QH8R-2VNC", "TY6B-1JKS", "WE5F-8PMD", "ZC4N-7GHT", "B2LQ-6RXU",
        "DF9V-3SWY", "HJ1K-5TAE", "NP7M-0CBZ",
      ]

      // MARK: The profile still owed

      mutating func profile() throws {
        let flow = try flow()
        let fields: [SignupField] = try decode([
          [
            "key": "company", "type": "short_text", "required": true, "label": "Company",
            "help_text": "Where you work", "person_can_see": true, "max_length": 80,
          ],
          [
            "key": "terms", "type": "checkbox", "required": true,
            "label": "I accept the [terms](https://example.test/terms)", "person_can_see": true,
          ],
        ])
        let hold = ProfileHold(
          completionToken: "hold", fields: fields, expiresAt: "", identity: try identity(),
          recoveryCodes: nil)
        let problems: [SignupFieldProblem] = try decode([
          ["key": "company", "code": "required", "message": ""],
          ["key": "terms", "code": "required", "message": ""],
        ])

        add(SignInState(.finishProfile(FinishProfilePage(hold: hold, verify: false))), flow)
        add(SignInState(.finishProfile(FinishProfilePage(hold: hold, verify: true))), flow)
        add(
          SignInState(
            .finishProfile(FinishProfilePage(hold: hold, verify: false)),
            alert: refusal("server_error", status: 500)),
          flow)
        add(
          SignInState(
            .finishProfile(FinishProfilePage(hold: hold, verify: false, problems: problems))), flow)
      }

      // MARK: Invitations

      mutating func invitation() throws {
        let flow = try flow()
        let inviteEmail = "grace@example.test"
        let later = "2030-01-01T00:00:00.000Z"

        func invite(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> InvitationInfo {
          var json: [String: Any] = [
            "email": inviteEmail, "intent": "activate", "organization_name": NSNull(),
            "node_name": NSNull(), "role_name": NSNull(), "effective_from": NSNull(),
            "effective_to": NSNull(), "inviter_name": "Ada Lovelace", "proof_methods": ["session"],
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

        /// A grant taking `proofs`; `readAsInvitee` is the API's answer to whether the session it
        /// was read with is the invitee's (`signed_in_as_invitee`), which decides the screen.
        func grant(_ proofs: [String], readAsInvitee: Bool? = nil) throws -> InvitationInfo {
          try invite {
            $0["signed_in_as_invitee"] = readAsInvitee ?? NSNull()
            $0["intent"] = "grant"
            $0["organization_name"] = "Initrode"
            $0["role_name"] = "Member"
            $0["effective_from"] = later
            $0["proof_methods"] = proofs
            $0["signup_fields"] = NSNull()
          }
        }

        func page(_ info: InvitationInfo, _ change: (inout AcceptInvitePage) -> Void = { _ in })
          -> SignInState
        {
          var page = AcceptInvitePage(token: "invite", invite: info)

          change(&page)

          return SignInState(.acceptInvite(page))
        }

        let activate = try invite()
        let firstNameRequired: [SignupFieldProblem] = try decode([
          ["key": "first_name", "code": "required", "message": ""]
        ])
        let typed = FormFields(firstName: "Grace", lastName: "Hopper")

        add(page(activate), flow, fields: typed)

        var mismatch = page(activate) { $0.errorField = .confirmPassword }

        add(mismatch, flow, fields: typed)
        mismatch.alert = refusal("auth.password_breached")
        add(mismatch, flow, fields: typed)
        add(
          page(activate) {
            $0.problems = firstNameRequired
          }, flow)
        add(
          page(
            try invite {
              $0["intent"] = "password_reset"
              $0["signup_fields"] = NSNull()
            }), flow)

        let addToApp = try invite {
          $0["intent"] = "add_to_app"
          $0["proof_methods"] = ["password", "session"]
          $0["signup_fields"] = NSNull()
        }

        add(page(addToApp), flow)
        add(
          page(
            try invite {
              $0["intent"] = "add_to_app"
              $0["signup_fields"] = NSNull()
            }), flow)

        let both = try grant(["password", "session"])
        let bothAsOther = try grant(["password", "session"], readAsInvitee: false)

        add(page(both), flow)
        add(page(bothAsOther), flow, signedInEmail: Self.email)
        add(page(bothAsOther) { $0.preferPassword = true }, flow, signedInEmail: Self.email)
        add(
          page(try grant(["password", "session"], readAsInvitee: true)), flow,
          signedInEmail: inviteEmail)
        add(page(both) { $0.errorField = .password }, flow)

        let sessionOnly = try grant(["session"])

        add(page(sessionOnly), flow)
        add(page(try grant(["session"], readAsInvitee: false)), flow, signedInEmail: Self.email)
        add(page(try grant(["session"], readAsInvitee: true)), flow, signedInEmail: inviteEmail)

        for refusal in [
          InviteRefusal.invalid, .expired, .revoked, .accepted, .superseded, .windowEnded,
          .unavailable, .inactive,
        ] {
          add(
            SignInState(
              .acceptInvite(
                AcceptInvitePage(
                  token: "invite", refusal: refusal,
                  endedAt: refusal == .windowEnded ? "2026-01-01T00:00:00.000Z" : nil))),
            flow)
        }

        add(SignInState(.acceptInvite(AcceptInvitePage(token: "invite"))), flow)

        let accepted: AcceptedInvitation = try decode([
          "intent": "activate", "app_name": "Analytical Engine", "organization_name": NSNull(),
          "node_name": NSNull(), "role_name": NSNull(), "effective_from": NSNull(),
          "already_member": false,
        ])

        add(page(activate) { $0.accepted = accepted }, flow)
      }

      // MARK: Signed in

      mutating func signedIn() throws {
        add(SignInState(.signedIn(identity: try identity())), try flow())
      }
    }
  }
#endif
