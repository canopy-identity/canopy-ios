import Canopy
import Foundation

/// What a refused change says, and where: the message, the field it belongs under, a passkey that
/// did not prove it, an address the identity provider manages.
struct ChangeRefusal: Equatable {
  var message: FormMessage?
  var field: AccountField?
  var webauthnFailed = false
  var ssoManaged = false
}

/// A passkey or security key that did not prove it's them, as the web form's `PASSKEY_FAILED`.
struct PasskeyFailed: Error {}

/// The change screens' actions, each as the web account form's handler of the same screen: the
/// proof is given first, then the change; a refusal keeps the screen with what it says, and the
/// proof is dropped whatever the answer, so the next change asks again.
extension AccountModel {
  /// The codes a link or unlink is refused with, and the refusal each names, as
  /// `LINKED_ACCOUNT_REFUSALS`. Anything else is `failed`.
  static let linkRefusals: [String: AccountWordingKey] = [
    "social.link_taken": .linkedAccountsRefusalsLinkTaken,
    "social.provider_already_linked": .linkedAccountsRefusalsAlreadyLinked,
    "social.identity_sso_managed": .linkedAccountsRefusalsSsoManaged,
    "social.provider_not_enabled": .linkedAccountsRefusalsProviderOff,
    "social.provider_unavailable": .linkedAccountsRefusalsProviderUnreachable,
    "social.last_sign_in_method": .linkedAccountsRefusalsLastSignInMethod,
    "social.link_not_found": .linkedAccountsRefusalsNotFound,
    "mfa.step_up_email_code_not_offered": .linkedAccountsRefusalsCodeNotOffered,
    "mfa.email_otp_rate_limited": .linkedAccountsRefusalsCodeTooSoon,
  ]

  /// The link refusals that name the provider, as `NAMED_REFUSALS`: with no name to give, the
  /// form says only that something went wrong.
  static let namedLinkRefusals: Set<AccountWordingKey> = [
    .linkedAccountsRefusalsLinkTaken, .linkedAccountsRefusalsAlreadyLinked,
    .linkedAccountsRefusalsProviderOff, .linkedAccountsRefusalsProviderUnreachable,
    .linkedAccountsRefusalsFailed,
  ]

  /// The most characters of a name a notice gives.
  static let noticeNameLength = 80

  /// The language the form is shown in, which the emails it sends are written in.
  var language: String? {
    words?.text.language
  }

  // MARK: - What a refusal says

  /// What a change form says about a refusal, and the field it belongs to, as `#accountRefusal`.
  func accountRefusal(_ error: any Error) -> ChangeRefusal {
    guard let words else {
      return ChangeRefusal()
    }

    let own = { (key: AccountWordingKey, field: AccountField?) in
      ChangeRefusal(message: FormMessage(tone: .error, text: words.get(key)), field: field)
    }

    switch (error as? CanopyError)?.code {
    case "auth.current_password_incorrect":
      return own(.accountCurrentIncorrect, .currentPassword)
    case "auth.password_breached":
      return own(.accountBreached, .newPassword)
    case "auth.password_length":
      let policy = config?.passwordPolicy

      return ChangeRefusal(
        message: FormMessage(
          tone: .error,
          text: words.get(
            .accountLength,
            ["min": .init(policy?.minLength ?? 0), "max": .init(policy?.maxLength ?? 0)])),
        field: .newPassword)
    case "mfa.step_up_required", "mfa.step_up_invalid":
      return own(.stepUpInvalid, .code)
    case "auth.email_change_same_email":
      return own(.accountSameEmail, .newEmail)
    case "auth.email_change_sso_managed":
      var refusal = own(.accountSsoManaged, nil)

      refusal.ssoManaged = true

      return refusal
    default:
      return ChangeRefusal(message: words.refusal(error))
    }
  }

  /// What the security settings say about a refused link or unlink, as `#linkRefusal`.
  func linkRefusal(_ error: any Error, name: String) -> FormMessage? {
    guard let words else {
      return nil
    }

    let key =
      (error as? CanopyError)?.code.flatMap { Self.linkRefusals[$0] }
      ?? .linkedAccountsRefusalsFailed

    if Self.namedLinkRefusals.contains(key),
      name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    {
      return FormMessage(tone: .error, text: words.get(.commonGenericError))
    }

    return FormMessage(tone: .error, text: words.get(key, ["name": .init(name)]))
  }

  /// A change form's refusal, as `#changeRefused`: the proof is dropped, a session that ended
  /// ends the form, and a passkey that did not prove it shows in the fieldset.
  func changeRefused(_ error: any Error) async throws -> ChangeRefusal {
    await calls.clearStepUp()

    if SessionOver.ends(error) || error is CancellationError {
      throw error
    }

    if error is PasskeyFailed {
      return ChangeRefusal(webauthnFailed: true)
    }

    return accountRefusal(error)
  }

  /// The success alert for what an action did, as `#notice`: one that names something is said
  /// only with a name, trimmed and kept short.
  func notice(_ key: AccountWordingKey, name: String? = nil) -> FormMessage? {
    guard let words else {
      return nil
    }

    guard let name else {
      return FormMessage(tone: .success, text: words.get(key))
    }

    let named = String(
      name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.noticeNameLength))

    if named.isEmpty {
      return nil
    }

    return FormMessage(tone: .success, text: words.get(key, ["name": .init(named)]))
  }

  /// Back to the security settings, read afresh, saying what the action did; the proof is
  /// dropped on the way.
  func done(_ key: AccountWordingKey, name: String? = nil) async throws {
    await calls.clearStepUp()

    let said = notice(key, name: name)

    go(try await overview { _ in said })
  }

  // MARK: - Proving it's them

  /// Prove it's them with a second factor; a passkey that did not prove it throws
  /// `PasskeyFailed`, unless the session ended.
  func stepUp(_ factor: SecondProof, code: String) async throws {
    switch factor {
    case .webauthn:
      do {
        _ = try await calls.stepUpWithPasskey()
      } catch {
        if SessionOver.ends(error) || error is CancellationError {
          throw error
        }

        withdrawPasskeysIfUnavailable(error)

        throw PasskeyFailed()
      }
    case .totp:
      _ = try await calls.stepUpWithTotp(code)
    case .recoveryCode:
      _ = try await calls.stepUpWithRecoveryCode(code)
    }
  }

  /// Give the proof a change form carried, as `#proveForm`: the second factor chosen, or the
  /// emailed code. A password rides along with the change itself.
  func proveForm(_ form: ChangeForm, code: String) async throws {
    guard let security = data?.security else {
      return
    }

    switch Self.proof(security) {
    case .factors(let factors):
      try await stepUp(chosen(factors, form), code: code)
    case .emailCode:
      _ = try await calls.stepUpWithEmailCode(code)
    case .password, .none:
      break
    }
  }

  /// The factor a change form proves with: the only one, or the one its choice shows.
  func chosen(_ factors: [SecondProof], _ form: ChangeForm) -> SecondProof {
    if factors.count == 1, let only = factors.first {
      return only
    }

    return AccountScreens.activeProof(
      factors, selected: form.selected, passkeyUsable: screens?.platform.webAuthn == true)
  }

  /// "Email me a code" and "Send another code": the code that confirms it's them, then the
  /// screen with the code sent, or with why it was not.
  func sendStepUpCode(_ action: FormAction) async {
    guard var current = state else {
      return
    }

    await act(action) {
      var alert: FormMessage?

      do {
        try await self.calls.sendStepUpEmailCode(language: self.language)
      } catch {
        if SessionOver.ends(error) || error is CancellationError {
          throw error
        }

        alert = self.accountRefusal(error).message
      }

      current.page = Self.codeSent(current.page)
      current.alert = alert
      self.go(current)
    }
  }

  /// `page` once its code is sent, with nothing refused: the screen to type it in.
  static func codeSent(_ page: AccountPage) -> AccountPage {
    switch page {
    case .password:
      return .password(ChangeForm(codeSent: true))
    case .email:
      return .email(EmailPage(form: ChangeForm(codeSent: true)))
    case .linked(var linked):
      linked.form = ChangeForm(codeSent: true)

      return .linked(linked)
    case .firstProof(let proof):
      return .firstProof(FirstProofPage(purpose: proof.purpose, codeSent: true))
    default:
      return page
    }
  }

  /// Another factor chosen to prove it's them: a change form keeps what was typed; "Verify it's
  /// you" draws the factor's panel afresh.
  func chooseStepUpProof(_ factor: SecondProof) {
    guard !busy, !ending, var current = state else {
      return
    }

    switch current.page {
    case .password(var form):
      form.selected = factor
      current.page = .password(form)
    case .email(var page):
      page.form.selected = factor
      current.page = .email(page)
    case .linked(var page):
      page.form.selected = factor
      current.page = .linked(page)
    case .stepUp(var page):
      page.active = factor
      page.fieldError = false
      page.webauthnFailed = false
      current.page = .stepUp(page)
      current.alert = nil
      fields.code = ""
    default:
      return
    }

    redraw(current)
  }

  // MARK: - The password and the address

  /// Change the password, or set a first one, as `#passwordPage`'s submit: two new passwords that
  /// differ say so with no request.
  func savePassword() async {
    guard case .password(let form)? = state?.page, let security = data?.security else {
      return
    }

    guard drawnInputsPass(.savePassword) else {
      return
    }

    let typed = fields
    let setting = !security.canChangePassword
    let redraw = { (refusal: ChangeRefusal) in
      AccountState(
        .password(
          ChangeForm(
            errorField: refusal.field, selected: form.selected, codeSent: true,
            webauthnFailed: refusal.webauthnFailed)),
        alert: refusal.message)
    }

    if typed.password != typed.confirmPassword {
      guard !busy, !ending, let words else {
        return
      }

      fields.forgetSecrets()
      go(
        redraw(
          ChangeRefusal(
            message: FormMessage(tone: .error, text: words.get(.passwordMismatch)),
            field: .confirmPassword)))

      return
    }

    await act(.savePassword) {
      do {
        try await self.proveForm(form, code: typed.code)

        if setting {
          try await self.calls.setPassword(typed.password)
        } else {
          try await self.calls.changePassword(
            currentPassword: typed.currentPassword, newPassword: typed.password)
        }
      } catch {
        self.go(redraw(try await self.changeRefused(error)))

        return
      }

      try await self.done(setting ? .noticePasswordSet : .noticePasswordChanged)
    }
  }

  /// Ask for the new address, as `#emailPage`'s submit: the code goes to it, and the screen to
  /// type it follows.
  func requestEmailChange() async {
    guard case .email(let page)? = state?.page, let security = data?.security,
      drawnInputsPass(.requestEmailChange)
    else {
      return
    }

    let typed = fields

    await act(.requestEmailChange) {
      do {
        try await self.proveForm(page.form, code: typed.code)
        try await self.calls.requestEmailChange(
          newEmail: typed.email,
          currentPassword: security.canChangePassword ? typed.currentPassword : nil,
          language: self.language)
      } catch {
        let refusal = try await self.changeRefused(error)

        self.go(
          AccountState(
            .email(
              EmailPage(
                form: ChangeForm(
                  errorField: refusal.field, selected: page.form.selected, codeSent: true,
                  webauthnFailed: refusal.webauthnFailed),
                newEmail: typed.email, ssoManaged: refusal.ssoManaged)),
            alert: refusal.ssoManaged ? nil : refusal.message))

        return
      }

      await self.calls.clearStepUp()
      self.go(
        AccountState(
          .emailCode(
            email: typed.email.lowercased().trimmingCharacters(in: .whitespacesAndNewlines))))
    }
  }

  /// Confirm the new address with the code sent to it, as `#emailCodePage`'s submit.
  func confirmEmailChange() async {
    guard case .emailCode(let address)? = state?.page, let words,
      drawnInputsPass(.confirmEmailChange)
    else {
      return
    }

    let code = fields.code

    await act(.confirmEmailChange) {
      do {
        try await self.calls.confirmEmailChange(code: code)
      } catch let refused as CanopyError where refused.code == "auth.email_change_code_invalid" {
        self.go(
          AccountState(
            .emailCode(email: address),
            alert: FormMessage(tone: .error, text: words.get(.formEmailChangeCodeInvalid))))

        return
      }

      try await self.done(.noticeEmailChanged)
    }
  }

  // MARK: - Linked accounts

  /// Link or unlink the social account the screen names, as `#linkedPage`'s submit. Linking
  /// opens the provider's sign-in in the browser sheet and comes back to the app's return
  /// address; the screen then says it is linked, or why not. Closing the sheet leaves the person
  /// on the screen, drawn again with nothing said, to prove it's them again.
  func submitLinked() async {
    guard case .linked(let page)? = state?.page, let security = data?.security,
      drawnInputsPass(.submitLinked)
    else {
      return
    }

    let typed = fields
    let password = security.canChangePassword ? typed.currentPassword : nil
    let returnURL = options.returnURL

    await act(.submitLinked) {
      var result: DirectSignInResult?

      do {
        try await self.proveForm(page.form, code: typed.code)

        if page.action == .link {
          guard let returnURL else {
            return
          }

          result = try await self.calls.linkSocialAccount(
            provider: page.id, returnURL: returnURL, currentPassword: password)
        } else {
          try await self.calls.unlinkSocialAccount(id: page.id, currentPassword: password)
        }
      } catch {
        await self.calls.clearStepUp()

        // The form going away cancels the task; the browser sheet closed throws the same error
        // with the task still running.
        if SessionOver.ends(error) || (error is CancellationError && Task.isCancelled) {
          throw error
        }

        let code = (error as? CanopyError)?.code
        var refusal: ChangeRefusal

        if error is PasskeyFailed {
          refusal = ChangeRefusal(webauthnFailed: true)
        } else if error is CancellationError {
          refusal = ChangeRefusal()
        } else if code == "auth.current_password_incorrect" || code == "mfa.step_up_invalid"
          || code == "mfa.step_up_required"
        {
          refusal = self.accountRefusal(error)
        } else {
          refusal = ChangeRefusal(message: self.linkRefusal(error, name: page.name))
        }

        var next = page

        next.form = ChangeForm(
          errorField: refusal.field, selected: page.form.selected, codeSent: true,
          webauthnFailed: refusal.webauthnFailed)
        self.go(AccountState(.linked(next), alert: refusal.message))

        return
      }

      try await self.linkAnswered(result, page)
    }
  }

  /// What the link's return said: linked, back to the security settings saying so; refused,
  /// back to them saying why, as the web form says on its return.
  private func linkAnswered(_ result: DirectSignInResult?, _ page: LinkedPage) async throws {
    await calls.clearStepUp()

    switch result {
    case nil:
      try await done(.noticeAccountUnlinked, name: page.name)
    case .linked(let linked)?:
      let said = { (data: AccountOverview) in
        self.notice(
          .noticeAccountLinked,
          name: linked.slug.flatMap { slug in data.links.first { $0.slug == slug }?.label }
            ?? linked.label)
      }

      go(try await overview(said))
    case .error(let error)?:
      if SessionOver.ends(error) {
        throw error
      }

      let said = linkRefusal(error, name: page.name)

      go(try await overview { _ in said })
    case .step?, .signedOut?:
      go(try await overview())
    }
  }
}
