import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// What `standInText` answers for `key`, with `values` filled in.
private func said(_ key: WordingKey, _ values: String...) -> String {
  ([FormFixtures.said(key)] + values).joined(separator: " ")
}

/// What the screens after the first sign-in step draw, state by state: the second factor, its
/// setup, the recovery codes and the profile still owed. Built as `SignInScreensTests` builds
/// its states, on stand-in words.
@Suite("Sign-in screens after the first step")
struct SignInFactorScreensTests {
  private static let identity = DirectIdentity(
    id: "00000000-0000-4000-8000-000000000001", email: "ada@example.test", firstName: "Ada",
    lastName: "Lovelace")
  private static let otpauth =
    "otpauth://totp/Example:ada%40example.test?secret=JBSWY3DPEHPK3PXP&issuer=Example"

  private static func flow(
    days: Int = 0, passkeyLogin: Bool = false, webAuthn: Bool = true,
    _ change: (inout [String: Any]) -> Void = { _ in }
  ) throws -> SignInFlow {
    let config = try FormFixtures.config {
      $0["mfa_trusted_device_days"] = days
      $0["passkey_login_enabled"] = passkeyLogin
      $0["product_display_name"] = "Example"
      $0["native_passkeys_available"] = true
      change(&$0)
    }

    return SignInFlow(
      config: config, words: Words(try FormFixtures.standInText()),
      platform: FormPlatform(passkeys: false, webAuthn: webAuthn), hasReturnURL: true)
  }

  private static func draw(
    _ state: SignInState, _ flow: SignInFlow, activity: FormAction? = nil, cancel: Bool = false
  ) throws -> ScreenContent {
    Screens(
      flow: flow, fields: FormFields(), activity: activity.map { Activity(action: $0) },
      showsCancel: cancel
    ).describe(state.inCatalog())
  }

  private static func decode<Value: Decodable>(_ object: Any) throws -> Value {
    try JSONDecoder().decode(Value.self, from: JSONSerialization.data(withJSONObject: object))
  }

  private static func refused(_ code: String, status: Int = 400) -> CanopyError {
    .refused(code: code, description: nil, status: status, retryAfterSeconds: nil, details: nil)
  }

  // MARK: - Reading what is drawn

  private static func all(_ blocks: [Block]) -> [Block] {
    blocks.flatMap { block -> [Block] in
      switch block {
      case .disclosure(let inner):
        return [block] + all(inner.blocks)
      case .group(let group):
        return [block] + all(group.blocks)
      case .pair(let first, let second):
        return [block, .signupField(first), .signupField(second)]
      case .actions(let buttons):
        return [block] + buttons.map(Block.button)
      default:
        return [block]
      }
    }
  }

  private static func fields(_ content: ScreenContent) -> [FieldBlock] {
    all(content.blocks).compactMap {
      switch $0 {
      case .field(let field), .codeField(let field):
        return field
      default:
        return nil
      }
    }
  }

  private static func field(_ content: ScreenContent, _ key: FieldKey) throws -> FieldBlock {
    try #require(fields(content).first { $0.key == key })
  }

  private static func buttons(_ content: ScreenContent) -> [ButtonBlock] {
    all(content.blocks).compactMap {
      if case .button(let button) = $0 {
        return button
      }

      return nil
    }
  }

  private static func button(_ content: ScreenContent, _ action: FormAction) throws -> ButtonBlock {
    try #require(buttons(content).first { $0.action == action })
  }

  private static func notices(_ content: ScreenContent) -> [FormMessage] {
    content.blocks.compactMap {
      if case .notice(let message) = $0 {
        return message
      }

      return nil
    }
  }

  private static func rows(_ content: ScreenContent) -> [MethodRow] {
    content.blocks.flatMap { block -> [MethodRow] in
      if case .methodRows(let rows) = block {
        return rows.rows
      }

      return []
    }
  }

  private static func checkboxes(_ content: ScreenContent) -> [CheckboxBlock] {
    content.blocks.compactMap {
      if case .checkbox(let box) = $0 {
        return box
      }

      return nil
    }
  }

  private static func links(_ content: ScreenContent) -> [FormAction] {
    content.blocks.flatMap { block -> [FormAction] in
      switch block {
      case .links(let links):
        return links.map(\.action)
      case .whoLine(let line):
        return line.link.map { [$0.action] } ?? []
      default:
        return []
      }
    }
  }

  // MARK: - Second factor

  private static func challenge(
    _ factors: [MfaFactor] = [.totp, .emailOtp, .recoveryCode], active: MfaFactor = .totp,
    _ change: (inout MfaChallengePage) -> Void = { _ in }
  ) -> SignInState {
    var page = MfaChallengePage(challengeToken: "challenge", factors: factors, active: active)

    change(&page)

    return SignInState(.mfaChallenge(page))
  }

  @Test("second factor, authenticator code: the code field, focused, and Verify")
  func authenticatorCode() throws {
    let content = try Self.draw(Self.challenge(), try Self.flow())
    let code = try Self.field(content, .code)

    #expect(content.heading == said(.mfaChallengeTitle))
    #expect(code.label == said(.mfaChallengeTotpLabel))
    #expect(code.hint == said(.mfaChallengeTotpHint))
    #expect(code.role == .oneTimeCode)
    #expect(code.maxLength == 6)
    #expect(code.submit == .verifyMfaCode)
    #expect(content.focus == .field(.code))
    #expect(try Self.button(content, .verifyMfaCode).label == said(.mfaChallengeVerify))
  }

  @Test("second factor, emailed code to send: why, and the button, focused")
  func emailCodeToSend() throws {
    let content = try Self.draw(Self.challenge(active: .emailOtp), try Self.flow())

    #expect(content.blocks.first == .paragraph(said(.mfaChallengeEmailOtpSendHint)))
    #expect(try Self.button(content, .sendMfaEmailCode).label == said(.mfaChallengeEmailOtpSend))
    #expect(Self.fields(content).isEmpty)
    #expect(content.focus == .button(.sendMfaEmailCode))
  }

  @Test("second factor, emailed code sent: the code, Verify, and a way to send it again")
  func emailCodeSent() throws {
    let content = try Self.draw(
      Self.challenge(active: .emailOtp) { $0.emailOtpSent = true }, try Self.flow())
    let code = try Self.field(content, .code)

    #expect(code.label == said(.mfaChallengeEmailOtpLabel))
    #expect(code.hint == said(.mfaChallengeEmailOtpSentHint))
    #expect(code.maxLength == 8)
    #expect(try Self.button(content, .resendMfaEmailCode).style == .secondary)
    #expect(content.focus == .field(.code))
  }

  @Test("second factor, emailed code sent again: Send again busy")
  func emailCodeSentAgain() throws {
    let content = try Self.draw(
      Self.challenge(active: .emailOtp) { $0.emailOtpSent = true }, try Self.flow(),
      activity: .resendMfaEmailCode)

    #expect(try Self.button(content, .resendMfaEmailCode).busy)
    #expect(try Self.button(content, .verifyMfaCode).disabled)
  }

  @Test("second factor, emailed code asked too soon: the refusal in the alert")
  func emailCodeTooSoon() throws {
    let flow = try Self.flow()
    var state = Self.challenge(active: .emailOtp) { $0.emailOtpSent = true }

    state.alert = flow.refusal(Self.refused("mfa.email_otp_rate_limited"))

    #expect(
      try Self.draw(state, flow).alert
        == FormMessage(tone: .error, text: "R(mfa.email_otp_rate_limited)"))
  }

  @Test("second factor, security key waiting: the button says it is waiting")
  func securityKeyWaiting() throws {
    let content = try Self.draw(
      Self.challenge([.webauthn, .totp], active: .webauthn), try Self.flow(),
      activity: .verifyMfaWebAuthn)
    let button = try Self.button(content, .verifyMfaWebAuthn)

    #expect(content.blocks.first == .paragraph(said(.mfaChallengeWebauthnHint)))
    #expect(button.label == said(.mfaChallengeWebauthnCta))
    #expect(button.busy)
    #expect(button.busyLabel == said(.mfaChallengeWebauthnWaiting))
  }

  @Test("second factor, security key failed: said in its panel, not in the alert")
  func securityKeyFailed() throws {
    let content = try Self.draw(
      Self.challenge([.webauthn, .totp], active: .webauthn) { $0.webauthnFailed = true },
      try Self.flow())

    #expect(
      Self.notices(content) == [FormMessage(tone: .error, text: said(.mfaChallengeWebauthnError))])
    #expect(content.alert == nil)
    #expect(content.focus == .button(.verifyMfaWebAuthn))
  }

  @Test("second factor, recovery code: letters and digits, nineteen long")
  func recoveryCode() throws {
    let code = try Self.field(
      try Self.draw(Self.challenge(active: .recoveryCode), try Self.flow()), .code)

    #expect(code.label == said(.mfaChallengeRecoveryLabel))
    #expect(code.hint == said(.mfaChallengeRecoveryHint))
    #expect(code.role == .recoveryCode)
    #expect(code.role.keyboard == .ascii)
    #expect(code.maxLength == 19)
  }

  @Test("second factor, a choice between them: a row each, the one shown selected")
  func factorChoice() throws {
    let content = try Self.draw(
      Self.challenge([.webauthn, .totp, .emailOtp, .recoveryCode], active: .emailOtp),
      try Self.flow())
    let rows = Self.rows(content)

    #expect(
      rows.map(\.action) == [
        .chooseFactor(.webauthn), .chooseFactor(.totp), .chooseFactor(.emailOtp),
        .chooseFactor(.recoveryCode),
      ])
    #expect(rows.map(\.icon) == [.key, .phone, .mail, .lock])
    #expect(rows.map(\.selected) == [false, false, true, false])
    #expect(rows.first?.title == said(.mfaChallengeMethodsWebauthnTitle))
    #expect(rows.first?.detail == said(.mfaChallengeMethodsWebauthnDetail))
  }

  @Test("second factor, one factor only: no rows to choose from")
  func singleFactor() throws {
    #expect(Self.rows(try Self.draw(Self.challenge([.totp]), try Self.flow())).isEmpty)
  }

  @Test("second factor, wrong code for each: Check the code beside the field, the refusal above")
  func wrongCode() throws {
    let flow = try Self.flow()

    for (factor, code) in [
      (MfaFactor.totp, "mfa.totp_code_invalid"), (.recoveryCode, "mfa.recovery_code_invalid"),
      (.emailOtp, "mfa.email_otp_code_invalid"),
    ] {
      var state = Self.challenge(active: factor) {
        $0.fieldError = true
        $0.emailOtpSent = true
      }

      state.alert = flow.refusal(Self.refused(code, status: 401))

      let content = try Self.draw(state, flow)

      #expect(try Self.field(content, .code).error == said(.mfaChallengeCheckCode))
      #expect(content.alert == FormMessage(tone: .error, text: "R(\(code))"))
    }
  }

  @Test("second factor, locked: why, and only the way back")
  func challengeLocked() throws {
    let flow = try Self.flow()
    let page = MfaChallengePage(challengeToken: "challenge", factors: [.totp], active: .totp)
    let state = try #require(
      flow.challengeEnded(Self.refused("mfa.challenge_locked", status: 401), on: page))
    let content = try Self.draw(state, flow)

    #expect(content.alert == FormMessage(tone: .error, text: said(.mfaChallengeLocked)))
    #expect(Self.fields(content).isEmpty)
    #expect(Self.buttons(content).isEmpty)
    #expect(Self.links(content) == [.openSignIn])
  }

  @Test("second factor, expired: why, and only the way back")
  func challengeExpired() throws {
    let flow = try Self.flow()
    let page = MfaChallengePage(challengeToken: "challenge", factors: [.totp], active: .totp)
    let state = try #require(
      flow.challengeEnded(Self.refused("mfa.challenge_invalid", status: 401), on: page))
    let content = try Self.draw(state, flow)

    #expect(content.alert == FormMessage(tone: .error, text: said(.mfaChallengeExpired)))
    #expect(Self.links(content) == [.openSignIn])
  }

  @Test("second factor, only a security key on a device that cannot use one: why, the way back")
  func challengeKeyUnsupported() throws {
    let flow = try Self.flow(webAuthn: false)
    let step = flow.afterStep(
      .mfaRequired(
        challengeToken: "c", factors: ["webauthn"], expiresAt: "", identity: Self.identity),
      email: nil, fromSignUp: false, verifyShown: false)
    let content = try Self.draw(step.state, flow)

    #expect(
      content.alert == FormMessage(tone: .error, text: said(.mfaEnrollWebauthnUnsupportedDevice)))
    #expect(Self.links(content) == [.openSignIn])
  }

  @Test("Remember this device, where the Environment trusts a device for some days")
  func rememberDeviceShown() throws {
    let box = try #require(
      Self.checkboxes(try Self.draw(Self.challenge(), try Self.flow(days: 30))).first)

    #expect(box.key == .rememberDevice)
    #expect(box.label == said(.mfaChallengeRememberDeviceLabel, "30"))
    #expect(!box.required)
  }

  @Test("no Remember this device where the Environment trusts no device")
  func rememberDeviceHidden() throws {
    for active in [MfaFactor.totp, .recoveryCode, .webauthn] {
      let content = try Self.draw(
        Self.challenge([.webauthn, .totp, .recoveryCode], active: active), try Self.flow(days: 0))

      #expect(Self.checkboxes(content).isEmpty)
    }
  }

  // MARK: - Setting up a second factor

  private static func totp() throws -> MfaEnrollmentTotp {
    try decode(["otpauth_uri": otpauth, "manual_entry_key": "JBSWY3DPEHPK3PXP"])
  }

  private static func enroll(
    _ factors: [MfaEnrollmentFactor] = [.totp, .webauthn], active: MfaEnrollmentFactor = .totp,
    _ change: (inout MfaEnrollPage) -> Void = { _ in }
  ) throws -> SignInState {
    var page = MfaEnrollPage(
      enrollmentToken: "enrol", factors: factors,
      totp: factors.contains(.totp) ? try totp() : nil, active: active)

    change(&page)

    return SignInState(.mfaEnroll(page))
  }

  @Test("set up, the choice of authenticator app or security key")
  func enrollChoice() throws {
    let content = try Self.draw(try Self.enroll(), try Self.flow())
    let rows = Self.rows(content)

    #expect(content.heading == said(.mfaEnrollTitle))
    #expect(rows.map(\.action) == [.chooseEnrollFactor(.totp), .chooseEnrollFactor(.webauthn)])
    #expect(
      rows.map(\.title) == [said(.mfaEnrollMethodsTotpTitle), said(.mfaEnrollMethodsWebauthnTitle)])
    #expect(
      rows.map(\.detail)
        == [said(.mfaEnrollMethodsTotpOpenDetail), said(.mfaEnrollMethodsWebauthnDetail)])
    #expect(rows.map(\.selected) == [true, false])
  }

  @Test("set up, the authenticator app's steps: open it, or copy the key, then the first code")
  func enrollAuthenticatorSteps() throws {
    let content = try Self.draw(try Self.enroll([.totp]), try Self.flow())
    let url = try #require(URL(string: Self.otpauth))

    #expect(
      Array(content.blocks.prefix(5)) == [
        .step(number: 1, title: said(.mfaEnrollOpenStep)),
        .paragraph(said(.mfaEnrollOpenBody)),
        .button(
          ButtonBlock(
            label: said(.mfaEnrollOpenApp), action: .openAuthenticator(url), style: .secondary,
            isMain: false, accessibilityLabel: said(.mfaEnrollOpenApp))),
        .copyBox(
          CopyBoxBlock(
            value: "JBSWY3DPEHPK3PXP", copy: said(.shellCopy), copied: said(.shellCopied),
            label: said(.mfaEnrollManualKey))),
        .step(number: 2, title: said(.mfaEnrollVerifyStep)),
      ])
    #expect(
      content.sections.first?.compactMap { block -> Bool? in
        if case .group(let group) = block {
          return group.ruled
        }

        return nil
      } == [false, true])
    #expect(try Self.field(content, .factorLabel).label == said(.mfaEnrollNameLabel))
    #expect(try Self.field(content, .factorLabel).maxLength == 80)
    #expect(try Self.field(content, .code).role == .oneTimeCode)
    #expect(try Self.button(content, .enrollTotp).label == said(.mfaEnrollVerifyAndContinue))
    #expect(content.focus == .field(.code))
    #expect(Self.rows(content).isEmpty)
    #expect(!content.blocks.contains { if case .codeGrid = $0 { true } else { false } })
  }

  @Test("set up, no authenticator app opened: said under the button")
  func enrollNoApp() throws {
    let content = try Self.draw(
      try Self.enroll([.totp]) { $0.appNotOpened = true }, try Self.flow())

    #expect(Self.notices(content) == [FormMessage(tone: .warning, text: said(.mfaEnrollNoApp))])
  }

  @Test("set up, code rejected: the refusal, and the same key")
  func enrollCodeRejected() throws {
    let flow = try Self.flow()
    var state = try Self.enroll([.totp])

    state.alert = flow.refusal(Self.refused("mfa.totp_code_invalid"))

    let content = try Self.draw(state, flow)

    #expect(content.alert == FormMessage(tone: .error, text: "R(mfa.totp_code_invalid)"))
    #expect(
      content.blocks.contains(
        .copyBox(
          CopyBoxBlock(
            value: "JBSWY3DPEHPK3PXP", copy: said(.shellCopy), copied: said(.shellCopied),
            label: said(.mfaEnrollManualKey)))))
  }

  @Test("set up, security key: what it does, its name, and the button")
  func enrollSecurityKey() throws {
    let content = try Self.draw(
      try Self.enroll(active: .webauthn), try Self.flow(passkeyLogin: true))

    #expect(content.blocks.first == .paragraph(said(.mfaEnrollWebauthnBodyDevice)))
    #expect(content.blocks.contains(.paragraph(said(.mfaEnrollWebauthnSignsIn))))
    #expect(try Self.field(content, .factorLabel).submit == nil)
    #expect(try Self.button(content, .enrollWebAuthn).label == said(.mfaEnrollWebauthnCta))
    #expect(content.focus == .button(.enrollWebAuthn))
    #expect(Self.rows(content).map(\.selected) == [false, true])
  }

  @Test("set up, security key waiting and failed")
  func enrollSecurityKeyBusyAndFailed() throws {
    let busy = try Self.button(
      try Self.draw(
        try Self.enroll([.webauthn], active: .webauthn), try Self.flow(), activity: .enrollWebAuthn),
      .enrollWebAuthn)
    let failed = try Self.draw(
      try Self.enroll([.webauthn], active: .webauthn) { $0.webauthnFailed = true }, try Self.flow())

    #expect(busy.busyLabel == said(.mfaEnrollWebauthnWaiting))
    #expect(
      Self.notices(failed) == [FormMessage(tone: .error, text: said(.mfaEnrollWebauthnError))])
  }

  @Test("set up, only a key offered on a device that cannot use one: why, and no button")
  func enrollKeyUnsupported() throws {
    let flow = try Self.flow(webAuthn: false)
    let step = flow.afterStep(
      .mfaEnrollmentRequired(
        enrollmentToken: "e", factors: ["webauthn"], totp: nil, identity: Self.identity),
      email: nil, fromSignUp: false, verifyShown: false)
    let content = try Self.draw(step.state, flow)

    #expect(
      Self.notices(content)
        == [FormMessage(tone: .error, text: said(.mfaEnrollWebauthnUnsupportedDevice))])
    #expect(Self.buttons(content).isEmpty)
  }

  @Test("set up, expired: why, and only the way back")
  func enrollExpired() throws {
    let content = try Self.draw(try Self.enroll { $0.expired = true }, try Self.flow())

    #expect(content.alert == FormMessage(tone: .error, text: said(.mfaEnrollExpired)))
    #expect(Self.links(content) == [.openSignIn])
    #expect(Self.fields(content).isEmpty)
  }

  // MARK: - Recovery codes

  private static let codes = ["AAAA-BBBB", "CCCC-DDDD"]

  private static func recovery(ackError: Bool = false) -> SignInState {
    SignInState(
      .mfaEnrollmentCodes(
        MfaEnrollmentCodesPage(
          next: .signedIn(
            SignedInStep(
              identity: identity, mfaEnrollmentPending: nil, recoveryCodes: codes,
              deviceRemembered: nil)), ackError: ackError, verify: true)))
  }

  @Test("recovery codes, shown once: the warning, the codes, Copy, Save or share, the box")
  func recoveryCodesShown() throws {
    let content = try Self.draw(Self.recovery(), try Self.flow())
    let text = Self.codes.joined(separator: "\n")

    #expect(content.heading == said(.recoveryCodesTitle))
    #expect(
      Self.notices(content) == [FormMessage(tone: .warning, text: said(.recoveryCodesWarning))])
    #expect(
      content.blocks.contains(
        .codeGrid(
          CodeGridBlock(codes: Self.codes, accessibilityLabel: said(.recoveryCodesListLabel)))))
    #expect(try Self.button(content, .copy(text)).label == said(.shellCopy))
    #expect(try Self.button(content, .share(text)).label == said(.recoveryCodesShare))
    #expect(Self.checkboxes(content).map(\.label) == [said(.recoveryCodesAcknowledge)])
    #expect(Self.checkboxes(content).first?.error == nil)
    #expect(
      try Self.button(content, .acknowledgeRecoveryCodes).label == said(.recoveryCodesContinue))
  }

  @Test("recovery codes, the box unticked: its error, and focus on it")
  func recoveryCodesUnticked() throws {
    let content = try Self.draw(Self.recovery(ackError: true), try Self.flow())

    #expect(Self.checkboxes(content).first?.error == said(.recoveryCodesAcknowledgeRequired))
    #expect(content.focus == .field(.acknowledgement))
  }

  // MARK: - Finish your profile

  private static func profile(
    _ fields: [[String: Any]], verify: Bool = false, problems: [[String: Any]] = [],
    alert: FormMessage? = nil
  ) throws -> SignInState {
    let hold = ProfileHold(
      completionToken: "hold", fields: try decode(fields), expiresAt: "", identity: identity,
      recoveryCodes: nil)

    return SignInState(
      .finishProfile(FinishProfilePage(hold: hold, verify: verify, problems: try decode(problems))),
      alert: alert)
  }

  private static var company: [String: Any] {
    [
      "key": "company", "type": "short_text", "required": true, "label": "Company",
      "person_can_see": true,
    ]
  }
  private static var team: [String: Any] {
    [
      "key": "team", "type": "dropdown", "required": true, "label": "Team", "person_can_see": true,
      "choices": [["value": "eng", "label": "Engineering"]],
    ]
  }

  @Test("finish your profile, one field: the one-field subtitle, focused")
  func profileOneField() throws {
    let content = try Self.draw(try Self.profile([Self.company]), try Self.flow())

    #expect(content.heading == said(.profileTitle))
    #expect(content.subtitle == said(.profileSubtitleOne, "Example"))
    #expect(content.focus == .field(.profile("company")))
    #expect(try Self.button(content, .completeProfile).label == said(.acceptInviteContinue))
  }

  @Test("finish your profile, several fields: in their order")
  func profileSeveralFields() throws {
    let content = try Self.draw(
      try Self.profile([
        ["key": "first_name", "type": "built_in", "required": true], Self.company, Self.team,
      ]),
      try Self.flow())
    let keys = Self.all(content.blocks).compactMap { block -> FieldKey? in
      if case .signupField(let field) = block {
        return field.key
      }

      return nil
    }

    #expect(content.subtitle == said(.profileSubtitleMany, "Example"))
    #expect(keys == [.firstName, .profile("company"), .profile("team")])
  }

  @Test("finish your profile, the step indicator: signing in, the second factor, this screen")
  func profileStepIndicator() throws {
    let flow = try Self.flow()
    let withFactor = try #require(
      try Self.draw(try Self.profile([Self.company], verify: true), flow).progress)
    let without = try #require(try Self.draw(try Self.profile([Self.company]), flow).progress)

    #expect(
      withFactor.steps.map(\.title) == [
        said(.commonSignIn), said(.mfaEnrollVerifyStep), said(.profileStepLabel),
      ])
    #expect(withFactor.steps.map(\.status) == [.done, .done, .current])
    #expect(withFactor.steps.first?.accessibilityLabel == said(.stepsDone, said(.commonSignIn)))
    #expect(withFactor.count == said(.stepsCount, "3", "3"))
    #expect(without.steps.map(\.title) == [said(.commonSignIn), said(.profileStepLabel)])
  }

  @Test("finish your profile, submitting: Continue busy, every field still")
  func profileSubmitting() throws {
    let content = try Self.draw(
      try Self.profile([Self.company, Self.team]), try Self.flow(), activity: .completeProfile)

    #expect(try Self.button(content, .completeProfile).busy)
    #expect(
      Self.all(content.blocks).allSatisfy {
        if case .signupField(let field) = $0 { field.disabled } else { true }
      })
  }

  @Test("finish your profile, errors on fields: each beside its field, the list first")
  func profileErrors() throws {
    let content = try Self.draw(
      try Self.profile(
        [Self.company, Self.team],
        problems: [
          ["key": "company", "code": "required", "message": "Required"],
          ["key": "team", "code": "not_a_choice", "message": "No"],
        ]), try Self.flow())

    #expect(content.focus == .errorSummary)
    #expect(content.blocks.first.map { if case .errorSummary = $0 { true } else { false } } == true)
  }

  @Test("finish your profile, changed meanwhile: said in the alert, the answers kept")
  func profileChanged() throws {
    let content = try Self.draw(
      try Self.profile(
        [Self.company], alert: FormMessage(tone: .error, text: said(.profileChanged))),
      try Self.flow())

    #expect(content.alert == FormMessage(tone: .error, text: said(.profileChanged)))
    #expect(content.focus == .field(.profile("company")))
  }

  @Test("finish your profile, cannot be skipped: only Continue, and Sign out beside who is in")
  func profileNoSkip() throws {
    let content = try Self.draw(try Self.profile([Self.company]), try Self.flow())
    let who = content.blocks.compactMap { block -> WhoLineBlock? in
      if case .whoLine(let line) = block {
        return line
      }

      return nil
    }

    #expect(Self.buttons(content).map(\.action) == [.completeProfile])
    #expect(Self.links(content) == [.signOutOfProfile])
    #expect(who.map(\.text) == [said(.profileSignedInAs, "ada@example.test")])
    #expect(who.first?.link?.label == said(.acceptInviteSignOut))
    #expect(content.cancel == nil)
  }
}
