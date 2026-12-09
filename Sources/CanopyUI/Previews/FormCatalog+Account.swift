#if DEBUG
  import Canopy
  import Foundation

  extension FormCatalog {
    /// One state of the account form, with what its describers need beside it.
    struct AccountEntry: Identifiable {
      /// `<group>/<state>`, unique in the catalog.
      let id: String
      let state: AccountState
      let config: DirectAuthConfig
      let words: Words
      /// What is typed when the state is opened.
      let fields: FormFields
      let activity: Activity?
      let platform: FormPlatform
      let hasReturnURL: Bool
      /// The security settings a change screen reads what the person holds from.
      let data: AccountOverview?

      var group: String {
        String(id.split(separator: "/").first ?? "")
      }

      var name: String {
        String(id.split(separator: "/").dropFirst().joined(separator: "/"))
      }

      /// The screen, as the describers draw it with `typed` in its fields. Dates are written in
      /// UTC so a state reads the same on every device.
      func content(_ typed: FormFields) -> ScreenContent {
        AccountScreens(
          config: config, words: words, fields: typed, activity: activity, platform: platform,
          hasReturnURL: hasReturnURL, timeZone: TimeZone(identifier: "UTC") ?? .current,
          data: data
        ).describe(state)
      }
    }

    /// The account form's words: `accountText`, as `get_text` answers a read naming the account
    /// form, or the recorded sign-in words where there is none.
    static func accountText(_ text: DirectAuthText, own: Data?) throws -> DirectAuthText {
      guard let own else {
        return text
      }

      return try JSONDecoder().decode(DirectAuthText.self, from: own)
    }

    /// The account form's failed loads: the failure in the words when they were read, and in the
    /// built-in English when they were not. The account form has no Cancel.
    static func accountLoads(_ words: Words, footer: FormFooter?) -> [LoadEntry] {
      let error = CanopyError.unreachable(
        url: URL(fileURLWithPath: "/"), reason: "The catalog's failed load.")
      let worded = LoadFailure(
        error: error, message: words.get(.commonGenericError), retry: FallbackWords.retry,
        cancel: FallbackWords.cancel, footer: footer)
      let plain = LoadFailure(
        error: error, message: FallbackWords.accountMessage, retry: FallbackWords.retry,
        cancel: FallbackWords.cancel)

      return [
        LoadEntry(
          id: "load/account-failed", status: .failed(worded, showsCancel: false), themed: true),
        LoadEntry(
          id: "load/account-failed-plain", status: .failed(plain, showsCancel: false),
          themed: false),
      ]
    }

    /// A state of the account form's name as the catalog groups it, `<group>/<state>`: the
    /// screen, then what it shows (which sections and lists, or where the profile's changes
    /// stand), then the message in its alert slot and whether the input checks stopped it.
    static func accountStateName(_ state: AccountState) -> String {
      var parts: [String]
      let group: String

      switch state.page {
      case .security(let data):
        let twoStepOn = data.factors.contains(where: \.countsAsSecondFactor)

        group = "account-security"
        parts = [
          twoStepOn
            ? "two-step-on" : data.security.canAddSecondFactor ? "two-step-off" : "no-two-step"
        ]
        parts += flag(!data.devices.isEmpty, "trusted")
      case .profile(let page):
        group = "account-profile"
        parts = flag(page.profile.nameManaged, "managed")
        parts +=
          flag(!page.problems.isEmpty, "refused") + flag(page.saved, "saved")
          + flag(page.edited, "edited")

        if parts.isEmpty || parts == ["managed"] {
          parts.append("open")
        }
      case .ended:
        group = "account-ended"
        parts = ["ended"]
      case .signedOut:
        group = "account-ended"
        parts = ["signed-out"]
      default:
        (group, parts) = changeName(state.page)
      }

      if let alert = state.alert {
        parts.append("alert-\(alert.tone.rawValue)")
      }

      if !state.invalid.isEmpty {
        parts.append("invalid")
      }

      return "\(group)/\(parts.joined(separator: "-"))"
    }

    /// A change screen's group and what it shows: what was refused, what was chosen, whether
    /// its code was sent.
    private static func changeName(_ page: AccountPage) -> (String, [String]) {
      var parts: [String]
      let group: String

      switch page {
      case .password(let form):
        group = "account-password"
        parts = formFlags(form)
      case .email(let page):
        group = "account-email"
        parts = flag(page.ssoManaged, "sso-managed") + formFlags(page.form)
      case .emailCode:
        group = "account-email-code"
        parts = []
      case .linked(let linked):
        group = "account-linked"
        parts = [linked.action.rawValue] + formFlags(linked.form)
      case .stepUp(let step):
        group = "account-step-up"
        parts =
          [purposeName(step.purpose)] + (step.active.map { ["chose-\(dashed($0.rawValue))"] } ?? [])
        parts += flag(step.fieldError, "refused") + flag(step.webauthnFailed, "passkey-failed")
      case .firstProof(let proof):
        group = "account-first-proof"
        parts = [purposeName(proof.purpose)] + flag(proof.codeSent, "code-sent")
        parts += proof.errorField.map { ["refused-\(dashed($0.rawValue))"] } ?? []
      case .addMethod:
        group = "account-add-method"
        parts = []
      case .addTotp(let setup):
        group = "account-add-totp"
        parts =
          flag(setup.expired, "expired") + flag(setup.codeRejected, "code-rejected")
          + flag(setup.appNotOpened, "no-app")
      case .addWebAuthn(let passkey, let failed):
        group = "account-add-key"
        parts = [passkey ? "passkey" : "security-key"] + flag(failed, "failed")
      case .codes(let codes):
        group = "account-codes"
        parts = flag(codes.ackError, "unticked")
      case .confirm(let kind):
        group = "account-confirm"
        parts = [dashed(kind.rawValue)]
      case .security, .profile, .ended, .signedOut:
        group = "account"
        parts = []
      }

      return (group, parts.isEmpty ? ["open"] : parts)
    }

    /// What a change form shows beyond its fields.
    private static func formFlags(_ form: ChangeForm) -> [String] {
      flag(form.codeSent, "code-sent")
        + (form.selected.map { ["chose-\(dashed($0.rawValue))"] } ?? [])
        + (form.errorField.map { ["refused-\(dashed($0.rawValue))"] } ?? [])
        + flag(form.webauthnFailed, "passkey-failed")
    }

    private static func purposeName(_ purpose: AccountPurpose) -> String {
      switch purpose {
      case .add:
        return "add"
      case .addPasskey:
        return "add-passkey"
      case .remove(_, _, let passkey):
        return passkey ? "remove-passkey" : "remove"
      case .regenerate:
        return "regenerate"
      }
    }

    private static func dashed(_ name: String) -> String {
      name.replacingOccurrences(of: "_", with: "-")
    }

    private static func flag(_ on: Bool, _ name: String) -> [String] {
      on ? [name] : []
    }
  }

  // MARK: - Building the states

  extension FormCatalog {
    /// Builds the account form's entries, each on the configuration its state needs.
    struct AccountBuilder {
      let base: [String: Any]
      let words: Words
      var entries: [AccountEntry] = []

      static let phone = FormPlatform(passkeys: true, webAuthn: true)

      /// The configuration with `change` applied.
      func config(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> DirectAuthConfig {
        var config = base

        // A phone app the Environment runs passkeys for; a state without them says so.
        config["native_passkeys_available"] = true
        change(&config)

        return try AccountSamples.decode(config)
      }

      /// Adds `state` under its name, with `variant` after `~` where the name is taken.
      mutating func add(
        _ state: AccountState, _ config: DirectAuthConfig, variant: String? = nil,
        fields: FormFields? = nil, activity: FormAction? = nil, platform: FormPlatform = phone,
        hasReturnURL: Bool = true, data: AccountOverview? = nil
      ) {
        let name = FormCatalog.accountStateName(state)
        let id = variant.map { "\(name)~\($0)" } ?? name
        var typed = fields ?? FormFields()

        if fields == nil, case .profile(let page) = state.page {
          typed = ProfileForm(config: config, words: words, profile: page.profile).fields
        }

        var held = data

        if held == nil, case .security(let overview) = state.page {
          held = overview
        }

        entries.append(
          AccountEntry(
            id: id, state: state, config: config, words: words, fields: typed,
            activity: activity.map { Activity(action: $0) }, platform: platform,
            hasReturnURL: hasReturnURL, data: held))
      }

      mutating func build() throws {
        try security()
        try profile()
        try ended()
        try notices()
        try changes()
      }

      // MARK: The security settings

      mutating func security() throws {
        let plain = try config()
        let none = try AccountSamples.plain()
        let full = try AccountSamples.full()

        add(AccountState(.security(none)), plain)
        add(
          AccountState(.security(none)), plain, variant: "no-passkeys",
          platform: FormPlatform(
            passkeys: false, webAuthn: true))
        add(
          AccountState(
            .security(none),
            alert: FormMessage(tone: .error, text: words.get(.commonGenericError))),
          plain)

        var hidden = none

        hidden.security = try AccountSamples.security {
          $0["can_add_second_factor"] = false
          $0["can_add_sign_in_passkey"] = false
        }
        add(AccountState(.security(hidden)), plain)

        var other = hidden

        other.security = try AccountSamples.security {
          $0["can_add_second_factor"] = false
          $0["can_change_password"] = false
          $0["can_set_password"] = true
          $0["can_change_email"] = false
        }
        add(AccountState(.security(other)), plain, variant: "set-password-email-managed")

        add(AccountState(.security(full)), plain)
        add(AccountState(.security(full)), plain, variant: "no-return-url", hasReturnURL: false)
        add(AccountState(.security(full)), plain, variant: "busy", activity: .signOutSession("s2"))
        add(
          AccountState(
            .security(full),
            alert: FormMessage(tone: .success, text: words.get(.noticeSessionSignedOut))),
          plain)

        var settled = full

        settled.devices = []
        settled.sessions = Array(full.sessions.prefix(2))
        settled.sessionsTotal = 2
        settled.factors = full.factors.filter { $0.allowed }
        settled.security = try AccountSamples.security {
          $0["two_step_enabled"] = true
          $0["recovery_codes_remaining"] = 3
          $0["can_add_second_factor"] = false
        }
        add(AccountState(.security(settled)), plain)

        // A security key is the only method the Environment allows, and this device cannot use
        // one: nothing offers to add a method.
        let keyUnusable = FormPlatform(passkeys: false, webAuthn: false)
        var keyOnlyOff = none
        var keyOnlyOn = full

        keyOnlyOff.security = try AccountSamples.security {
          $0["second_factor_kinds"] = ["webauthn"]
        }
        keyOnlyOn.security = try AccountSamples.security {
          $0["two_step_enabled"] = true
          $0["recovery_codes_remaining"] = 8
          $0["step_up_proofs"] = ["totp", "webauthn", "recovery_code"]
          $0["second_factor_kinds"] = ["webauthn"]
        }
        add(
          AccountState(.security(keyOnlyOff)), plain, variant: "key-unusable",
          platform: keyUnusable)
        add(
          AccountState(.security(keyOnlyOn)), plain, variant: "key-unusable",
          platform: keyUnusable)
      }

      // MARK: The profile

      mutating func profile() throws {
        let names = try config()
        let own = try config { $0["signup_fields"] = AccountSamples.profileFields() }
        let allLocked = try config {
          $0["signup_fields"] = AccountSamples.profileFields(
            locked: ["company", "about", "team", "seats", "newsletter", "employee_id"])
        }
        let answered = try AccountSamples.profile { $0["profile"] = AccountSamples.answers }
        let managed = try AccountSamples.profile {
          $0["profile"] = AccountSamples.answers
          $0["name_managed"] = true
        }
        let edited = FormFields(
          firstName: "Augusta", lastName: "Lovelace",
          profile: ProfileForm.formValues(answered.profile).merging(["company": "Babbage & Co"]) {
            $1
          })
        let page = ProfilePage(profile: answered)
        var editing = page

        editing.edited = true

        add(AccountState(.profile(page)), own)
        add(
          AccountState(.profile(ProfilePage(profile: try AccountSamples.profile()))), names,
          variant: "names-only")
        add(AccountState(.profile(ProfilePage(profile: managed))), own)
        add(AccountState(.profile(ProfilePage(profile: managed))), allLocked, variant: "read-only")
        add(AccountState(.profile(editing)), own, fields: edited)
        add(AccountState(.profile(editing)), own, variant: "clean")
        add(
          AccountState(.profile(editing)), own, variant: "saving", fields: edited,
          activity: .saveProfile)
        add(AccountState(.profile(ProfilePage(profile: answered, saved: true))), own)
        add(
          AccountState(
            .profile(page), alert: FormMessage(tone: .error, text: words.get(.profileConflict))),
          own)

        func problem(_ key: String, _ code: String) throws -> SignupFieldProblem {
          try AccountSamples.decode(["key": key, "code": code, "message": ""])
        }

        let refusedOne = ProfilePage(
          profile: answered, problems: [try problem("company", "required")])
        let refusedTwo = ProfilePage(
          profile: answered,
          problems: [try problem("company", "required"), try problem("seats", "too_high")])
        let stray = ProfilePage(profile: answered, problems: [try problem("retired", "not_asked")])
        var cleared = FormFields(
          firstName: "Ada", lastName: "Lovelace", profile: ProfileForm.formValues(answered.profile))

        cleared.profile["company"] = ""
        add(AccountState(.profile(refusedOne)), own, fields: cleared)
        add(AccountState(.profile(refusedTwo)), own, variant: "two", fields: cleared)
        add(AccountState(.profile(stray)), own, variant: "stray")

        var invalid = AccountState(.profile(editing))

        invalid.invalid = [
          InvalidInput(key: .profile("company"), problem: .required, action: .saveProfile)
        ]
        add(invalid, own, fields: cleared)
      }

      // MARK: The session ending

      mutating func ended() throws {
        let plain = try config()

        add(AccountState(.ended), plain)
        add(AccountState(.signedOut), plain)
      }

      // MARK: What an action did

      /// The security settings saying what each change did.
      mutating func notices() throws {
        let plain = try config()
        let none = try AccountSamples.plain()
        let named: [(String, AccountWordingKey, String?)] = [
          ("password-set", .noticePasswordSet, nil),
          ("password-changed", .noticePasswordChanged, nil),
          ("email-changed", .noticeEmailChanged, nil),
          ("account-linked", .noticeAccountLinked, "GitHub"),
          ("account-unlinked", .noticeAccountUnlinked, "Google"),
          ("method-added", .noticeMethodAdded, "Authenticator"),
          ("method-removed", .noticeMethodRemoved, "YubiKey 5C"),
          ("passkey-added", .noticePasskeyAdded, "MacBook Touch ID"),
          ("codes-regenerated", .noticeCodesRegenerated, nil),
          ("devices-revoked", .noticeDevicesRevoked, nil),
          ("other-sessions-signed-out", .noticeOtherSessionsSignedOut, nil),
        ]

        for (variant, key, name) in named {
          let text = words.get(key, name.map { ["name": .init($0)] } ?? [:])

          add(
            AccountState(.security(none), alert: FormMessage(tone: .success, text: text)), plain,
            variant: variant)
        }

        var refused = try AccountSamples.full()

        refused.factors = []
        add(
          AccountState(
            .security(refused),
            alert: FormMessage(
              tone: .error,
              text: words.get(.linkedAccountsRefusalsLinkTaken, ["name": .init("GitHub")]))),
          plain, variant: "link-taken")
      }

      // MARK: The change screens

      mutating func changes() throws {
        try password()
        try email()
        try linked()
        try stepUp()
        try firstProof()
        try adding()
        try codesAndConfirm()
      }

      /// The overview a change screen reads, with `proofs` as the person's `step_up_proofs`.
      func held(
        _ proofs: [String], _ change: (inout [String: Any]) -> Void = { _ in }
      ) throws -> AccountOverview {
        var data = try AccountSamples.plain()

        data.security = try AccountSamples.security {
          $0["step_up_proofs"] = proofs
          $0["recovery_codes_remaining"] = proofs.contains("recovery_code") ? 8 : 0
          change(&$0)
        }

        return data
      }

      /// The overview of a person who signs in with no password and no second factor.
      func emailOnly() throws -> AccountOverview {
        try held(["email_code"]) {
          $0["can_change_password"] = false
          $0["can_set_password"] = true
        }
      }

      func error(_ key: AccountWordingKey, _ vars: WordVars = [:]) -> FormMessage {
        FormMessage(tone: .error, text: words.get(key, vars))
      }

      mutating func password() throws {
        let plain = try config()
        let byPassword = try held(["password"])
        let factors = try held(["webauthn", "totp", "recovery_code"])
        let totp = try held(["totp"])
        let passkeyOnly = try held(["webauthn"])
        let email = try emailOnly()

        add(AccountState(.password(ChangeForm())), plain, data: byPassword)
        add(
          AccountState(.password(ChangeForm())), plain, variant: "busy",
          activity: .savePassword, data: byPassword)
        add(
          AccountState(
            .password(ChangeForm(errorField: .currentPassword, codeSent: true)),
            alert: error(.accountCurrentIncorrect)), plain, data: byPassword)
        add(
          AccountState(
            .password(ChangeForm(errorField: .confirmPassword, codeSent: true)),
            alert: error(.passwordMismatch)), plain, data: byPassword)
        add(
          AccountState(
            .password(ChangeForm(errorField: .newPassword, codeSent: true)),
            alert: error(.accountBreached)), plain, data: byPassword)
        add(
          AccountState(
            .password(ChangeForm(errorField: .newPassword, codeSent: true)),
            alert: error(
              .accountLength,
              [
                "min": .init(plain.passwordPolicy.minLength),
                "max": .init(plain.passwordPolicy.maxLength),
              ])), plain, variant: "length", data: byPassword)
        add(AccountState(.password(ChangeForm())), plain, variant: "factors", data: factors)
        add(
          AccountState(.password(ChangeForm(selected: .totp))), plain, variant: "factors",
          data: factors)
        add(
          AccountState(
            .password(ChangeForm(selected: .webauthn, codeSent: true, webauthnFailed: true))),
          plain, data: factors)
        add(
          AccountState(
            .password(ChangeForm(errorField: .code, selected: .totp, codeSent: true)),
            alert: error(.stepUpInvalid)), plain, data: factors)
        add(AccountState(.password(ChangeForm())), plain, variant: "one-factor", data: totp)
        add(
          AccountState(.password(ChangeForm())), plain, variant: "passkey-unusable",
          platform: FormPlatform(passkeys: false, webAuthn: false), data: passkeyOnly)
        add(AccountState(.password(ChangeForm())), plain, variant: "set-email-code", data: email)
        add(AccountState(.password(ChangeForm(codeSent: true))), plain, variant: "set", data: email)
      }

      mutating func email() throws {
        let plain = try config()
        let byPassword = try held(["password"])
        let factors = try held(["webauthn", "totp", "recovery_code"])
        let email = try emailOnly()
        let typed = FormFields(email: "ada@analytical.example")

        add(AccountState(.email(EmailPage())), plain, data: byPassword)
        add(AccountState(.email(EmailPage())), plain, variant: "factors", data: factors)
        add(AccountState(.email(EmailPage())), plain, variant: "email-code", data: email)
        add(
          AccountState(.email(EmailPage(form: ChangeForm(codeSent: true)))), plain, data: email)
        add(
          AccountState(
            .email(
              EmailPage(
                form: ChangeForm(errorField: .newEmail, codeSent: true),
                newEmail: AccountSamples.email)),
            alert: error(.accountSameEmail)), plain,
          fields: FormFields(email: AccountSamples.email),
          data: byPassword)
        add(
          AccountState(
            .email(
              EmailPage(
                form: ChangeForm(errorField: .currentPassword, codeSent: true),
                newEmail: typed.email)),
            alert: error(.accountCurrentIncorrect)), plain, fields: typed, data: byPassword)
        add(
          AccountState(.email(EmailPage(form: ChangeForm(codeSent: true), ssoManaged: true))),
          plain, data: byPassword)
        add(
          AccountState(.email(EmailPage())), plain, variant: "busy", fields: typed,
          activity: .requestEmailChange, data: byPassword)
        add(AccountState(.emailCode(email: typed.email)), plain, data: byPassword)
        add(
          AccountState(.emailCode(email: typed.email), alert: error(.formEmailChangeCodeInvalid)),
          plain, data: byPassword)
      }

      mutating func linked() throws {
        let plain = try config()
        let byPassword = try held(["password"])
        let factors = try held(["webauthn", "totp", "recovery_code"])
        let email = try emailOnly()
        let link = LinkedPage(action: .link, id: "github", name: "GitHub")
        let unlink = LinkedPage(action: .unlink, id: "l1", name: "Google")
        var sent = link

        sent.form = ChangeForm(codeSent: true)

        var wrong = link

        wrong.form = ChangeForm(errorField: .currentPassword, codeSent: true)

        add(AccountState(.linked(link)), plain, data: byPassword)
        add(AccountState(.linked(link)), plain, variant: "factors", data: factors)
        add(AccountState(.linked(link)), plain, variant: "email-code", data: email)
        add(AccountState(.linked(sent)), plain, data: email)
        add(
          AccountState(.linked(wrong), alert: error(.accountCurrentIncorrect)), plain,
          data: byPassword)
        add(
          AccountState(
            .linked(sent),
            alert: error(.linkedAccountsRefusalsAlreadyLinked, ["name": .init("GitHub")])),
          plain, variant: "already-linked", data: byPassword)
        add(
          AccountState(.linked(link)), plain, variant: "linking", activity: .submitLinked,
          data: byPassword)
        add(AccountState(.linked(unlink)), plain, data: byPassword)
        add(
          AccountState(.linked(unlink)), plain, variant: "unlinking", activity: .submitLinked,
          data: byPassword)

        var last = unlink

        last.form = ChangeForm(codeSent: true)
        add(
          AccountState(.linked(last), alert: error(.linkedAccountsRefusalsLastSignInMethod)),
          plain, variant: "last-sign-in-method", data: email)
      }

      mutating func stepUp() throws {
        let plain = try config()
        let factors = try held(["webauthn", "totp", "recovery_code"])
        let none = try held([])
        let codesOnly = try held(["password"]) { $0["recovery_codes_remaining"] = 4 }
        let remove = AccountPurpose.remove(id: "f2", label: "Authenticator", passkey: false)
        let removePasskey = AccountPurpose.remove(
          id: "f1", label: "MacBook Touch ID", passkey: true)

        add(AccountState(.stepUp(StepUpPage(purpose: .add))), plain, data: factors)
        add(
          AccountState(.stepUp(StepUpPage(purpose: .add, active: .webauthn))), plain, data: factors)
        add(
          AccountState(.stepUp(StepUpPage(purpose: .add, active: .webauthn))), plain,
          variant: "busy", activity: .proveWithPasskey, data: factors)
        add(
          AccountState(.stepUp(StepUpPage(purpose: .add, active: .webauthn, webauthnFailed: true))),
          plain, data: factors)
        add(
          AccountState(.stepUp(StepUpPage(purpose: .add, active: .recoveryCode))), plain,
          data: factors)
        add(
          AccountState(
            .stepUp(StepUpPage(purpose: .add, active: .totp, fieldError: true)),
            alert: error(.stepUpInvalid)), plain, data: factors)
        add(AccountState(.stepUp(StepUpPage(purpose: .addPasskey))), plain, data: factors)
        add(AccountState(.stepUp(StepUpPage(purpose: remove))), plain, data: factors)
        add(AccountState(.stepUp(StepUpPage(purpose: removePasskey))), plain, data: factors)
        add(AccountState(.stepUp(StepUpPage(purpose: .regenerate))), plain, data: factors)
        add(
          AccountState(.stepUp(StepUpPage(purpose: .regenerate))), plain, variant: "codes-only",
          data: codesOnly)
        add(
          AccountState(.stepUp(StepUpPage(purpose: .regenerate))), plain, variant: "no-factor",
          data: none)
        add(
          AccountState(.stepUp(StepUpPage(purpose: .add))), plain, variant: "no-factor",
          data: try held([]) { $0["can_add_second_factor"] = false })
      }

      mutating func firstProof() throws {
        let plain = try config()
        let byPassword = try held(["password"])
        let email = try emailOnly()
        let none = try held([])
        let remove = AccountPurpose.remove(id: "f1", label: "MacBook Touch ID", passkey: true)

        add(AccountState(.firstProof(FirstProofPage(purpose: .add))), plain, data: byPassword)
        add(
          AccountState(
            .firstProof(
              FirstProofPage(purpose: .add, codeSent: true, errorField: .currentPassword)),
            alert: error(.accountCurrentIncorrect)), plain, data: byPassword)
        add(
          AccountState(.firstProof(FirstProofPage(purpose: .add))), plain, variant: "email-code",
          data: email)
        add(
          AccountState(.firstProof(FirstProofPage(purpose: .add, codeSent: true))), plain,
          data: email)
        add(
          AccountState(
            .firstProof(FirstProofPage(purpose: .add, codeSent: true, errorField: .code)),
            alert: error(.stepUpInvalid)), plain, data: email)
        add(
          AccountState(.firstProof(FirstProofPage(purpose: .add))), plain, variant: "no-proof",
          data: none)
        add(
          AccountState(.firstProof(FirstProofPage(purpose: .addPasskey))), plain, data: byPassword)
        add(
          AccountState(.firstProof(FirstProofPage(purpose: .addPasskey))), plain,
          variant: "no-proof", data: none)
        add(AccountState(.firstProof(FirstProofPage(purpose: remove))), plain, data: byPassword)
        add(
          AccountState(.firstProof(FirstProofPage(purpose: remove))), plain, variant: "no-proof",
          data: none)
      }

      mutating func adding() throws {
        let plain = try config()
        let factors = try held(["webauthn", "totp", "recovery_code"])
        let totpOnly = try held(["password"]) { $0["second_factor_kinds"] = ["totp"] }
        let enrollment: TotpEnrollmentStart = try AccountSamples.decode([
          "enrollment_token": "enrollment", "otpauth_uri": "otpauth://totp/Example:ada",
          "manual_entry_key": "JBSWY3DPEHPK3PXP",
        ])
        let setup = TotpSetupPage(enrollment: enrollment)
        let labelled = FormFields(factorLabel: "iPhone")
        var noApp = setup

        noApp.appNotOpened = true

        var rejected = setup

        rejected.codeRejected = true

        var expired = setup

        expired.expired = true

        add(AccountState(.addMethod), plain, data: factors)
        add(AccountState(.addMethod), plain, variant: "totp-only", data: totpOnly)
        add(
          AccountState(.addMethod), plain, variant: "key-unusable",
          platform: FormPlatform(passkeys: false, webAuthn: false), data: factors)
        add(
          AccountState(.addMethod), plain, variant: "busy", activity: .startAuthenticatorSetup,
          data: factors)
        add(AccountState(.addTotp(setup)), plain, data: factors)
        add(AccountState(.addTotp(noApp)), plain, data: factors)
        add(AccountState(.addTotp(rejected)), plain, fields: labelled, data: factors)
        add(AccountState(.addTotp(expired)), plain, data: factors)
        add(
          AccountState(.addTotp(setup)), plain, variant: "busy", fields: labelled,
          activity: .verifyAuthenticator, data: factors)
        add(AccountState(.addWebAuthn(passkey: false, failed: false)), plain, data: factors)
        add(
          AccountState(.addWebAuthn(passkey: false, failed: false)), plain, variant: "busy",
          fields: FormFields(factorLabel: "YubiKey 5C"), activity: .addKey(passkey: false),
          data: factors)
        add(AccountState(.addWebAuthn(passkey: false, failed: true)), plain, data: factors)
        add(
          AccountState(.addWebAuthn(passkey: false, failed: false)), plain, variant: "unsupported",
          platform: FormPlatform(passkeys: false, webAuthn: false), data: factors)
        add(AccountState(.addWebAuthn(passkey: true, failed: false)), plain, data: factors)
        add(
          AccountState(.addWebAuthn(passkey: true, failed: false)), plain, variant: "adding",
          fields: FormFields(factorLabel: "iPhone"), activity: .addKey(passkey: true),
          data: factors)
        add(AccountState(.addWebAuthn(passkey: true, failed: true)), plain, data: factors)
        add(
          AccountState(.addWebAuthn(passkey: true, failed: false)), plain, variant: "unsupported",
          platform: FormPlatform(passkeys: false, webAuthn: true), data: factors)
      }

      mutating func codesAndConfirm() throws {
        let plain = try config()
        let data = try AccountSamples.full()
        let codes = [
          "a1b2-c3d4", "e5f6-g7h8", "j9k1-m2n3", "p4q5-r6s7", "t8u9-v1w2", "x3y4-z5a6",
          "b7c8-d9e1", "f2g3-h4j5", "k6m7-n8p9", "q1r2-s3t4",
        ]
        let page = CodesPage(codes: codes, done: nil)
        var unticked = page

        unticked.ackError = true

        add(AccountState(.codes(page)), plain, data: data)
        add(AccountState(.codes(unticked)), plain, data: data)
        add(AccountState(.confirm(.signOutEverywhere)), plain, data: data)
        add(
          AccountState(.confirm(.signOutEverywhere)), plain, variant: "this-device",
          fields: FormFields(includeThisDevice: true), data: data)
        add(
          AccountState(.confirm(.signOutEverywhere)), plain, variant: "busy",
          activity: .confirmChange, data: data)
        add(AccountState(.confirm(.revokeAllDevices)), plain, data: data)
      }
    }
  }
#endif
