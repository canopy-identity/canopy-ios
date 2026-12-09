import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

private func said(_ key: AccountWordingKey, _ values: String...) -> String {
  ([FormFixtures.said(key)] + values).joined(separator: " ")
}

private func error(_ key: AccountWordingKey, _ values: String...) -> FormMessage {
  FormMessage(tone: .error, text: said(key, values.joined(separator: " ")).trimmed)
}

extension String {
  fileprivate var trimmed: String {
    trimmingCharacters(in: .whitespaces)
  }
}

/// What each change screen of the account form draws, state by state: the password, the
/// address, linked accounts, "Verify it's you", adding a method, the recovery codes and the
/// confirmations, each read from the `ScreenContent` its describer makes.
@Suite("Account change screens")
struct AccountChangeScreensTests {
  private static func held(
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

  private static func emailOnly() throws -> AccountOverview {
    try held(["email_code"]) {
      $0["can_change_password"] = false
      $0["can_set_password"] = true
    }
  }

  private static func draw(
    _ state: AccountState, data: AccountOverview, fields: FormFields = FormFields(),
    activity: FormAction? = nil, passkeys: Bool = true, webAuthn: Bool = true
  ) throws -> ScreenContent {
    try AccountScreens(
      config: FormFixtures.config { $0["native_passkeys_available"] = true },
      words: Words(FormFixtures.accountStandInText()),
      fields: fields, activity: activity.map { Activity(action: $0) },
      platform: FormPlatform(passkeys: passkeys, webAuthn: webAuthn), hasReturnURL: true,
      timeZone: TimeZone(identifier: "UTC") ?? .current, data: data
    ).describe(state.inCatalog())
  }

  private static func fields(_ content: ScreenContent) -> [FieldBlock] {
    content.blocks.compactMap {
      switch $0 {
      case .field(let field), .codeField(let field):
        return field
      default:
        return nil
      }
    }
  }

  private static func field(_ content: ScreenContent, _ key: FieldKey) -> FieldBlock? {
    fields(content).first { $0.key == key }
  }

  private static func buttons(_ content: ScreenContent) -> [ButtonBlock] {
    content.blocks.flatMap { block -> [ButtonBlock] in
      switch block {
      case .button(let button):
        return [button]
      case .actions(let buttons):
        return buttons
      default:
        return []
      }
    }
  }

  private static func notices(_ content: ScreenContent) -> [FormMessage] {
    content.blocks.compactMap {
      if case .notice(let notice) = $0 {
        return notice
      }

      return nil
    }
  }

  private static func links(_ content: ScreenContent) -> [FormAction] {
    content.blocks.flatMap { block -> [FormAction] in
      if case .links(let links) = block {
        return links.map(\.action)
      }

      return []
    }
  }

  private static func fieldset(_ content: ScreenContent) -> FieldsetBlock? {
    content.sections.flatMap { $0 }.lazy.compactMap {
      if case .fieldset(let fieldset) = $0 {
        return fieldset
      }

      return nil
    }.first
  }

  private static func radios(_ content: ScreenContent) -> RadioChoicesBlock? {
    content.blocks.lazy.compactMap {
      if case .radios(let radios) = $0 {
        return radios
      }

      return nil
    }.first
  }

  // MARK: - The password

  @Test("change password: current, new and confirm, the policy, Cancel beside Change password")
  func passwordForm() throws {
    let content = try Self.draw(
      AccountState(.password(ChangeForm())), data: try Self.held(["password"]))

    #expect(content.heading == said(.passwordPageTitle))
    #expect(content.subtitle == said(.passwordSubtitle))
    #expect(content.back?.action == .backToSecurity)
    #expect(content.wide)
    #expect(Self.fields(content).map(\.key) == [.currentPassword, .password, .confirmPassword])
    #expect(Self.field(content, .confirmPassword)?.note?.isEmpty == false)
    #expect(
      Self.buttons(content).map(\.action) == [.backToSecurity, .savePassword])
    #expect(Self.buttons(content).first?.label == said(.cancel))
    #expect(content.focus == .field(.currentPassword))
    #expect(content.alert == nil)
  }

  @Test(
    "a refused password: the line under its field, focus on it",
    arguments: [
      (
        AccountField.currentPassword, FieldKey.currentPassword,
        AccountWordingKey.accountCheckCurrent
      ),
      (.newPassword, .password, .accountChooseDifferent),
      (.confirmPassword, .confirmPassword, .accountEnterSameTwice),
    ])
  func passwordRefused(field: AccountField, key: FieldKey, hint: AccountWordingKey) throws {
    let content = try Self.draw(
      AccountState(
        .password(ChangeForm(errorField: field, codeSent: true)),
        alert: error(.accountCurrentIncorrect)), data: try Self.held(["password"]))

    #expect(Self.field(content, key)?.error == said(hint))
    #expect(Self.fields(content).filter { $0.error != nil }.count == 1)
    #expect(content.focus == .field(key))
    #expect(content.alert == error(.accountCurrentIncorrect))
  }

  @Test("found in a breach: said in the alert, the line under the new password")
  func passwordBreached() throws {
    let content = try Self.draw(
      AccountState(
        .password(ChangeForm(errorField: .newPassword, codeSent: true)),
        alert: error(.accountBreached)), data: try Self.held(["password"]))

    #expect(content.alert == error(.accountBreached))
    #expect(Self.field(content, .password)?.error == said(.accountChooseDifferent))
  }

  @Test("saved: the security settings say the password changed")
  func passwordSaved() throws {
    let data = try Self.held(["password"])
    let notice = FormMessage(tone: .success, text: said(.noticePasswordChanged))
    let content = try Self.draw(AccountState(.security(data), alert: notice), data: data)

    #expect(content.alert == notice)
  }

  @Test("set a password by emailed code: first Email me a code, then the code under the passwords")
  func setPassword() throws {
    let data = try Self.emailOnly()
    let intro = try Self.draw(AccountState(.password(ChangeForm())), data: data)

    #expect(intro.heading == said(.passwordSetPageTitle))
    #expect(intro.focus == .button(.sendStepUpCode))
    #expect(Self.buttons(intro).map(\.action) == [.sendStepUpCode])
    #expect(Self.fields(intro).isEmpty)

    let sent = try Self.draw(AccountState(.password(ChangeForm(codeSent: true))), data: data)

    #expect(Self.fields(sent).map(\.key) == [.password, .confirmPassword, .code])
    #expect(Self.field(sent, .code)?.label == said(.emailCodeLabel))
    #expect(sent.alert?.tone == .success)
    #expect(sent.focus == .field(.password))
    #expect(sent.sections.last == [.button(Self.buttons(sent).last!)])
    #expect(Self.buttons(sent).last?.action == .resendStepUpCode)
    #expect(Self.buttons(sent).map(\.label).contains(said(.passwordSetSubmit)))
  }

  @Test("with second factors: Verify it's you as a fieldset, a passkey chosen first")
  func passwordWithFactors() throws {
    let data = try Self.held(["webauthn", "totp", "recovery_code"])
    let content = try Self.draw(AccountState(.password(ChangeForm())), data: data)
    let fieldset = try #require(Self.fieldset(content))
    let radios = try #require(Self.radios(content))

    #expect(fieldset.legend == said(.stepUpHeading))
    #expect(
      radios.items.map(\.action) == [
        .chooseStepUpProof(.webauthn), .chooseStepUpProof(.totp),
        .chooseStepUpProof(.recoveryCode),
      ])
    #expect(radios.items.map(\.selected) == [true, false, false])
    #expect(Self.field(content, .code) == nil)
    #expect(content.blocks.contains(.hint(said(.stepUpWebauthnHint))))

    let typed = try Self.draw(AccountState(.password(ChangeForm(selected: .totp))), data: data)

    #expect(Self.radios(typed)?.items.map(\.selected) == [false, true, false])
    #expect(Self.field(typed, .code)?.label == said(.stepUpCodeLabel))
    #expect(Self.field(typed, .code)?.maxLength == 19)

    let failed = try Self.draw(
      AccountState(
        .password(ChangeForm(selected: .webauthn, codeSent: true, webauthnFailed: true))),
      data: data)

    #expect(Self.notices(failed) == [FormMessage(tone: .error, text: said(.stepUpWebauthnError))])
  }

  @Test("one factor: no choice, its hint after the intro; a passkey this device cannot use says so")
  func passwordOneFactor() throws {
    let one = try Self.draw(
      AccountState(.password(ChangeForm())), data: try Self.held(["totp"]))

    #expect(Self.radios(one) == nil)
    #expect(one.blocks.contains(.hint("\(said(.stepUpIntro)) \(said(.stepUpTotpHint))")))

    let unusable = try Self.draw(
      AccountState(.password(ChangeForm())), data: try Self.held(["webauthn"]), passkeys: false,
      webAuthn: false)

    #expect(Self.notices(unusable) == [FormMessage(tone: .error, text: said(.stepUpWebauthnError))])
    #expect(Self.field(unusable, .code) == nil)
  }

  // MARK: - The address

  @Test("email form: the new address and the password, Cancel beside Send code")
  func emailForm() throws {
    let content = try Self.draw(
      AccountState(.email(EmailPage())), data: try Self.held(["password"]))

    #expect(content.heading == said(.emailPageTitle))
    #expect(content.subtitle == said(.formEmailChangeSubtitle))
    #expect(Self.fields(content).map(\.key) == [.email, .currentPassword])
    #expect(Self.buttons(content).map(\.action) == [.backToSecurity, .requestEmailChange])
    #expect(Self.buttons(content).last?.label == said(.formEmailChangeSend))
    #expect(content.focus == .field(.email))
  }

  @Test("code sent: the code for the new address, and Confirm")
  func emailCodeSent() throws {
    let content = try Self.draw(
      AccountState(.emailCode(email: "new@example.test")), data: try Self.held(["password"]))

    #expect(content.heading == said(.formEmailChangeHeading))
    #expect(content.subtitle == said(.formEmailChangeCodeBody, "new@example.test"))
    #expect(Self.fields(content).map(\.key) == [.code])
    #expect(Self.field(content, .code)?.maxLength == 6)
    #expect(Self.buttons(content).map(\.action) == [.confirmEmailChange])
    #expect(content.focus == .field(.code))
  }

  @Test("wrong code: said in the alert, the code asked again")
  func emailWrongCode() throws {
    let content = try Self.draw(
      AccountState(
        .emailCode(email: "new@example.test"), alert: error(.formEmailChangeCodeInvalid)),
      data: try Self.held(["password"]))

    #expect(content.alert == error(.formEmailChangeCodeInvalid))
    #expect(content.focus == .field(.code))
  }

  @Test("changed: the security settings say so; managed elsewhere: why, and nothing to fill")
  func emailChangedAndManaged() throws {
    let data = try Self.held(["password"])
    let notice = FormMessage(tone: .success, text: said(.noticeEmailChanged))

    #expect(try Self.draw(AccountState(.security(data), alert: notice), data: data).alert == notice)

    let managed = try Self.draw(
      AccountState(.email(EmailPage(form: ChangeForm(codeSent: true), ssoManaged: true))),
      data: data)

    #expect(managed.alert == error(.accountSsoManaged))
    #expect(managed.sections.isEmpty)
  }

  // MARK: - Linked accounts

  @Test("linking: the password, then Link with the provider named; busy while the sheet is open")
  func linking() throws {
    let link = LinkedPage(action: .link, id: "github", name: "GitHub")
    let data = try Self.held(["password"])
    let content = try Self.draw(AccountState(.linked(link)), data: data)

    #expect(content.heading == said(.linkedAccountsLinkTitle, "GitHub"))
    #expect(Self.fields(content).map(\.key) == [.currentPassword])
    #expect(Self.buttons(content).last?.label == said(.linkedAccountsLinkSubmit, "GitHub"))

    let busy = try Self.draw(AccountState(.linked(link)), data: data, activity: .submitLinked)

    #expect(Self.buttons(busy).last?.busy == true)
  }

  @Test("unlinking: Unlink with the account named; the last way to sign in said in the alert")
  func unlinking() throws {
    let unlink = LinkedPage(action: .unlink, id: "l1", name: "Google")
    let data = try Self.emailOnly()
    var sent = unlink

    sent.form = ChangeForm(codeSent: true)

    let content = try Self.draw(
      AccountState(.linked(sent), alert: error(.linkedAccountsRefusalsLastSignInMethod)),
      data: data)

    #expect(content.heading == said(.linkedAccountsUnlinkTitle, "Google"))
    #expect(
      Self.buttons(content).map(\.label).contains(said(.linkedAccountsUnlinkSubmit, "Google")))
    #expect(Self.fields(content).map(\.key) == [.code])
    #expect(content.alert == error(.linkedAccountsRefusalsLastSignInMethod))
  }

  // MARK: - Verify it's you

  @Test("Verify it's you: the callout, the fieldset, the code panel and a row per factor")
  func stepUp() throws {
    let data = try Self.held(["webauthn", "totp", "recovery_code"])
    let content = try Self.draw(AccountState(.stepUp(StepUpPage(purpose: .add))), data: data)
    let fieldset = try #require(Self.fieldset(content))

    #expect(content.heading == said(.addFactorStepUpTitle))
    #expect(
      Self.notices(content).first
        == FormMessage(tone: .warning, text: said(.addFactorStepUpCallout)))
    #expect(fieldset.legend == said(.stepUpHeading))
    #expect(Self.field(content, .code)?.label == said(.stepUpTotpLabel))
    #expect(content.focus == .field(.code))

    let rows = content.blocks.compactMap {
      if case .methodRows(let rows) = $0 {
        return rows
      }

      return nil
    }.first

    #expect(rows?.rows.map(\.selected) == [false, true, false])

    let passkey = try Self.draw(
      AccountState(.stepUp(StepUpPage(purpose: .add, active: .webauthn, webauthnFailed: true))),
      data: data)

    #expect(Self.field(passkey, .code) == nil)
    #expect(passkey.focus == .button(.proveWithPasskey))
    #expect(Self.buttons(passkey).map(\.action) == [.proveWithPasskey])
    #expect(
      Self.notices(passkey).last == FormMessage(tone: .error, text: said(.stepUpWebauthnError)))
  }

  @Test("removing, removing a passkey and new codes: each with its own words")
  func stepUpPurposes() throws {
    let data = try Self.held(["totp"])
    let remove = try Self.draw(
      AccountState(
        .stepUp(
          StepUpPage(purpose: .remove(id: "f2", label: "Authenticator", passkey: false)))),
      data: data)

    #expect(remove.heading == said(.removeFactorPageTitle))
    #expect(Self.buttons(remove).last?.label == said(.removeFactorSubmit))

    let passkey = try Self.draw(
      AccountState(
        .stepUp(StepUpPage(purpose: .remove(id: "f1", label: "MacBook", passkey: true)))),
      data: data)

    #expect(passkey.heading == said(.removeFactorPasskeyPageTitle))

    let codes = try Self.draw(
      AccountState(.stepUp(StepUpPage(purpose: .regenerate))),
      data: try Self.held(["password"]) { $0["recovery_codes_remaining"] = 4 })

    #expect(codes.heading == said(.regenerateCodesPageTitle))
    #expect(Self.field(codes, .code)?.label == said(.stepUpRecoveryLabel))
  }

  @Test("no factor to prove with: why, and Add a method where one can be added")
  func stepUpNoFactor() throws {
    let content = try Self.draw(
      AccountState(.stepUp(StepUpPage(purpose: .add))), data: try Self.held([]))

    #expect(content.alert == error(.addFactorNoStepUpFactor))
    #expect(Self.links(content) == [.openChange(.addSecondFactor)])
    #expect(content.blocks.count == 1)
  }

  @Test("the first proof: the password, or Email me a code, or why neither can be given")
  func firstProof() throws {
    let password = try Self.draw(
      AccountState(.firstProof(FirstProofPage(purpose: .add))), data: try Self.held(["password"]))

    #expect(Self.fields(password).map(\.key) == [.currentPassword])
    #expect(password.focus == .field(.currentPassword))

    let email = try Self.draw(
      AccountState(.firstProof(FirstProofPage(purpose: .addPasskey))), data: try Self.emailOnly())

    #expect(email.subtitle == said(.addFactorPasskeyStepUpSubtitle))
    #expect(email.focus == .button(.sendStepUpCode))

    let none = try Self.draw(
      AccountState(.firstProof(FirstProofPage(purpose: .add))), data: try Self.held([]))

    #expect(none.alert == error(.addFactorNoFirstStepUpProof))
    #expect(none.sections.isEmpty)
  }

  // MARK: - Adding a method

  @Test("second factors, adding: a card for each kind the Environment allows")
  func addMethod() throws {
    let content = try Self.draw(AccountState(.addMethod), data: try Self.held(["totp"]))
    let cards = content.blocks.compactMap {
      if case .choice(let card) = $0 {
        return card
      }

      return nil
    }

    #expect(content.heading == said(.addFactorPageTitle))
    #expect(cards.map(\.action) == [.startAuthenticatorSetup, .openSecurityKeySetup])
    #expect(
      cards.map(\.title) == [said(.addFactorTotpCardTitle), said(.addFactorWebauthnCardTitle)])
  }

  @Test("second factors, adding on a device that cannot use a security key: no card for one")
  func addMethodKeyUnusable() throws {
    func cards(_ data: AccountOverview) throws -> [FormAction] {
      try Self.draw(AccountState(.addMethod), data: data, passkeys: false, webAuthn: false)
        .blocks.compactMap {
          if case .choice(let card) = $0 {
            return card.action
          }

          return nil
        }
    }

    #expect(try cards(try Self.held(["totp"])) == [.startAuthenticatorSetup])
    #expect(
      try cards(try Self.held(["totp"]) { $0["second_factor_kinds"] = ["webauthn"] }).isEmpty)
  }

  @Test("adding an authenticator app: Open the app or copy the key, then the name and the code")
  func addTotp() throws {
    let enrollment: TotpEnrollmentStart = try AccountSamples.decode([
      "enrollment_token": "e", "otpauth_uri": "otpauth://totp/Example:ada",
      "manual_entry_key": "KEY",
    ])
    let data = try Self.held(["totp"])
    let content = try Self.draw(
      AccountState(.addTotp(TotpSetupPage(enrollment: enrollment))), data: data)
    let groups = content.sections.flatMap { $0 }.compactMap {
      if case .group(let group) = $0 {
        return group
      }

      return nil
    }

    #expect(groups.map(\.ruled) == [false, true])
    #expect(content.subtitle == said(.addFactorTotpOpenSubtitle))
    #expect(
      content.blocks.contains {
        if case .copyBox(let box) = $0 {
          box.value == "KEY" && box.label == said(.addFactorTotpManualKey)
        } else {
          false
        }
      })
    #expect(Self.fields(content).map(\.key) == [.factorLabel, .code])
    #expect(content.focus == .field(.code))
    #expect(
      !content.blocks.contains {
        if case .paragraph(let text) = $0 { text.contains("QR") } else { false }
      })

    var noApp = TotpSetupPage(enrollment: enrollment)

    noApp.appNotOpened = true
    #expect(
      Self.notices(try Self.draw(AccountState(.addTotp(noApp)), data: data)) == [
        FormMessage(tone: .warning, text: said(.addFactorTotpNoApp))
      ])

    var rejected = TotpSetupPage(enrollment: enrollment)

    rejected.codeRejected = true

    let wrong = try Self.draw(AccountState(.addTotp(rejected)), data: data)

    #expect(wrong.alert == error(.addFactorTotpInvalidCode))
    #expect(Self.field(wrong, .code)?.error == said(.addFactorTotpEnterCurrent))
  }

  @Test("adding a key: the name and the button; failed says so; no WebAuthn here says why")
  func addKey() throws {
    let data = try Self.held(["totp"])
    let key = try Self.draw(AccountState(.addWebAuthn(passkey: false, failed: false)), data: data)

    #expect(key.heading == said(.addFactorWebauthnPageTitle))
    #expect(Self.fields(key).map(\.key) == [.factorLabel])
    #expect(Self.buttons(key).map(\.action) == [.addKey(passkey: false)])
    #expect(key.focus == .field(.factorLabel))

    let failed = try Self.draw(AccountState(.addWebAuthn(passkey: false, failed: true)), data: data)

    #expect(Self.notices(failed) == [error(.addFactorWebauthnCeremonyFailed)])

    let unsupported = try Self.draw(
      AccountState(.addWebAuthn(passkey: false, failed: false)), data: data, passkeys: false,
      webAuthn: false)

    #expect(
      Self.notices(unsupported) == [
        FormMessage(tone: .warning, text: said(.addFactorWebauthnDeviceUnsupported))
      ])
    #expect(Self.fields(unsupported).isEmpty)
    #expect(Self.links(unsupported) == [.startAuthenticatorSetup])
  }

  @Test("passkeys, adding: busy with its waiting words; added: said; no native passkeys: why")
  func addPasskey() throws {
    let data = try Self.held(["password"])
    let adding = try Self.draw(
      AccountState(.addWebAuthn(passkey: true, failed: false)), data: data,
      activity: .addKey(passkey: true))
    let button = try #require(Self.buttons(adding).last)

    #expect(adding.heading == said(.addFactorWebauthnPasskeyPageTitle))
    #expect(button.busy)
    #expect(button.busyLabel == said(.addFactorWebauthnPasskeyWaiting))

    let notice = FormMessage(tone: .success, text: said(.noticePasskeyAdded, "iPhone"))

    #expect(try Self.draw(AccountState(.security(data), alert: notice), data: data).alert == notice)

    let unsupported = try Self.draw(
      AccountState(.addWebAuthn(passkey: true, failed: false)), data: data, passkeys: false)

    #expect(
      Self.notices(unsupported) == [
        FormMessage(tone: .warning, text: said(.addFactorWebauthnPasskeyDeviceUnsupported))
      ])
    #expect(Self.buttons(unsupported).isEmpty)
  }

  @Test("an Environment that runs no passkey for a phone app: no passkey to add, no key, no prompt")
  func noNativePasskeys() throws {
    let config = try FormFixtures.config { $0["native_passkeys_available"] = false }
    let screens = AccountScreens(
      config: config, words: Words(try FormFixtures.accountStandInText()), fields: FormFields(),
      platform: FormPlatform(passkeys: true, webAuthn: true), hasReturnURL: true,
      data: try Self.held(["webauthn", "totp"]))

    #expect(screens.platform == FormPlatform(passkeys: false, webAuthn: false))

    let security = screens.describe(AccountState(.security(try AccountSamples.plain())))

    #expect(!"\(security.blocks)".contains("addSignInPasskey"))

    let stepUp = screens.describe(AccountState(.stepUp(StepUpPage(purpose: .add))))

    #expect(Self.field(stepUp, .code) != nil)
    #expect(!"\(stepUp.blocks)".contains("proveWithPasskey"))
  }

  // MARK: - Codes and confirming

  @Test("recovery codes: the warning, the codes, Copy beside Save or share, the box, Continue")
  func codes() throws {
    let data = try Self.held(["totp"])
    let content = try Self.draw(AccountState(.codes(CodesPage(codes: ["aaaa-bbbb"]))), data: data)

    #expect(content.back == nil)
    #expect(
      Self.buttons(content).map(\.action) == [
        .copy("aaaa-bbbb"), .share("aaaa-bbbb"), .continueFromCodes,
      ])

    var unticked = CodesPage(codes: ["aaaa-bbbb"])

    unticked.ackError = true
    #expect(
      try Self.draw(AccountState(.codes(unticked)), data: data).focus == .field(.acknowledgement))
  }

  @Test("sign out everywhere: the box for this device, Cancel beside the red button")
  func signOutEverywhere() throws {
    let data = try Self.held(["password"])
    let content = try Self.draw(AccountState(.confirm(.signOutEverywhere)), data: data)

    #expect(content.heading == said(.confirmSignOutEverywhereTitle))
    #expect(
      content.blocks.contains {
        if case .checkbox(let box) = $0 { box.key == .includeThisDevice } else { false }
      })
    #expect(Self.buttons(content).map(\.style) == [.secondary, .danger])

    let devices = try Self.draw(AccountState(.confirm(.revokeAllDevices)), data: data)

    #expect(devices.heading == said(.confirmRevokeAllDevicesTitle))
    #expect(!devices.blocks.contains { if case .checkbox = $0 { true } else { false } })
  }
}
