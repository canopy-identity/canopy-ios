import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// What takes focus as each screen is drawn, as the web form names its `focus` for each view:
/// the first thing to type into, or the field a refusal is about.
@Suite("Screen focus")
struct ScreenFocusTests {
  private static let email = "ada@example.test"

  private static func flow() throws -> SignInFlow {
    let config = try FormFixtures.config { config in
      config["password_login_enabled"] = true
      config["email_otp_login_enabled"] = true
      config["passkey_login_enabled"] = false
      config["native_passkeys_available"] = false
      config["sso_login_enabled"] = true
      config["allow_self_signup"] = true
    }

    return SignInFlow(
      config: config, words: Words(try FormFixtures.standInText()),
      platform: FormPlatform(passkeys: true, webAuthn: true), hasReturnURL: true)
  }

  /// The focus `page` is drawn with; a state the catalog holds is checked against it.
  private static func focus(
    _ page: SignInPage, typed: SignInFields = SignInFields(), catalogued: Bool = true
  ) throws -> FocusTarget? {
    let state = SignInState(page)

    return Screens(flow: try flow(), fields: typed, showsCancel: false)
      .describe(catalogued ? state.inCatalog() : state).focus
  }

  @Test("signing in by password: the email, or the password once an email is typed")
  func password() throws {
    #expect(try Self.focus(.login(LoginPage(view: .password))) == .field(.email))
    #expect(
      try Self.focus(.login(LoginPage(view: .password)), typed: SignInFields(email: Self.email))
        == .field(.password))
  }

  @Test("the emailed code: the email to send it to, then the code once it is sent")
  func emailedCode() throws {
    #expect(try Self.focus(.login(LoginPage(view: .code))) == .field(.email))
    #expect(try Self.focus(.login(LoginPage(view: .code, otpSent: true))) == .field(.code))
  }

  @Test("single sign-on: the work email, or the recovery code while that is open")
  func sso() throws {
    #expect(try Self.focus(.login(LoginPage(view: .sso))) == .field(.email))
    #expect(
      try Self.focus(.login(LoginPage(view: .sso, ssoRecoveryOpen: true))) == .field(.code))
  }

  @Test("verifying the address and asking for a reset: the code, the email")
  func verifyAndForgot() throws {
    #expect(
      try Self.focus(.verifyFirst(VerifyFirstPage(email: Self.email, reason: .signUp)))
        == .field(.code))
    #expect(try Self.focus(.forgotPassword) == .field(.email))
  }

  @Test("a reset by code: the code, the new password after two that differed or a breach")
  func resetCode() throws {
    #expect(
      try Self.focus(.resetPasswordCode(ResetPasswordCodePage(email: Self.email)))
        == .field(.code))
    #expect(
      try Self.focus(
        .resetPasswordCode(ResetPasswordCodePage(email: Self.email, errorField: .confirmPassword)))
        == .field(.password))
    #expect(
      try Self.focus(
        .resetPasswordCode(ResetPasswordCodePage(email: Self.email, errorField: .password)))
        == .field(.password))
  }

  @Test("a reset by link: the new password, the second one after two that differed")
  func resetLink() throws {
    #expect(try Self.focus(.resetPassword(ResetPasswordPage(token: "t"))) == .field(.password))
    #expect(
      try Self.focus(
        .resetPassword(ResetPasswordPage(token: "t", errorField: .confirmPassword)),
        catalogued: false) == .field(.confirmPassword))
  }

  @Test("a second factor by authenticator app: its code")
  func challenge() throws {
    #expect(
      try Self.focus(
        .mfaChallenge(
          MfaChallengePage(challengeToken: "c", factors: [.totp, .recoveryCode], active: .totp)))
        == .field(.code))
  }

  /// The screen `page` draws, as the view is given it.
  private static func content(_ page: SignInPage) throws -> ScreenContent {
    Screens(flow: try flow(), fields: SignInFields(), showsCancel: false)
      .describe(SignInState(page))
  }

  @Test("a new screen with a new request moves focus to that screen's target, not the last one's")
  func arrivalReadsTheNewScreen() throws {
    let forgot = FocusArrival(content: try Self.content(.forgotPassword), request: 1)
    let reset = FocusArrival(
      content: try Self.content(.resetPasswordCode(ResetPasswordCodePage(email: Self.email))),
      request: 2)
    let mismatch = FocusArrival(
      content: try Self.content(
        .resetPasswordCode(ResetPasswordCodePage(email: Self.email, errorField: .confirmPassword))),
      request: 3)

    #expect(forgot.target == .field(.email))
    #expect(reset.target == .field(.code))
    #expect(mismatch.target == .field(.password))
    #expect(reset.request != forgot.request)
    #expect(mismatch.request != reset.request)
  }

  // MARK: - Making the move stick

  /// Drive a move to `.email` where focus is seen as `seen`, one value per step; `cancelAfter`
  /// cancels once that many steps have passed. Answers the decision and how often focus was set.
  @MainActor
  private static func drive(
    _ seen: [FieldKey?], cancelAfter: Int? = nil
  ) async -> (FocusRetry.Decision, sets: Int) {
    var looks = seen[...]
    var steps = 0
    var sets = 0
    let decision = await FocusRetry.move(
      to: .email,
      observe: { looks.popFirst() ?? nil },
      set: { _ in sets += 1 },
      wait: { steps += 1 },
      cancelled: { cancelAfter.map { steps >= $0 } ?? false })

    return (decision, sets)
  }

  @Test("a field that takes focus at once is set once")
  func focusHoldsAtOnce() async {
    let (decision, sets) = await Self.drive([.email])

    #expect(decision == .held)
    #expect(sets == 1)
  }

  @Test("a field that loses focus to none is set again until it holds")
  func focusSetAgainUntilHeld() async {
    let (decision, sets) = await Self.drive([nil, nil, .email])

    #expect(decision == .held)
    #expect(sets == 3)
  }

  @Test("the reader choosing another field stops the move")
  func focusReaderChose() async {
    let (decision, sets) = await Self.drive([nil, .password])

    #expect(decision == .readerChose)
    #expect(sets == 2)
  }

  @Test("the next request cancels the move")
  func focusCancelled() async {
    let (decision, sets) = await Self.drive([nil, nil, nil], cancelAfter: 2)

    #expect(decision == .cancelled)
    #expect(sets == 2)
  }

  @Test("a field that never takes focus is set a bounded number of times")
  func focusOutOfAttempts() async {
    let (decision, sets) = await Self.drive(Array(repeating: nil, count: 20))

    #expect(decision == .outOfAttempts)
    #expect(sets == FocusRetry.attempts + 1)
  }

  @Test("the decision after a step, from what is seen")
  func focusDecision() {
    #expect(
      FocusRetry.decide(observed: nil, target: .email, attemptsLeft: 1, cancelled: false)
        == .setAgain)
    #expect(
      FocusRetry.decide(observed: .email, target: .email, attemptsLeft: 1, cancelled: false)
        == .held)
    #expect(
      FocusRetry.decide(observed: .code, target: .email, attemptsLeft: 1, cancelled: false)
        == .readerChose)
    #expect(
      FocusRetry.decide(observed: nil, target: .email, attemptsLeft: 0, cancelled: false)
        == .outOfAttempts)
    #expect(
      FocusRetry.decide(observed: nil, target: .email, attemptsLeft: 1, cancelled: true)
        == .cancelled)
  }
}
