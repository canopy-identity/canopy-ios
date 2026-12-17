import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// The account form's change screens, call by call: the proof given first, then the change, what
/// a refusal leaves on the screen, what the security settings say after, and the proof dropped
/// whatever the answer.
@MainActor
@Suite("Account changes model")
struct AccountChangesModelTests {
  private final class Reported {
    var outcomes: [CanopyAccountOutcome] = []
    var opened: [URL] = []
  }

  private static let returnURL = URL(string: "com.example.app:/sso")

  private func model(
    _ calls: AccountStubCalls, _ reported: Reported = Reported(), webAuthn: Bool = true,
    opens: Bool = true
  ) -> AccountModel {
    AccountModel(
      calls: calls,
      options: CanopyAccountOptions(returnURL: Self.returnURL),
      platform: FormPlatform(passkeys: webAuthn, webAuthn: webAuthn),
      deviceLanguages: ["en"],
      timeZone: TimeZone(identifier: "UTC") ?? .current,
      openURL: { url in
        reported.opened.append(url)

        return opens
      },
      onOutcome: { reported.outcomes.append($0) })
  }

  /// The overview of someone who proves it's them with `proofs`.
  private static func held(
    _ proofs: [String], _ change: (inout [String: Any]) -> Void = { _ in }
  ) throws -> AccountOverview {
    var data = try AccountSamples.full()

    data.security = try AccountSamples.security {
      $0["step_up_proofs"] = proofs
      $0["recovery_codes_remaining"] = proofs.contains("recovery_code") ? 8 : 0
      $0["linkable_social_providers"] = [
        AccountSamples.provider("github", kind: "github", label: "GitHub")
      ]
      change(&$0)
    }

    return data
  }

  /// The overview of someone with no password and no second factor.
  private static func emailOnly() throws -> AccountOverview {
    try held(["email_code"]) {
      $0["can_change_password"] = false
      $0["can_set_password"] = true
    }
  }

  private func loaded(_ overview: AccountOverview? = nil, webAuthn: Bool = true) async throws -> (
    AccountModel, AccountStubCalls, Reported
  ) {
    let calls = try AccountStubCalls(overview: overview ?? Self.held(["password"]))
    let reported = Reported()
    let model = model(calls, reported, webAuthn: webAuthn)

    await model.load()

    return (model, calls, reported)
  }

  private func alert(_ model: AccountModel) -> FormMessage? {
    model.state?.alert
  }

  private func success(_ key: AccountWordingKey, _ name: String? = nil) -> FormMessage {
    FormMessage(
      tone: .success,
      text: name.map { "\(FormFixtures.said(key)) \($0)" } ?? FormFixtures.said(key))
  }

  private func error(_ key: AccountWordingKey, _ values: String...) -> FormMessage {
    FormMessage(tone: .error, text: ([FormFixtures.said(key)] + values).joined(separator: " "))
  }

  private func isSecurity(_ model: AccountModel) -> Bool {
    if case .security? = model.state?.page {
      return true
    }

    return false
  }

  // MARK: - The password

  @Test("change password: the current and the new sent, then the security settings say so")
  func changePassword() async throws {
    let (model, calls, _) = try await loaded()

    await model.run(.openChange(.password))
    model.fields.currentPassword = "old secret"
    model.fields.password = "new secret"
    model.fields.confirmPassword = "new secret"
    await model.run(.savePassword)

    #expect(calls.calls("change_password") == ["change_password old secret new secret"])
    #expect(isSecurity(model))
    #expect(alert(model) == success(.noticePasswordChanged))
    #expect(calls.calls("clear_step_up").count >= 1)
    #expect(model.fields.currentPassword.isEmpty && model.fields.password.isEmpty)
  }

  @Test("passwords do not match: said under the confirmation with no request, the fields emptied")
  func passwordsDoNotMatch() async throws {
    let (model, calls, _) = try await loaded()

    await model.run(.openChange(.password))
    model.fields.currentPassword = "old secret"
    model.fields.password = "new secret"
    model.fields.confirmPassword = "other secret"
    await model.run(.savePassword)

    #expect(calls.calls("change_password").isEmpty)
    #expect(
      model.state
        == AccountState(
          .password(ChangeForm(errorField: .confirmPassword, codeSent: true)),
          alert: error(.passwordMismatch)))
    #expect(model.fields.password.isEmpty && model.fields.confirmPassword.isEmpty)
  }

  @Test(
    "a refused password says why under its field",
    arguments: [
      (
        "auth.current_password_incorrect", AccountField.currentPassword,
        AccountWordingKey.accountCurrentIncorrect
      ),
      ("auth.password_breached", .newPassword, .accountBreached),
    ])
  func passwordRefused(code: String, field: AccountField, key: AccountWordingKey) async throws {
    let (model, calls, _) = try await loaded()

    calls.refusals.withLock { $0["change_password"] = AccountStubCalls.refusal(code) }
    await model.run(.openChange(.password))
    model.fields.currentPassword = "old"
    model.fields.password = "new secret"
    model.fields.confirmPassword = "new secret"
    await model.run(.savePassword)

    #expect(
      model.state
        == AccountState(
          .password(ChangeForm(errorField: field, codeSent: true)), alert: error(key)))
    #expect(calls.calls("clear_step_up").count == 1)
  }

  @Test("a password too long or short names the policy's bounds")
  func passwordLength() async throws {
    let (model, calls, _) = try await loaded()
    let policy = try #require(model.config?.passwordPolicy)

    calls.refusals.withLock {
      $0["change_password"] = AccountStubCalls.refusal("auth.password_length")
    }
    await model.run(.openChange(.password))
    model.fields.password = "x"
    model.fields.confirmPassword = "x"
    model.fields.currentPassword = "secret"
    await model.run(.savePassword)

    #expect(alert(model) == error(.accountLength, "\(policy.minLength)", "\(policy.maxLength)"))
  }

  @Test("set a password with an emailed code: Email me a code, the code, then the password")
  func setPasswordWithEmailCode() async throws {
    let (model, calls, _) = try await loaded(Self.emailOnly())

    await model.run(.openChange(.password))

    #expect(model.content?.focus == .button(.sendStepUpCode))

    await model.run(.sendStepUpCode)

    #expect(calls.calls("send_step_up_email_code") == ["send_step_up_email_code en"])
    #expect(model.state == AccountState(.password(ChangeForm(codeSent: true))))

    model.fields.code = "123456"
    model.fields.password = "first secret"
    model.fields.confirmPassword = "first secret"
    await model.run(.savePassword)

    #expect(calls.calls("step_up_email_code") == ["step_up_email_code 123456"])
    #expect(calls.calls("set_password") == ["set_password first secret"])
    #expect(alert(model) == success(.noticePasswordSet))
  }

  @Test("a code asked for too soon keeps the form with why")
  func codeTooSoon() async throws {
    let (model, calls, _) = try await loaded(Self.emailOnly())

    calls.refusals.withLock {
      $0["send_step_up_email_code"] = AccountStubCalls.refusal(
        "mfa.email_otp_rate_limited", status: 429)
    }
    await model.run(.openChange(.password))
    await model.run(.sendStepUpCode)

    guard case .password(let form)? = model.state?.page else {
      Issue.record("not the password screen")

      return
    }

    #expect(form.codeSent)
    #expect(alert(model)?.tone == .error)
  }

  @Test(
    "change password with second factors: the passkey first, or the factor chosen with its code")
  func changePasswordWithFactors() async throws {
    let (model, calls, _) = try await loaded(Self.held(["webauthn", "totp", "recovery_code"]))

    await model.run(.openChange(.password))
    model.fields.currentPassword = "old"
    model.fields.password = "new secret"
    model.fields.confirmPassword = "new secret"
    await model.run(.savePassword)

    #expect(calls.calls("step_up_passkey").count == 1)
    #expect(calls.calls("change_password").count == 1)

    await model.run(.openChange(.password))
    model.perform(.chooseStepUpProof(.totp))
    model.fields.code = "654321"
    model.perform(.chooseStepUpProof(.recoveryCode))

    #expect(model.fields.code == "654321")

    model.fields.currentPassword = "old"
    model.fields.password = "new secret"
    model.fields.confirmPassword = "new secret"
    await model.run(.savePassword)

    #expect(calls.calls("step_up_recovery_code") == ["step_up_recovery_code 654321"])
  }

  @Test("a passkey that does not prove it: said in the fieldset, nothing changed")
  func passkeyFailed() async throws {
    let (model, calls, _) = try await loaded(Self.held(["webauthn", "totp"]))

    calls.refusals.withLock {
      $0["step_up_passkey"] = CanopyError.clientRefusal("passkey_cancelled", "Dismissed.")
    }
    await model.run(.openChange(.password))
    model.fields.password = "new secret"
    model.fields.confirmPassword = "new secret"
    model.fields.currentPassword = "secret"
    await model.run(.savePassword)

    #expect(calls.calls("change_password").isEmpty)
    #expect(
      model.state
        == AccountState(.password(ChangeForm(codeSent: true, webauthnFailed: true))))
  }

  @Test("a step-up demanded mid-change: the code refused under its field, then given and done")
  func stepUpDemandedThenResumed() async throws {
    let (model, calls, _) = try await loaded(Self.held(["totp"]))

    calls.refusals.withLock {
      $0["change_password"] = AccountStubCalls.refusal("mfa.step_up_required", status: 403)
    }
    await model.run(.openChange(.password))
    model.fields.currentPassword = "old"
    model.fields.password = "new secret"
    model.fields.confirmPassword = "new secret"
    model.fields.code = "111111"
    await model.run(.savePassword)

    #expect(
      model.state
        == AccountState(
          .password(ChangeForm(errorField: .code, codeSent: true)), alert: error(.stepUpInvalid)))
    #expect(model.content?.focus == .field(.code))
    #expect(model.fields.code.isEmpty)

    calls.refusals.withLock { $0 = [:] }
    model.fields.currentPassword = "old"
    model.fields.password = "new secret"
    model.fields.confirmPassword = "new secret"
    model.fields.code = "222222"
    await model.run(.savePassword)

    #expect(calls.calls("step_up_totp") == ["step_up_totp 111111", "step_up_totp 222222"])
    #expect(alert(model) == success(.noticePasswordChanged))
  }

  @Test("the session ending under a change ends the form")
  func sessionEndsUnderChange() async throws {
    let (model, calls, reported) = try await loaded(
      Self.held(["password"]) {
        $0["recovery_codes_remaining"] = 3
      })

    calls.refusals.withLock {
      $0["change_password"] = AccountStubCalls.refusal("auth.invalid_token", status: 401)
    }
    await model.run(.openChange(.password))
    model.fields.password = "new secret"
    model.fields.confirmPassword = "new secret"
    model.fields.currentPassword = "secret"
    await model.run(.savePassword)

    #expect(model.state?.page == .ended)
    #expect(reported.outcomes == [.sessionEnded])
  }

  // MARK: - The address

  @Test("change email: the new address with the password, then its code, then changed")
  func changeEmail() async throws {
    let (model, calls, _) = try await loaded()

    await model.run(.openChange(.changeEmail))
    model.fields.email = "Ada@Analytical.Example "
    model.fields.currentPassword = "secret"
    await model.run(.requestEmailChange)

    #expect(
      calls.calls("request_email_change") == [
        "request_email_change Ada@Analytical.Example  secret en"
      ])
    #expect(model.state == AccountState(.emailCode(email: "ada@analytical.example")))
    #expect(model.content?.focus == .field(.code))

    calls.refusals.withLock {
      $0["confirm_email_change"] = AccountStubCalls.refusal("auth.email_change_code_invalid")
    }
    model.fields.code = "000000"
    await model.run(.confirmEmailChange)

    #expect(
      model.state
        == AccountState(
          .emailCode(email: "ada@analytical.example"), alert: error(.formEmailChangeCodeInvalid)))

    calls.refusals.withLock { $0 = [:] }
    model.fields.code = "123456"
    await model.run(.confirmEmailChange)

    #expect(calls.calls("confirm_email_change").last == "confirm_email_change 123456")
    #expect(alert(model) == success(.noticeEmailChanged))
  }

  @Test("the same address: said under it, the address kept")
  func sameEmail() async throws {
    let (model, calls, _) = try await loaded()

    calls.refusals.withLock {
      $0["request_email_change"] = AccountStubCalls.refusal("auth.email_change_same_email")
    }
    await model.run(.openChange(.changeEmail))
    model.fields.email = AccountSamples.email
    model.fields.currentPassword = "secret"
    await model.run(.requestEmailChange)

    #expect(
      model.state
        == AccountState(
          .email(
            EmailPage(
              form: ChangeForm(errorField: .newEmail, codeSent: true),
              newEmail: AccountSamples.email)),
          alert: error(.accountSameEmail)))
    #expect(model.fields.email == AccountSamples.email)
  }

  @Test("an address the identity provider manages: said, and nothing more offered")
  func emailSsoManaged() async throws {
    let (model, calls, _) = try await loaded()

    calls.refusals.withLock {
      $0["request_email_change"] = AccountStubCalls.refusal("auth.email_change_sso_managed")
    }
    await model.run(.openChange(.changeEmail))
    model.fields.email = "new@example.test"
    model.fields.currentPassword = "secret"
    await model.run(.requestEmailChange)

    #expect(model.state?.alert == nil)
    #expect(model.content?.alert == error(.accountSsoManaged))
    #expect(model.content?.sections.isEmpty == true)
  }

  // MARK: - Linked accounts

  @Test("link: the password, the browser sheet, then the security settings say it is linked")
  func link() async throws {
    let (model, calls, _) = try await loaded()

    let linked = try AccountSamples.link("l2", kind: "github", label: "GitHub")

    calls.linkResult.withLock { $0 = .linked(linked) }
    calls.overview.withLock { $0.links.append(linked) }
    await model.run(.openChange(.link("github")))

    #expect(model.content?.heading == "\(FormFixtures.said(.linkedAccountsLinkTitle)) GitHub")

    model.fields.currentPassword = "secret"
    await model.run(.submitLinked)

    #expect(calls.calls("link_social_account") == ["link_social_account github secret"])
    #expect(alert(model) == success(.noticeAccountLinked, "GitHub"))
  }

  @Test("a link the provider refused on its return: the security settings say why")
  func linkRefusedOnReturn() async throws {
    let (model, calls, _) = try await loaded()

    calls.linkResult.withLock { $0 = .error(AccountStubCalls.refusal("social.link_taken")) }
    await model.run(.openChange(.link("github")))
    model.fields.currentPassword = "secret"
    await model.run(.submitLinked)

    #expect(isSecurity(model))
    #expect(alert(model) == error(.linkedAccountsRefusalsLinkTaken, "GitHub"))
  }

  @Test("a link refused before the sheet: the screen stays with why; one dismissed is drawn again")
  func linkRefusedBefore() async throws {
    let (model, calls, _) = try await loaded()

    calls.refusals.withLock {
      $0["link_social_account"] = AccountStubCalls.refusal(
        "social.provider_already_linked", status: 409)
    }
    await model.run(.openChange(.link("github")))
    model.fields.currentPassword = "secret"
    await model.run(.submitLinked)

    #expect(
      model.state
        == AccountState(
          .linked(
            LinkedPage(
              action: .link, id: "github", name: "GitHub", form: ChangeForm(codeSent: true))),
          alert: error(.linkedAccountsRefusalsAlreadyLinked, "GitHub")))

    // The sheet closed: the screen again with nothing said, the earlier refusal gone, the proof
    // dropped and the password emptied, to prove it's them again.
    calls.refusals.withLock { $0["link_social_account"] = CancellationError() }
    model.fields.currentPassword = "secret"
    await model.run(.submitLinked)

    #expect(
      model.state
        == AccountState(
          .linked(
            LinkedPage(
              action: .link, id: "github", name: "GitHub", form: ChangeForm(codeSent: true)))))
    #expect(model.fields.currentPassword.isEmpty)
    #expect(calls.calls("clear_step_up").count >= 2)
    #expect(!model.busy)
  }

  @Test("options and an outcome callback passed as the form is drawn again are used from then on")
  func followsNewOptions() async throws {
    let calls = try AccountStubCalls(overview: Self.held(["password"]))
    let first = Reported()
    let latest = Reported()
    let model = AccountModel(
      calls: calls, options: CanopyAccountOptions(), platform: FormPlatform.current,
      deviceLanguages: ["en"], timeZone: TimeZone(identifier: "UTC") ?? .current,
      onOutcome: { first.outcomes.append($0) })

    await model.load()

    // Without a return address no provider is offered to link.
    #expect(!String(describing: model.content).contains("link(\"github\")"))

    model.follow(
      options: CanopyAccountOptions(returnURL: Self.returnURL),
      onOutcome: { latest.outcomes.append($0) })
    model.end(.sessionEnded)

    #expect(model.options.returnURL == Self.returnURL)
    #expect(first.outcomes.isEmpty)
    #expect(latest.outcomes == [.sessionEnded])
  }

  @Test("with the return address passed later, a provider is offered to link")
  func followsNewReturnURL() async throws {
    let calls = try AccountStubCalls(overview: Self.held(["password"]))
    let model = AccountModel(
      calls: calls, options: CanopyAccountOptions(), platform: FormPlatform.current,
      deviceLanguages: ["en"], timeZone: TimeZone(identifier: "UTC") ?? .current)

    await model.load()
    model.follow(options: CanopyAccountOptions(returnURL: Self.returnURL), onOutcome: { _ in })

    #expect(String(describing: model.content).contains("link(\"github\")"))
  }

  @Test("unlink: unlinked and said; the last way to sign in cannot be unlinked")
  func unlink() async throws {
    let (model, calls, _) = try await loaded()

    await model.run(.openChange(.unlink("l1")))
    model.fields.currentPassword = "secret"
    await model.run(.submitLinked)

    #expect(calls.calls("unlink_social_account") == ["unlink_social_account l1 secret"])
    #expect(alert(model) == success(.noticeAccountUnlinked, "Google"))

    calls.refusals.withLock {
      $0["unlink_social_account"] = AccountStubCalls.refusal(
        "social.last_sign_in_method", status: 409)
    }
    await model.run(.openChange(.unlink("l1")))
    model.fields.currentPassword = "secret"
    await model.run(.submitLinked)

    #expect(alert(model) == error(.linkedAccountsRefusalsLastSignInMethod))
    #expect(model.screen(try #require(model.state)) == .unlinkAccount)
  }

  // MARK: - Verify it's you

  @Test("adding a method: the code of the factor shown, then the methods to add")
  func stepUpThenAddMethod() async throws {
    let (model, calls, _) = try await loaded(Self.held(["webauthn", "totp", "recovery_code"]))

    await model.run(.openChange(.addSecondFactor))

    #expect(model.content?.focus == .field(.code))

    model.fields.code = "999999"
    calls.refusals.withLock {
      $0["step_up_totp"] = AccountStubCalls.refusal("mfa.step_up_invalid", status: 403)
    }
    await model.run(.proveStepUp)

    #expect(
      model.state
        == AccountState(
          .stepUp(StepUpPage(purpose: .add, active: .totp, fieldError: true)),
          alert: error(.stepUpInvalid)))

    calls.refusals.withLock { $0 = [:] }
    model.fields.code = "123456"
    await model.run(.proveStepUp)

    #expect(calls.calls("step_up_totp").last == "step_up_totp 123456")
    #expect(model.state == AccountState(.addMethod))
  }

  @Test("a passkey on Verify it's you: chosen, proven, and on to adding a passkey")
  func stepUpWithPasskey() async throws {
    let (model, calls, _) = try await loaded(Self.held(["webauthn", "totp"]))

    await model.run(.openChange(.addSignInPasskey))
    model.fields.code = "12"
    model.perform(.chooseStepUpProof(.webauthn))

    #expect(model.fields.code.isEmpty)
    #expect(model.content?.focus == .button(.proveWithPasskey))

    calls.refusals.withLock {
      $0["step_up_passkey"] = CanopyError.clientRefusal("passkey_failed", "No.")
    }
    await model.run(.proveWithPasskey)

    #expect(
      model.state
        == AccountState(
          .stepUp(StepUpPage(purpose: .addPasskey, active: .webauthn, webauthnFailed: true))))

    calls.refusals.withLock { $0 = [:] }
    await model.run(.proveWithPasskey)

    #expect(model.state == AccountState(.addWebAuthn(passkey: true, failed: false)))
  }

  @Test("an Environment with no passkeys for this app withdraws every passkey control")
  func passkeysUnavailable() async throws {
    let (model, calls, _) = try await loaded(Self.held(["webauthn", "totp"]))

    calls.refusals.withLock {
      $0["step_up_passkey"] = AccountStubCalls.refusal(SignInModel.passkeysUnavailable, status: 403)
    }
    await model.run(.openChange(.addSecondFactor))
    model.perform(.chooseStepUpProof(.webauthn))
    await model.run(.proveWithPasskey)

    #expect(model.platform == FormPlatform(passkeys: false, webAuthn: false))
    #expect(!String(describing: model.content).contains("proveWithPasskey"))
    #expect(
      !String(describing: model.content).contains("chooseStepUpProof(Canopy.SecondProof.webauthn)"))
  }

  @Test("adding a key refused as passkeys unavailable withdraws every passkey control")
  func addKeyPasskeysUnavailable() async throws {
    let (model, calls, _) = try await loaded(Self.held(["totp"]))

    calls.refusals.withLock {
      $0["add_security_key"] = AccountStubCalls.refusal(
        SignInModel.passkeysUnavailable, status: 403)
    }
    await model.run(.openChange(.addSecondFactor))
    model.fields.code = "123456"
    await model.run(.proveStepUp)
    model.perform(.openSecurityKeySetup)

    #expect(model.state?.page == .addWebAuthn(passkey: false, failed: false))

    model.fields.factorLabel = "Key"
    await model.run(.addKey(passkey: false))

    #expect(model.platform == FormPlatform(passkeys: false, webAuthn: false))
    #expect(model.state?.page == .addWebAuthn(passkey: false, failed: true))
  }

  @Test("removing a method: proven, removed and said, the proof dropped")
  func remove() async throws {
    let (model, calls, _) = try await loaded(Self.held(["totp"]))

    await model.run(.openChange(.removeFactor("f2")))
    model.fields.code = "123456"
    await model.run(.proveStepUp)

    #expect(calls.calls("remove_mfa_factor") == ["remove_mfa_factor f2"])
    #expect(alert(model) == success(.noticeMethodRemoved, "Authenticator"))
    let made = calls.made.current
    let removed = try #require(made.firstIndex(of: "remove_mfa_factor f2"))

    #expect(made[removed...].contains("clear_step_up"))
  }

  @Test("new recovery codes: shown once, the box asked for, then the settings say so")
  func regenerate() async throws {
    let (model, calls, _) = try await loaded(
      Self.held(["password"]) {
        $0["recovery_codes_remaining"] = 3
      })

    calls.enrolledCodes.withLock { $0 = ["aaaa-bbbb", "cccc-dddd"] }
    await model.run(.openChange(.regenerateCodes))

    #expect(model.content?.focus == .field(.code))

    model.fields.code = "abcd-efgh"
    await model.run(.proveStepUp)

    #expect(calls.calls("step_up_recovery_code") == ["step_up_recovery_code abcd-efgh"])
    #expect(
      model.state
        == AccountState(
          .codes(
            CodesPage(codes: ["aaaa-bbbb", "cccc-dddd"], done: success(.noticeCodesRegenerated)))))

    let reads = calls.calls("get_security").count

    await model.run(.continueFromCodes)

    #expect(calls.calls("get_security").count == reads)
    #expect(model.content?.focus == .field(.acknowledgement))

    model.fields.acknowledged = true
    await model.run(.continueFromCodes)

    #expect(alert(model) == success(.noticeCodesRegenerated))
  }

  @Test("new recovery codes answered after the session ended: the ended page stays, no code shown")
  func regenerateAnsweredAfterEnd() async throws {
    let (model, calls, reported) = try await loaded(
      Self.held(["password"]) {
        $0["recovery_codes_remaining"] = 3
      })

    calls.enrolledCodes.withLock { $0 = ["aaaa-bbbb", "cccc-dddd"] }
    calls.holdChange.withLock { $0 = "regenerate_recovery_codes" }
    await model.run(.openChange(.regenerateCodes))
    model.fields.code = "abcd-efgh"

    let proving = Task { await model.run(.proveStepUp) }

    while calls.calls("regenerate_recovery_codes").isEmpty {
      await Task.yield()
    }

    model.end(.sessionEnded)
    await calls.releaseChange()
    await proving.value

    #expect(model.state == AccountState(.ended))
    #expect(model.data == nil)
    #expect(reported.outcomes == [.sessionEnded])
  }

  @Test("a refusal answered after the session ended: the ended page stays, with no alert")
  func refusalAnsweredAfterEnd() async throws {
    let (model, calls, reported) = try await loaded(
      Self.held(["password"]) {
        $0["recovery_codes_remaining"] = 3
      })

    calls.holdChange.withLock { $0 = "regenerate_recovery_codes" }
    calls.refusals.withLock {
      $0["regenerate_recovery_codes"] = AccountStubCalls.refusal("invalid_request")
    }
    await model.run(.openChange(.regenerateCodes))
    model.fields.code = "abcd-efgh"

    let proving = Task { await model.run(.proveStepUp) }

    while calls.calls("regenerate_recovery_codes").isEmpty {
      await Task.yield()
    }

    model.end(.sessionEnded)
    await calls.releaseChange()
    await proving.value

    #expect(model.state == AccountState(.ended))
    #expect(model.data == nil)
    #expect(reported.outcomes == [.sessionEnded])
  }

  @Test("settings read after the session ended are not kept or shown")
  func settingsReadAfterEnd() async throws {
    let (model, calls, _) = try await loaded()

    calls.holdRevoke.withLock { $0 = true }

    let signingOut = Task { await model.run(.signOutSession("s2")) }

    while calls.calls("revoke_session").isEmpty {
      await Task.yield()
    }

    model.end(.sessionEnded)
    await calls.releaseRevoke()
    await signingOut.value

    #expect(model.state == AccountState(.ended))
    #expect(model.data == nil)
  }

  @Test("the first proof by password: refused under the field, then on to adding")
  func firstProofByPassword() async throws {
    let (model, calls, _) = try await loaded(Self.held(["password"]))

    await model.run(.openChange(.addSecondFactor))

    #expect(model.state == AccountState(.firstProof(FirstProofPage(purpose: .add))))

    calls.refusals.withLock {
      $0["step_up_password"] = AccountStubCalls.refusal("auth.current_password_incorrect")
    }
    model.fields.currentPassword = "wrong"
    await model.run(.submitFirstProof)

    #expect(
      model.state
        == AccountState(
          .firstProof(
            FirstProofPage(purpose: .add, codeSent: true, errorField: .currentPassword)),
          alert: error(.accountCurrentIncorrect)))

    calls.refusals.withLock { $0 = [:] }
    model.fields.currentPassword = "right"
    await model.run(.submitFirstProof)

    #expect(calls.calls("step_up_password").last == "step_up_password right")
    #expect(model.state == AccountState(.addMethod))
  }

  @Test("the first proof by emailed code, in front of a passkey")
  func firstProofByCode() async throws {
    let (model, calls, _) = try await loaded(Self.emailOnly())

    await model.run(.openChange(.addSignInPasskey))
    await model.run(.sendStepUpCode)

    #expect(
      model.state == AccountState(.firstProof(FirstProofPage(purpose: .addPasskey, codeSent: true)))
    )

    model.fields.code = "123456"
    await model.run(.submitFirstProof)

    #expect(calls.calls("step_up_email_code") == ["step_up_email_code 123456"])
    #expect(model.state == AccountState(.addWebAuthn(passkey: true, failed: false)))
  }

  // MARK: - Required inputs

  /// `action` sent nothing: each input in `keys` is marked as the browser marks it, in the
  /// form's order, and the first takes focus.
  private func stopped(
    _ model: AccountModel, _ action: FormAction, _ keys: [FieldKey],
    problem: InputProblem = .required
  ) {
    #expect(
      model.state?.invalid
        == keys.map { InvalidInput(key: $0, problem: problem, action: action) }, "\(action)")
    #expect(model.content?.focus == keys.first.map { .field($0) }, "\(action)")
    #expect(model.state?.alert == nil, "\(action)")
  }

  @Test("a change of password left empty is stopped before the passwords are compared")
  func passwordRequired() async throws {
    let (model, calls, _) = try await loaded()

    await model.run(.openChange(.password))
    await model.run(.savePassword)

    stopped(model, .savePassword, [.currentPassword, .password, .confirmPassword])
    #expect(calls.calls("change_password").isEmpty)

    model.fields.currentPassword = "old"
    model.fields.password = "new secret"
    await model.run(.savePassword)

    stopped(model, .savePassword, [.confirmPassword])
  }

  @Test("a first password asks for the new two and the code drawn, never a current one")
  func setPasswordRequired() async throws {
    let (model, calls, _) = try await loaded(Self.emailOnly())

    await model.run(.openChange(.password))
    await model.run(.sendStepUpCode)
    await model.run(.savePassword)

    stopped(model, .savePassword, [.password, .confirmPassword, .code])
    #expect(calls.calls("step_up_email_code").isEmpty)
    #expect(calls.calls("set_password").isEmpty)
  }

  @Test("a factor's code is required only while it is drawn: a passkey chosen asks for none")
  func stepUpCodeRequiredWhenDrawn() async throws {
    let (model, calls, _) = try await loaded(Self.held(["webauthn", "totp"]))

    await model.run(.openChange(.password))
    model.perform(.chooseStepUpProof(.totp))
    model.fields.currentPassword = "old"
    model.fields.password = "new secret"
    model.fields.confirmPassword = "new secret"
    await model.run(.savePassword)

    stopped(model, .savePassword, [.code])
    #expect(calls.calls("step_up_totp").isEmpty)
    // The code sits in the fieldset, and is marked there.
    #expect(String(describing: model.content).contains("T(authHosted.fields.required)"))

    model.perform(.chooseStepUpProof(.webauthn))
    await model.run(.savePassword)

    #expect(calls.calls("step_up_passkey").count == 1)
    #expect(calls.calls("change_password").count == 1)
  }

  @Test("a new address is required and must be an address; the password with it is required")
  func emailRequired() async throws {
    let (model, calls, _) = try await loaded()

    await model.run(.openChange(.changeEmail))
    await model.run(.requestEmailChange)

    stopped(model, .requestEmailChange, [.email, .currentPassword])

    model.fields.email = "not an address"
    model.fields.currentPassword = "secret"
    await model.run(.requestEmailChange)

    stopped(model, .requestEmailChange, [.email], problem: .format)
    #expect(calls.calls("request_email_change").isEmpty)
  }

  @Test("the code sent to a new address is required")
  func emailCodeRequired() async throws {
    let (model, calls, _) = try await loaded()

    await model.run(.openChange(.changeEmail))
    model.fields.email = "new@example.test"
    model.fields.currentPassword = "secret"
    await model.run(.requestEmailChange)
    await model.run(.confirmEmailChange)

    stopped(model, .confirmEmailChange, [.code])
    #expect(calls.calls("confirm_email_change").isEmpty)
  }

  @Test("linking asks for the password it draws")
  func linkRequired() async throws {
    let (model, calls, _) = try await loaded()

    await model.run(.openChange(.link("github")))
    await model.run(.submitLinked)

    stopped(model, .submitLinked, [.currentPassword])
    #expect(calls.calls("link_social_account").isEmpty)
  }

  @Test("Verify it's you asks for the code; the first proof for the password or the code")
  func proofRequired() async throws {
    let (held, heldCalls, _) = try await loaded(Self.held(["totp"]))

    await held.run(.openChange(.removeFactor("f2")))
    await held.run(.proveStepUp)

    stopped(held, .proveStepUp, [.code])
    #expect(heldCalls.calls("remove_mfa_factor").isEmpty)

    let (byPassword, passwordCalls, _) = try await loaded()

    await byPassword.run(.openChange(.addSecondFactor))
    await byPassword.run(.submitFirstProof)

    stopped(byPassword, .submitFirstProof, [.currentPassword])
    #expect(passwordCalls.calls("step_up_password").isEmpty)

    let (byCode, codeCalls, _) = try await loaded(Self.emailOnly())

    await byCode.run(.openChange(.addSignInPasskey))
    await byCode.run(.sendStepUpCode)
    await byCode.run(.submitFirstProof)

    stopped(byCode, .submitFirstProof, [.code])
    #expect(codeCalls.calls("step_up_email_code").isEmpty)
  }

  // MARK: - Adding a method

  @Test("an authenticator app: opened, or said not to open; saved with its first codes")
  func authenticator() async throws {
    let calls = try AccountStubCalls(overview: Self.held(["password"]))
    let reported = Reported()
    let model = model(calls, reported, opens: false)

    await model.load()
    await model.run(.openChange(.addSecondFactor))
    model.fields.currentPassword = "secret"
    await model.run(.submitFirstProof)
    await model.run(.startAuthenticatorSetup)

    guard case .addTotp(let setup)? = model.state?.page else {
      Issue.record("not the authenticator setup")

      return
    }

    await model.run(.openAuthenticator(try #require(URL(string: setup.enrollment.otpauthURI))))

    #expect(reported.opened.map(\.absoluteString) == ["otpauth://totp/Example:ada"])
    #expect(model.content?.alert == nil)

    if case .addTotp(let shown)? = model.state?.page {
      #expect(shown.appNotOpened)
    }

    calls.enrolledCodes.withLock { $0 = ["aaaa-bbbb"] }
    model.fields.factorLabel = "iPhone"
    model.fields.code = "123456"
    await model.run(.verifyAuthenticator)

    #expect(calls.calls("verify_totp_enrollment") == ["verify_totp_enrollment e 123456 iPhone"])
    #expect(
      model.state
        == AccountState(
          .codes(CodesPage(codes: ["aaaa-bbbb"], done: success(.noticeMethodAdded, "iPhone")))))
  }

  @Test(
    "an authenticator app refused: a wrong code under its field, an expired setup said",
    arguments: [("mfa.totp_code_invalid", false), ("mfa.enrollment_token_invalid", true)])
  func authenticatorRefused(code: String, expired: Bool) async throws {
    let (model, calls, _) = try await loaded()

    await model.run(.openChange(.addSecondFactor))
    model.fields.currentPassword = "secret"
    await model.run(.submitFirstProof)
    await model.run(.startAuthenticatorSetup)
    calls.refusals.withLock { $0["verify_totp_enrollment"] = AccountStubCalls.refusal(code) }
    model.fields.factorLabel = "iPhone"
    model.fields.code = "000000"
    await model.run(.verifyAuthenticator)

    guard case .addTotp(let setup)? = model.state?.page else {
      Issue.record("not the authenticator setup")

      return
    }

    #expect(setup.expired == expired)
    #expect(setup.codeRejected == !expired)
    #expect(model.fields.factorLabel == "iPhone")
    #expect(model.fields.code.isEmpty)
  }

  @Test("a new method is named as sign-in's setup names it; a passkey's name starts empty")
  func defaultNames() async throws {
    let (model, _, _) = try await loaded()

    await model.run(.openChange(.addSecondFactor))
    model.fields.currentPassword = "secret"
    await model.run(.submitFirstProof)
    await model.run(.startAuthenticatorSetup)

    #expect(model.fields.factorLabel == FormFixtures.said(.mfaEnrollTotpDefaultName))

    model.show(AccountState(.addMethod))
    model.perform(.openSecurityKeySetup)

    #expect(model.fields.factorLabel == FormFixtures.said(.mfaEnrollWebauthnDefaultName))

    model.show(AccountState(.addMethod))
    model.go(AccountState(.addWebAuthn(passkey: true, failed: false)))

    #expect(model.fields.factorLabel.isEmpty)
  }

  @Test("an app with no name, or no code, is stopped before it is sent, marked as required")
  func authenticatorUnnamed() async throws {
    let (model, calls, _) = try await loaded()

    await model.run(.openChange(.addSecondFactor))
    model.fields.currentPassword = "secret"
    await model.run(.submitFirstProof)
    await model.run(.startAuthenticatorSetup)
    model.fields.factorLabel = ""
    model.fields.code = "123456"
    await model.run(.verifyAuthenticator)

    #expect(calls.calls("verify_totp_enrollment").isEmpty)
    #expect(
      model.state?.invalid
        == [InvalidInput(key: .factorLabel, problem: .required, action: .verifyAuthenticator)])
    #expect(model.content?.focus == .field(.factorLabel))

    model.fields.factorLabel = "Phone"
    model.fields.code = ""
    await model.run(.verifyAuthenticator)

    #expect(calls.calls("verify_totp_enrollment").isEmpty)
    #expect(
      model.state?.invalid
        == [InvalidInput(key: .code, problem: .required, action: .verifyAuthenticator)])

    model.fields.code = "123456"
    await model.run(.verifyAuthenticator)

    #expect(calls.calls("verify_totp_enrollment") == ["verify_totp_enrollment e 123456 Phone"])
    #expect(alert(model) == success(.noticeMethodAdded, "Phone"))
  }

  @Test("a security key: a name first, then added and said; a prompt that failed says so")
  func securityKey() async throws {
    let (model, calls, _) = try await loaded()

    model.show(AccountState(.addMethod))
    model.perform(.openSecurityKeySetup)
    model.fields.factorLabel = ""
    await model.run(.addKey(passkey: false))

    #expect(calls.calls("add_security_key").isEmpty)

    calls.refusals.withLock {
      $0["add_security_key"] = CanopyError.clientRefusal("passkey_cancelled", "Dismissed.")
    }
    model.fields.factorLabel = "YubiKey 5C"
    await model.run(.addKey(passkey: false))

    #expect(model.state == AccountState(.addWebAuthn(passkey: false, failed: true)))

    calls.refusals.withLock { $0 = [:] }
    model.fields.factorLabel = "YubiKey 5C"
    await model.run(.addKey(passkey: false))

    #expect(calls.calls("add_security_key").last == "add_security_key YubiKey 5C")
    #expect(alert(model) == success(.noticeMethodAdded, "YubiKey 5C"))
  }

  @Test("a passkey to sign in with: added and said as a passkey")
  func signInPasskey() async throws {
    let (model, calls, _) = try await loaded()

    calls.keyIsSecondFactor.withLock { $0 = false }
    model.show(AccountState(.addWebAuthn(passkey: true, failed: false)))
    model.fields.factorLabel = "iPhone"
    await model.run(.addKey(passkey: true))

    #expect(calls.calls("add_sign_in_passkey") == ["add_sign_in_passkey iPhone"])
    #expect(alert(model) == success(.noticePasskeyAdded, "iPhone"))
  }

  // MARK: - Confirming

  @Test("stop trusting all devices, and sign out everywhere else")
  func confirmations() async throws {
    let (model, calls, reported) = try await loaded()

    await model.run(.openChange(.stopTrustingDevices))
    await model.run(.confirmChange)

    #expect(calls.calls("revoke_all_trusted_devices").count == 1)
    #expect(alert(model) == success(.noticeDevicesRevoked))

    await model.run(.openChange(.signOutEverywhere))
    await model.run(.confirmChange)

    #expect(calls.calls("revoke_other_sessions").count == 1)
    #expect(alert(model) == success(.noticeOtherSessionsSignedOut))
    #expect(reported.outcomes.isEmpty)
  }

  @Test("sign out everywhere with this device: every session ended, the form says so once")
  func signOutEverywhere() async throws {
    let (model, calls, reported) = try await loaded()

    model.startFollowingSession()
    await model.run(.openChange(.signOutEverywhere))
    model.fields.includeThisDevice = true
    await model.run(.confirmChange)
    calls.sessionChanged(to: .signedOut)
    await Task.yield()

    #expect(calls.calls("revoke_all_sessions").count == 1)
    #expect(model.state?.page == .signedOut)
    #expect(reported.outcomes == [.signedOutEverywhere])
  }

  @Test("the form taken off the screen drops the proof the client holds")
  func disappearingClearsStepUp() async throws {
    let (model, calls, _) = try await loaded()
    let before = calls.calls("clear_step_up").count

    model.stopFollowingSession()

    for _ in 0..<20 where calls.calls("clear_step_up").count == before {
      await Task.yield()
    }

    #expect(calls.calls("clear_step_up").count == before + 1)
  }
}
