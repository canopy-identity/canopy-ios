import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// How each screen splits into parts, as the web form splits its card into top-level `.hp-body`
/// elements: a form, or a group such as the links under it. The parts stand `body_gap` apart and
/// the blocks inside one `field_gap` apart, so a part drawn wrong is a gap drawn wrong.
@Suite("Screen parts")
struct ScreenSectionsTests {
  private static let email = "ada@example.test"
  private static let identity = DirectIdentity(
    id: "00000000-0000-4000-8000-000000000001", email: email, firstName: "Ada",
    lastName: "Lovelace")

  private static func flow(_ change: (inout [String: Any]) -> Void = { _ in }) throws
    -> SignInFlow
  {
    let config = try FormFixtures.config { config in
      config["password_login_enabled"] = true
      config["email_otp_login_enabled"] = false
      config["passkey_login_enabled"] = false
      config["native_passkeys_available"] = false
      config["sso_login_enabled"] = false
      config["social_providers"] = [[String: Any]]()
      config["allow_self_signup"] = true
      change(&config)
    }

    return SignInFlow(
      config: config, words: Words(try FormFixtures.standInText()),
      platform: FormPlatform(passkeys: true, webAuthn: true), hasReturnURL: true)
  }

  private static var google: [String: Any] {
    ["slug": "google", "kind": "google", "display_name": "Google"]
  }

  /// Each part, as the kinds of its blocks.
  private static func shape(
    _ state: SignInState, _ flow: SignInFlow, cancel: Bool = false
  ) -> [String] {
    let content = Screens(flow: flow, fields: FormFields(), showsCancel: cancel)
      .describe(state.inCatalog())

    return content.drawnSections.map { section in
      section.map(kind).joined(separator: " ")
    }
  }

  private static func kind(_ block: Block) -> String {
    switch block {
    case .field: "field"
    case .codeField: "code"
    case .button: "button"
    case .actions: "actions"
    case .links: "links"
    case .divider: "or"
    case .providers: "providers"
    case .methodRows: "methods"
    case .footnote: "footnote"
    case .paragraph: "paragraph"
    case .copyBox: "copy"
    case .codeGrid: "codes"
    case .checkbox: "checkbox"
    case .summary: "summary"
    case .whoLine: "who"
    case .consent: "consent"
    case .stepIndicator: "steps"
    case .errorSummary: "errors"
    case .signupField: "signup"
    case .pair: "pair"
    case .disclosure: "disclosure"
    case .step: "step"
    case .notice: "notice"
    case .group: "group"
    case .section: "section"
    case .rows: "rows"
    case .emptyState: "empty"
    case .saveBar: "save-bar"
    case .detail: "detail"
    case .fieldset: "fieldset"
    case .radios: "radios"
    case .choice: "choice"
    case .hint: "hint"
    case .body: "body"
    }
  }

  /// Each part of an account form screen, as the kinds of its blocks.
  private static func accountShape(_ state: AccountState, fields: [[String: Any]]? = nil) throws
    -> [String]
  {
    let config = try FormFixtures.config { config in
      if let fields {
        config["signup_fields"] = fields
      }
    }
    let content = AccountScreens(
      config: config, words: Words(try FormFixtures.accountStandInText()), fields: FormFields()
    ).describe(state.inCatalog())

    return content.drawnSections.map { section in
      section.map(kind).joined(separator: " ")
    }
  }

  @Test("the security settings: each section a part of its own, straight on the card")
  func accountSecurity() throws {
    #expect(
      try Self.accountShape(AccountState(.security(AccountSamples.full()))) == [
        "section", "section", "section", "section",
      ])
  }

  @Test("the profile: its sections and the save bar in one part")
  func accountProfile() throws {
    let profile = try AccountSamples.profile { $0["profile"] = AccountSamples.answers }

    #expect(
      try Self.accountShape(
        AccountState(.profile(ProfilePage(profile: profile))),
        fields: AccountSamples.profileFields()) == ["section section save-bar"])
  }

  @Test("signing in by password: the providers, the or, the form, the other ways, the footnote")
  func loginPassword() throws {
    let flow = try Self.flow {
      $0["email_otp_login_enabled"] = true
      $0["social_providers"] = [Self.google]
    }

    #expect(
      Self.shape(SignInState(.login(LoginPage(view: .password))), flow) == [
        "providers", "or", "field field button", "or links", "footnote",
      ])
  }

  @Test("the emailed code sent: the code form, sending it again, another address")
  func loginCodeSent() throws {
    let flow = try Self.flow {
      $0["password_login_enabled"] = false
      $0["email_otp_login_enabled"] = true
    }

    #expect(
      Self.shape(SignInState(.login(LoginPage(view: .code, otpSent: true))), flow) == [
        "field code button", "button", "links",
      ])
  }

  @Test("signing up: the providers, the or, the form, the way back to signing in")
  func register() throws {
    let flow = try Self.flow { $0["social_providers"] = [Self.google] }
    let shape = Self.shape(SignInState(.register(RegisterPage())), flow)

    #expect(shape.count == 4)
    #expect(shape.first == "providers")
    #expect(shape[1] == "or")
    #expect(shape[2].hasSuffix("button"))
    #expect(shape.last == "footnote")
  }

  @Test("verifying the address: the code form, sending it again, the way back")
  func verifyFirst() throws {
    let state = SignInState(
      .verifyFirst(VerifyFirstPage(email: Self.email, reason: .signUp)))

    #expect(Self.shape(state, try Self.flow()) == ["code button", "button", "links"])
  }

  @Test("a reset by code: the new password form, sending the code again, the way back")
  func resetPasswordCode() throws {
    let state = SignInState(.resetPasswordCode(ResetPasswordCodePage(email: Self.email)))

    #expect(
      Self.shape(state, try Self.flow()) == ["code field field button", "button", "links"])
  }

  @Test("asking for a reset, and a reset link: the form, then the way back")
  func resetForms() throws {
    let flow = try Self.flow()

    #expect(Self.shape(SignInState(.forgotPassword), flow) == ["field button", "links"])
    #expect(
      Self.shape(SignInState(.resetPassword(ResetPasswordPage(token: "t"))), flow) == [
        "field field button", "links",
      ])
  }

  @Test("a second factor is one part: the factor's panel and the other factors")
  func challengeOnePart() throws {
    let state = SignInState(
      .mfaChallenge(
        MfaChallengePage(challengeToken: "c", factors: [.totp, .recoveryCode], active: .totp)))

    #expect(Self.shape(state, try Self.flow()).count == 1)
  }

  @Test("the profile owed: the answers, then who is signed in apart from them")
  func finishProfile() throws {
    let hold = ProfileHold(
      completionToken: "p",
      fields: try FormFixtures.config().signupFields.filter { $0.required },
      expiresAt: "2030-01-01T00:00:00Z", identity: Self.identity, recoveryCodes: nil)
    let shape = Self.shape(
      SignInState(.finishProfile(FinishProfilePage(hold: hold, verify: false))), try Self.flow())

    #expect(shape.count == 2)
    #expect(shape.last == "who")
  }

  @Test("the Cancel control the app asked for is a part of its own, after the screen's")
  func cancelPart() throws {
    let state = SignInState(.forgotPassword)

    #expect(
      Self.shape(state, try Self.flow(), cancel: true) == ["field button", "links", "links"])
  }

  @Test("a failed load: the sentence, then the part that holds Try again")
  func loadFailed() {
    let failure = LoadFailure(
      error: .unreachable(url: URL(fileURLWithPath: "/"), reason: "offline"), message: "m",
      retry: "r", cancel: "c")

    #expect(failure.content(showsCancel: false).sections.map(\.count) == [1, 1])
  }
}
