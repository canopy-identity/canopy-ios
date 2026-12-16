import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// What each screen draws, state by state: every test builds one state from the recorded
/// configuration, with stand-in words that answer `T(key)` for each key (`R(code)` for each
/// refusal), and reads the `ScreenContent` the describers make of it.
/// What `standInText` answers for `key`, with `values` filled in.
private func said(_ key: WordingKey, _ values: String...) -> String {
  ([FormFixtures.said(key)] + values).joined(separator: " ")
}

@Suite("Sign-in screens")
struct SignInScreensTests {
  private static let email = "ada@example.test"
  private static let identity = DirectIdentity(
    id: "00000000-0000-4000-8000-000000000001", email: email, firstName: "Ada",
    lastName: "Lovelace")

  // MARK: - Building a state

  /// A configuration offering what the arguments name, and `change` on top.
  private static func flow(
    password: Bool = true, code: Bool = false, passkey: Bool = false, sso: Bool = false,
    providers: [[String: Any]] = [], signup: Bool = true, returnURL: Bool = true,
    passkeysOnDevice: Bool = true, fields: [[String: Any]]? = nil,
    _ change: (inout [String: Any]) -> Void = { _ in }
  ) throws -> SignInFlow {
    let config = try FormFixtures.config { config in
      config["password_login_enabled"] = password
      config["email_otp_login_enabled"] = code
      config["passkey_login_enabled"] = passkey
      config["native_passkeys_available"] = passkey
      config["sso_login_enabled"] = sso
      config["social_providers"] = providers
      config["allow_self_signup"] = signup

      if let fields {
        config["signup_fields"] = fields
      }

      change(&config)
    }

    return SignInFlow(
      config: config, words: Words(try FormFixtures.standInText()),
      platform: FormPlatform(passkeys: passkeysOnDevice, webAuthn: true), hasReturnURL: returnURL)
  }

  private static func provider(_ slug: String, _ kind: String, _ name: String) -> [String: Any] {
    ["slug": slug, "kind": kind, "display_name": name]
  }

  private static var google: [String: Any] { provider("google", "google", "Google") }

  private static func draw(
    _ state: SignInState, _ flow: SignInFlow, fields: FormFields = FormFields(),
    activity: FormAction? = nil, cancel: Bool = false
  ) throws -> ScreenContent {
    Screens(
      flow: flow, fields: fields, activity: activity.map { Activity(action: $0) },
      showsCancel: cancel
    ).describe(state.inCatalog())
  }

  private static func login(_ page: LoginPage, alert: FormMessage? = nil) -> SignInState {
    SignInState(.login(page), alert: alert)
  }

  private static func refused(_ code: String, status: Int = 400, retryAfter: Double? = nil)
    -> CanopyError
  {
    .refused(
      code: code, description: nil, status: status, retryAfterSeconds: retryAfter, details: nil)
  }

  private static let offline = CanopyError.unreachable(
    url: URL(fileURLWithPath: "/v1/identity/auth/login"), reason: "offline")

  private static func problems(_ list: [[String: Any]]) throws -> [SignupFieldProblem] {
    try JSONDecoder().decode(
      [SignupFieldProblem].self, from: JSONSerialization.data(withJSONObject: list))
  }

  // MARK: - Reading what is drawn

  /// Every block, the ones inside a disclosure and both halves of a pair included.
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
    all(content.blocks).flatMap { block -> [ButtonBlock] in
      switch block {
      case .button(let button):
        return [button]
      case .providers(let group):
        return group.buttons
      default:
        return []
      }
    }
  }

  private static func button(_ content: ScreenContent, _ action: FormAction) throws -> ButtonBlock {
    try #require(buttons(content).first { $0.action == action })
  }

  private static func providerButtons(_ content: ScreenContent) -> [ButtonBlock] {
    content.blocks.flatMap { block -> [ButtonBlock] in
      if case .providers(let group) = block {
        return group.buttons
      }

      return []
    }
  }

  private static func links(_ content: ScreenContent) -> [LinkBlock] {
    all(content.blocks).flatMap { block -> [LinkBlock] in
      switch block {
      case .links(let links):
        return links
      case .footnote(let footnote):
        return [footnote.link]
      default:
        return []
      }
    }
  }

  private static func actions(_ content: ScreenContent) -> [FormAction] {
    links(content).map(\.action)
  }

  private static func signupFields(_ content: ScreenContent) -> [SignupFieldBlock] {
    all(content.blocks).compactMap {
      if case .signupField(let field) = $0 {
        return field
      }

      return nil
    }
  }

  private static func dividers(_ content: ScreenContent) -> Int {
    content.blocks.filter {
      if case .divider = $0 {
        return true
      }

      return false
    }.count
  }

  // MARK: - Sign-in screen

  @Test("one social button: the provider by name, its mark, then a divider before the form")
  func oneSocialButton() throws {
    let flow = try Self.flow(providers: [Self.google])
    let content = try Self.draw(flow.opening(.signIn), flow)
    let buttons = Self.providerButtons(content)

    #expect(
      buttons.map(\.label) == [said(.loginContinueWithProvider, "Google")])
    #expect(buttons.first?.mark == .google)
    #expect(buttons.first?.action == .signInWithProvider("google"))
    #expect(buttons.first?.style == .social)
    #expect(content.blocks.first.map { if case .providers = $0 { true } else { false } } == true)
    #expect(content.blocks.dropFirst().first == .divider(said(.loginOr)))
  }

  @Test("several social buttons: in the Environment's order, each with its own mark")
  func severalSocialButtons() throws {
    let flow = try Self.flow(providers: [
      Self.provider("github", "github", "GitHub"), Self.google,
      Self.provider("apple", "apple", "Apple"),
      Self.provider("microsoft", "microsoft", "Microsoft"),
    ])
    let buttons = Self.providerButtons(try Self.draw(flow.opening(.signIn), flow))

    #expect(buttons.map(\.mark) == [.github, .google, .apple, .microsoft])
    #expect(
      buttons.map(\.action) == [
        .signInWithProvider("github"), .signInWithProvider("google"),
        .signInWithProvider("apple"), .signInWithProvider("microsoft"),
      ])
  }

  @Test("a custom provider: its own name and the generic mark")
  func customProvider() throws {
    let flow = try Self.flow(providers: [Self.provider("acme", "oidc", "Acme ID")])
    let button = try #require(
      Self.providerButtons(try Self.draw(flow.opening(.signIn), flow)).first)

    #expect(button.label == said(.loginContinueWithProvider, "Acme ID"))
    #expect(button.mark == .generic)
    #expect(button.action == .signInWithProvider("acme"))
  }

  @Test("no social buttons without the app's return address")
  func noSocialWithoutReturnAddress() throws {
    let flow = try Self.flow(providers: [Self.google], returnURL: false)

    #expect(Self.providerButtons(try Self.draw(flow.opening(.signIn), flow)).isEmpty)
  }

  @Test("social sign-in refused: the refusal in the alert, the buttons still offered")
  func socialRefused() throws {
    let flow = try Self.flow(providers: [Self.google])
    var state = flow.opening(.signIn)

    state.alert = flow.refusal(Self.refused("social.provider_unavailable"))

    let content = try Self.draw(state, flow)

    #expect(content.alert == FormMessage(tone: .error, text: "R(social.provider_unavailable)"))
    #expect(Self.providerButtons(content).count == 1)
  }

  @Test("social sign-in cancelled: back on the screen with no message")
  func socialCancelled() throws {
    let flow = try Self.flow(providers: [Self.google])
    let content = try Self.draw(flow.opening(.signIn), flow)

    #expect(content.alert == nil)
    #expect(Self.providerButtons(content).allSatisfy { !$0.busy && !$0.disabled })
  }

  @Test("the passkey button: first among the buttons, with the passkey mark")
  func passkeyButton() throws {
    let flow = try Self.flow(passkey: true, providers: [Self.google])
    let buttons = Self.providerButtons(try Self.draw(flow.opening(.signIn), flow))

    #expect(buttons.map(\.action) == [.signInWithPasskey, .signInWithProvider("google")])
    #expect(buttons.first?.label == said(.loginSignInWithPasskey))
    #expect(buttons.first?.mark == .passkey)
  }

  @Test("no passkey button where the device cannot use one")
  func noPasskeyButton() throws {
    let flow = try Self.flow(passkey: true, passkeysOnDevice: false)
    let content = try Self.draw(flow.opening(.signIn), flow)

    #expect(Self.providerButtons(content).isEmpty)
    #expect(Self.dividers(content) == 0)
  }

  @Test("the sign-up link, where the Environment lets people sign up")
  func signUpLink() throws {
    let flow = try Self.flow(signup: true)
    let content = try Self.draw(flow.opening(.signIn), flow)
    let footnote = content.blocks.compactMap { block -> FootnoteBlock? in
      if case .footnote(let footnote) = block {
        return footnote
      }

      return nil
    }

    #expect(footnote.map(\.text) == [said(.loginNoAccount)])
    #expect(footnote.map(\.link.action) == [.openSignUp])
  }

  @Test("no sign-up link where the Environment does not let people sign up")
  func noSignUpLink() throws {
    let flow = try Self.flow(signup: false)

    #expect(!Self.actions(try Self.draw(flow.opening(.signIn), flow)).contains(.openSignUp))
  }

  @Test("only social offered: the providers view, the buttons and no form")
  func onlySocial() throws {
    let flow = try Self.flow(password: false, providers: [Self.google])
    let state = flow.opening(.signIn)
    let content = try Self.draw(state, flow)

    #expect(state == Self.login(LoginPage(view: .providers)))
    #expect(Self.fields(content).isEmpty)
    #expect(Self.providerButtons(content).count == 1)
    #expect(Self.dividers(content) == 0)
    #expect(content.focus == nil)
  }

  @Test("only single sign-on offered: the work email and Continue, with no other way to name")
  func onlySso() throws {
    let flow = try Self.flow(password: false, sso: true)
    let state = flow.opening(.signIn)
    let content = try Self.draw(state, flow)

    #expect(state == Self.login(LoginPage(view: .sso)))
    #expect(try Self.field(content, .email).label == said(.loginWorkEmailLabel))
    #expect(try Self.button(content, .continueWithSso).label == said(.loginContinueWithSso))
    #expect(!Self.actions(content).contains(.openSignIn))
    #expect(Self.providerButtons(content).isEmpty)
  }

  @Test("organization narrowing: the ways it rules out are hidden")
  func narrowingHidesOtherWays() throws {
    let flow = try Self.flow(code: true, sso: true, providers: [Self.google])
    let screens = Screens(flow: flow, fields: FormFields(email: Self.email))
    let outcome = try #require(
      screens.applyAllowedMethods(
        try FormFixtures.route(["sso_available": false, "allowed_methods": ["password"]]),
        email: Self.email, on: flow.opening(.signIn)))
    let content = try Self.draw(outcome.state, flow)

    #expect(outcome.redrawn == false)
    #expect(content.alert == nil)
    #expect(Self.providerButtons(content).isEmpty)
    #expect(Self.actions(content).contains(.showLogin(.sso)))
    #expect(!Self.actions(content).contains(.showLogin(.code)))
    #expect(!Self.actions(content).contains(.useDifferentEmail))
    #expect(try Self.button(content, .signInWithPassword).isMain)
  }

  @Test("organization narrowing: the way on screen ruled out says so and offers a different email")
  func narrowingRulesOutShownWay() throws {
    let flow = try Self.flow(code: true)
    let screens = Screens(flow: flow, fields: FormFields(email: Self.email))
    let outcome = try #require(
      screens.applyAllowedMethods(
        try FormFixtures.route(["sso_available": false, "allowed_methods": ["email_otp"]]),
        email: Self.email, on: flow.opening(.signIn)))
    let content = try Self.draw(outcome.state, flow)

    #expect(
      content.alert
        == FormMessage(
          tone: .error,
          text: said(.refusalsMethodNotAllowedUse, said(.loginWaysEmailOtp))))
    #expect(Self.fields(content).isEmpty)
    #expect(Self.actions(content) == [.showLogin(.code), .useDifferentEmail, .openSignUp])
  }

  @Test("organization narrowing: Use a different email brings every way back")
  func narrowingUndoneByDifferentEmail() throws {
    let flow = try Self.flow(code: true, providers: [Self.google])
    let content = try Self.draw(flow.opening(.signIn), flow)

    // `useDifferentEmail` opens the opening screen anew, with no narrowing.
    #expect(Self.providerButtons(content).count == 1)
    #expect(Self.actions(content).contains(.showLogin(.code)))
    #expect(try Self.button(content, .signInWithPassword).isMain)
  }

  @Test("organization narrowing: single sign-on only opens its view with the email filled")
  func narrowingSsoOnly() throws {
    let flow = try Self.flow(code: true, sso: true)
    let screens = Screens(flow: flow, fields: FormFields(email: Self.email))
    let outcome = try #require(
      screens.applyAllowedMethods(
        try FormFixtures.route([
          "sso_available": true, "connection_id": "00000000-0000-4000-8000-0000000000aa",
          "type": "oidc", "allowed_methods": ["sso"],
        ]), email: Self.email, on: flow.opening(.signIn)))
    let content = try Self.draw(outcome.state, flow)

    #expect(outcome.state == Self.login(LoginPage(view: .sso, ssoEmail: Self.email)))
    #expect(outcome.email == Self.email)
    #expect(outcome.redrawn)
    #expect(try Self.field(content, .email).note == said(.loginSsoRequiredHint))
    #expect(Self.actions(content).contains(.useDifferentEmail))
    #expect(!Self.actions(content).contains(.openSignIn))
  }

  @Test("too many attempts: the title and the minutes to wait")
  func signInTooManyAttempts() throws {
    let flow = try Self.flow()
    let state = flow.loginRefused(
      Self.refused("request.rate_limited", status: 429, retryAfter: 900), email: Self.email,
      view: .password)

    #expect(
      try Self.draw(state, flow).alert
        == FormMessage(
          tone: .error, text: said(.errorsTooManyAttemptsBody, "15"),
          title: said(.errorsTooManyAttemptsTitle)))
  }

  @Test("sign-in unavailable: the sentence and nothing to press")
  func signInUnavailable() throws {
    let flow = try Self.flow(password: false, sso: true, returnURL: false)
    let content = try Self.draw(flow.opening(.signIn), flow)

    #expect(content.alert == FormMessage(tone: .error, text: said(.loginUnavailable)))
    #expect(content.blocks.isEmpty)
  }

  // MARK: - Password view

  @Test("password view, empty: the email takes focus, the password can be shown")
  func passwordEmpty() throws {
    let flow = try Self.flow()
    let content = try Self.draw(flow.opening(.signIn), flow)
    let email = try Self.field(content, .email)
    let password = try Self.field(content, .password)

    #expect(content.heading == said(.loginSignInHeading))
    #expect(content.subtitle == said(.loginSignInSubtitle))
    #expect(content.focus == .field(.email))
    #expect(email.role == .username)
    #expect(email.submit == .signInWithPassword)
    #expect(password.role == .currentPassword)
    #expect(password.reveal == RevealControl(show: said(.shellShow), hide: said(.shellHide)))
    #expect(try Self.button(content, .signInWithPassword).label == said(.loginSignInButton))
  }

  @Test("password view, typed: the password takes focus")
  func passwordTyped() throws {
    let flow = try Self.flow()
    let content = try Self.draw(
      flow.opening(.signIn), flow, fields: FormFields(email: Self.email, password: "secret"))

    #expect(content.focus == .field(.password))
  }

  @Test("password view, signing in: the button busy, every control still")
  func passwordSigningIn() throws {
    let flow = try Self.flow(code: true)
    let content = try Self.draw(flow.opening(.signIn), flow, activity: .signInWithPassword)
    let button = try Self.button(content, .signInWithPassword)

    #expect(button.busy)
    #expect(button.busyLabel == nil)
    #expect(button.disabled)
    #expect(Self.fields(content).allSatisfy { $0.disabled })
  }

  @Test("password view, wrong credentials: the refusal in the alert, on the same view")
  func passwordWrongCredentials() throws {
    let flow = try Self.flow()
    let state = flow.loginRefused(
      Self.refused("auth.invalid_credentials", status: 401), email: Self.email, view: .password)
    let content = try Self.draw(state, flow)

    #expect(content.alert == FormMessage(tone: .error, text: "R(auth.invalid_credentials)"))
    #expect(try Self.field(content, .password).role == .currentPassword)
  }

  @Test("password view, email refused as not valid: the generic sentence")
  func passwordEmailNotValid() throws {
    let flow = try Self.flow()
    let state = flow.loginRefused(
      Self.refused("request.validation_failed"), email: "not-an-address", view: .password)

    #expect(
      try Self.draw(state, flow).alert
        == FormMessage(tone: .error, text: said(.commonGenericError)))
  }

  @Test("password view, too many attempts")
  func passwordTooManyAttempts() throws {
    let flow = try Self.flow()
    let state = flow.loginRefused(
      Self.refused("request.rate_limited", status: 429, retryAfter: 60), email: Self.email,
      view: .password)

    #expect(try Self.draw(state, flow).alert?.title == said(.errorsTooManyAttemptsTitle))
    #expect(try Self.draw(state, flow).alert?.text == said(.errorsTooManyAttemptsBody, "1"))
  }

  @Test("password view, account turned off")
  func passwordAccountTurnedOff() throws {
    let flow = try Self.flow()
    let state = flow.loginRefused(
      Self.refused("auth.account_deactivated", status: 401), email: Self.email, view: .password)

    #expect(
      try Self.draw(state, flow).alert
        == FormMessage(tone: .error, text: "R(auth.account_deactivated)"))
  }

  @Test("password view, this way in not allowed")
  func passwordWayNotAllowed() throws {
    let flow = try Self.flow()
    let state = flow.loginRefused(
      Self.refused("auth.password_login_disabled", status: 403), email: Self.email,
      view: .password)

    #expect(
      try Self.draw(state, flow).alert
        == FormMessage(tone: .error, text: "R(auth.password_login_disabled)"))
  }

  @Test("password view, Forgot password: a link under the password field")
  func passwordForgot() throws {
    let flow = try Self.flow()
    let under = try Self.field(try Self.draw(flow.opening(.signIn), flow), .password).under

    #expect(under?.label == said(.loginForgotPassword))
    #expect(under?.action == .showForgotPassword)
  }

  // MARK: - Emailed code

  private static let codeSent = login(LoginPage(view: .code, otpSent: true))

  @Test("emailed code, sent: the address read-only, the code, and a way to send it again")
  func codeSentScreen() throws {
    let flow = try Self.flow(password: false, code: true)
    let content = try Self.draw(Self.codeSent, flow)

    #expect(content.alert == FormMessage(tone: .success, text: said(.loginCodeSent)))
    #expect(try Self.field(content, .email).readOnly)
    #expect(try Self.field(content, .code).hint == said(.loginSignInCodeHint))
    #expect(content.focus == .field(.code))
    #expect(try Self.button(content, .submitCode).label == said(.loginVerifyAndSignIn))
    #expect(try Self.button(content, .resendCode).style == .secondary)
    #expect(Self.actions(content) == [.changeEmailForCode])
  }

  @Test("emailed code, asking for it: the address and Email me a code")
  func codeAsk() throws {
    let flow = try Self.flow(password: false, code: true)
    let content = try Self.draw(flow.opening(.signIn), flow)

    #expect(try Self.field(content, .email).submit == .requestCode)
    #expect(try Self.button(content, .requestCode).label == said(.loginEmailMeACode))
    #expect(content.focus == .field(.email))
  }

  @Test("emailed code, typed: the code submits, nothing busy")
  func codeTyped() throws {
    let flow = try Self.flow(password: false, code: true)
    let content = try Self.draw(
      Self.codeSent, flow, fields: FormFields(email: Self.email, code: "123456"))

    #expect(try Self.field(content, .code).submit == .submitCode)
    #expect(Self.buttons(content).allSatisfy { !$0.busy && !$0.disabled })
  }

  @Test("emailed code, signing in: Verify and sign in busy")
  func codeSigningIn() throws {
    let flow = try Self.flow(password: false, code: true)
    let content = try Self.draw(Self.codeSent, flow, activity: .submitCode)

    #expect(try Self.button(content, .submitCode).busy)
    #expect(try Self.button(content, .resendCode).disabled)
    #expect(try Self.field(content, .code).disabled)
  }

  @Test("emailed code, refused: the refusal replaces the sent message, the code stays")
  func codeRefused() throws {
    let flow = try Self.flow(password: false, code: true)
    let content = try Self.draw(
      Self.login(
        LoginPage(view: .code, otpSent: true),
        alert: flow.refusal(Self.refused("auth.email_otp_login_invalid", status: 401))), flow)

    #expect(content.alert == FormMessage(tone: .error, text: "R(auth.email_otp_login_invalid)"))
    #expect(try Self.field(content, .code).role == .oneTimeCode)
  }

  @Test("emailed code, sent again: Resend code busy, then the sent message again")
  func codeSentAgain() throws {
    let flow = try Self.flow(password: false, code: true)

    #expect(
      try Self.button(try Self.draw(Self.codeSent, flow, activity: .resendCode), .resendCode).busy)
    #expect(
      try Self.draw(Self.codeSent, flow).alert
        == FormMessage(tone: .success, text: said(.loginCodeSent)))
  }

  @Test("emailed code, too many attempts")
  func codeTooManyAttempts() throws {
    let flow = try Self.flow(password: false, code: true)
    let state = flow.loginRefused(
      Self.refused("request.rate_limited", status: 429, retryAfter: 120), email: Self.email,
      view: .code)

    #expect(try Self.draw(state, flow).alert?.text == said(.errorsTooManyAttemptsBody, "2"))
  }

  @Test("emailed code, the one-time-code role: digits, filled from the message, six long")
  func codeRole() throws {
    let flow = try Self.flow(password: false, code: true)
    let code = try Self.field(try Self.draw(Self.codeSent, flow), .code)

    #expect(code.role == .oneTimeCode)
    #expect(code.role.contentType == .oneTimeCode)
    #expect(code.role.keyboard == .numberPad)
    #expect(code.role.autocorrects == false)
    #expect(code.maxLength == 6)
  }

  // MARK: - Single sign-on

  @Test("single sign-on, work email: the field, Continue and the way back")
  func ssoWorkEmail() throws {
    let flow = try Self.flow(sso: true)
    let content = try Self.draw(Self.login(LoginPage(view: .sso)), flow)
    let email = try Self.field(content, .email)

    #expect(email.label == said(.loginWorkEmailLabel))
    #expect(email.placeholder == said(.loginWorkEmailPlaceholder))
    #expect(email.submit == .continueWithSso)
    #expect(Self.actions(content) == [.openSignIn])
    #expect(content.focus == .field(.email))
  }

  @Test("single sign-on, checking: Continue says it is checking the email")
  func ssoChecking() throws {
    let flow = try Self.flow(sso: true)
    let button = try Self.button(
      try Self.draw(Self.login(LoginPage(view: .sso)), flow, activity: .continueWithSso),
      .continueWithSso)

    #expect(button.busy)
    #expect(button.busyLabel == said(.loginCheckingEmail))
  }

  @Test("single sign-on, no sign-in found: said beside the field")
  func ssoNotFound() throws {
    let flow = try Self.flow(sso: true)
    let email = try Self.field(
      try Self.draw(Self.login(LoginPage(view: .sso, ssoNotFound: true)), flow), .email)

    #expect(email.error == said(.loginSsoNotSetUp))
    #expect(email.accessibilityHint == said(.loginSsoNotSetUp))
  }

  @Test("single sign-on, required: the email filled, the reason under it, a different email")
  func ssoRequired() throws {
    let flow = try Self.flow(sso: true)
    let state = flow.loginRefused(
      Self.refused("organization.sso_required", status: 403), email: Self.email, view: .password)
    let content = try Self.draw(state, flow)

    #expect(state == Self.login(LoginPage(view: .sso, ssoEmail: Self.email)))
    #expect(try Self.field(content, .email).note == said(.loginSsoRequiredHint))
    #expect(Self.actions(content) == [.useDifferentEmail])
  }

  @Test("single sign-on, required and not found: the required sentence as the error")
  func ssoRequiredNotFound() throws {
    let flow = try Self.flow(sso: true)
    let email = try Self.field(
      try Self.draw(
        Self.login(LoginPage(view: .sso, ssoEmail: Self.email, ssoNotFound: true)), flow), .email)

    #expect(email.error == said(.loginSsoRequiredUnavailable))
    #expect(email.note == nil)
  }

  @Test("single sign-on, focus: Work email only while it is empty or refused, else Continue")
  func ssoFocus() throws {
    let flow = try Self.flow(sso: true)
    let filled = FormFields(email: Self.email)

    #expect(
      try Self.draw(Self.login(LoginPage(view: .sso, ssoEmail: Self.email)), flow, fields: filled)
        .focus == .button(.continueWithSso))
    #expect(
      try Self.draw(Self.login(LoginPage(view: .sso, ssoNotFound: true)), flow, fields: filled)
        .focus == .field(.email))
    #expect(
      try Self.draw(Self.login(LoginPage(view: .sso, ssoRecoveryOpen: true)), flow, fields: filled)
        .focus == .field(.code))
  }

  @Test("single sign-on, recovery code: the disclosure open on the code")
  func ssoRecovery() throws {
    let flow = try Self.flow(sso: true)
    let content = try Self.draw(Self.login(LoginPage(view: .sso, ssoRecoveryOpen: true)), flow)
    let disclosure = try #require(
      content.blocks.compactMap { block -> DisclosureBlock? in
        if case .disclosure(let disclosure) = block {
          return disclosure
        }

        return nil
      }.first)

    #expect(disclosure.isOpen)
    #expect(disclosure.title == said(.loginSsoRecoveryToggle))
    #expect(content.focus == .field(.code))
    #expect(try Self.field(content, .code).role == .recoveryCode)
  }

  // MARK: - Providers view

  @Test("providers view: the buttons, the way to sign up, and nothing to type")
  func providersView() throws {
    let flow = try Self.flow(
      password: false, passkey: true,
      providers: [Self.google, Self.provider("acme", "oidc", "Acme")])
    let content = try Self.draw(Self.login(LoginPage(view: .providers)), flow)

    #expect(
      Self.providerButtons(content).map(\.action) == [
        .signInWithPasskey, .signInWithProvider("google"), .signInWithProvider("acme"),
      ])
    #expect(Self.fields(content).isEmpty)
    #expect(Self.actions(content) == [.openSignUp])
    #expect(Self.dividers(content) == 0)
  }

  // MARK: - Passkey

  @Test("passkey, busy: its button busy, every other button still")
  func passkeyBusy() throws {
    let flow = try Self.flow(passkey: true, providers: [Self.google])
    let content = try Self.draw(flow.opening(.signIn), flow, activity: .signInWithPasskey)

    #expect(try Self.button(content, .signInWithPasskey).busy)
    #expect(Self.buttons(content).allSatisfy { $0.disabled })
    #expect(Self.buttons(content).filter(\.busy).count == 1)
  }

  @Test("passkey, refused or cancelled: the passkey sentence, on the opening view")
  func passkeyRefused() throws {
    let flow = try Self.flow(passkey: true)

    for code in ["passkey_cancelled", "auth.invalid_credentials"] {
      let state = flow.passkeyRefused(Self.refused(code))

      #expect(state.page == .login(LoginPage(view: .password)))
      #expect(
        try Self.draw(state, flow).alert
          == FormMessage(tone: .error, text: said(.refusalsPasskeyFailed)))
    }
  }

  // MARK: - Sign up

  private static var builtIns: [[String: Any]] {
    [
      ["key": "email", "type": "built_in", "required": true],
      ["key": "password", "type": "built_in", "required": true],
    ]
  }

  private static func own(
    _ key: String, _ type: String, required: Bool = false, _ more: [String: Any] = [:]
  ) -> [String: Any] {
    [
      "key": key, "type": type, "required": required, "label": key.capitalized,
      "person_can_see": true,
    ]
    .merging(more) { $1 }
  }

  private static var everyKind: [[String: Any]] {
    [
      ["key": "first_name", "type": "built_in", "required": true],
      ["key": "last_name", "type": "built_in", "required": false],
      ["key": "email", "type": "built_in", "required": true],
      own(
        "company", "short_text", required: true, ["max_length": 80, "help_text": "Where you work"]),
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

  private static let register = SignInState(.register(RegisterPage()))

  @Test("sign up, no fields of the Environment's own: email and password only")
  func signUpNoOwnFields() throws {
    let flow = try Self.flow(fields: Self.builtIns)
    let content = try Self.draw(Self.register, flow)

    #expect(content.heading == said(.registerHeading))
    #expect(Self.fields(content).map(\.key) == [.email, .password])
    #expect(Self.signupFields(content).isEmpty)
    #expect(try Self.field(content, .password).role == .newPassword)
    #expect(
      try Self.field(content, .password).note == said(.registerPolicyHint, "8", "64"))
    #expect(content.focus == .field(.email))
    #expect(try Self.button(content, .submitSignUp).label == said(.registerCreateAccountButton))
    #expect(Self.actions(content) == [.openSignIn])
  }

  @Test("sign up, a few fields: in the customer's order, the names side by side")
  func signUpFewFields() throws {
    let flow = try Self.flow(
      fields: [
        ["key": "first_name", "type": "built_in", "required": true],
        ["key": "last_name", "type": "built_in", "required": true],
      ] + Self.builtIns)
    let content = try Self.draw(Self.register, flow)

    guard case .pair(let first, let last) = content.blocks.first else {
      Issue.record("the names are not side by side: \(content.blocks)")

      return
    }

    #expect(first.key == .firstName)
    #expect(first.role == .givenName)
    #expect(first.label == said(.registerFirstNameLabel))
    #expect(last.key == .lastName)
    #expect(last.role == .familyName)
    #expect(content.focus == .field(.firstName))
  }

  @Test("sign up, many fields: every kind of control, in the customer's order")
  func signUpManyFields() throws {
    let flow = try Self.flow(fields: Self.everyKind)
    let content = try Self.draw(Self.register, flow)
    let order = Self.all(content.blocks).compactMap { block -> FieldKey? in
      switch block {
      case .field(let field):
        return field.key
      case .signupField(let field):
        return field.key
      default:
        return nil
      }
    }

    #expect(
      order == [
        .firstName, .lastName, .email, .profile("company"), .password, .profile("about"),
        .profile("team"), .profile("seats"), .profile("terms"),
      ])
  }

  @Test("sign up, a field the person cannot see is not drawn")
  func signUpHiddenField() throws {
    let flow = try Self.flow(
      fields: Self.builtIns + [Self.own("ref", "short_text", ["person_can_see": false])])

    #expect(Self.signupFields(try Self.draw(Self.register, flow)).isEmpty)
  }

  @Test("sign up, short text: the label, the help text and the character count")
  func signUpShortText() throws {
    let flow = try Self.flow(fields: Self.everyKind)
    let company = try #require(
      Self.signupFields(try Self.draw(Self.register, flow)).first { $0.key == .profile("company") })

    #expect(company.control == .text)
    #expect(company.role == .text)
    #expect(company.label == "Company")
    #expect(company.hint == "Where you work")
    #expect(company.count == CharacterCount(max: 80, limit: said(.fieldsLimit, "80")))
    #expect(company.accessibilityHint == "Where you work")
  }

  @Test("sign up, long text: several lines and the character count")
  func signUpLongText() throws {
    let flow = try Self.flow(fields: Self.everyKind)
    let about = try #require(
      Self.signupFields(try Self.draw(Self.register, flow)).first { $0.key == .profile("about") })

    #expect(about.control == .longText)
    #expect(about.role == .longText)
    #expect(about.count?.max == 500)
  }

  @Test("sign up, dropdown: its choices and the placeholder")
  func signUpDropdown() throws {
    let flow = try Self.flow(fields: Self.everyKind)
    let team = try #require(
      Self.signupFields(try Self.draw(Self.register, flow)).first { $0.key == .profile("team") })

    #expect(
      team.control
        == .dropdown(
          choices: [
            ChoiceOption(value: "eng", label: "Engineering"),
            ChoiceOption(value: "ops", label: "Operations"),
          ], placeholder: said(.fieldsChoose)))
    #expect(team.role == .choice)
  }

  @Test("sign up, dropdown: the choices in the form's language where the text words them")
  func signUpDropdownLocalized() throws {
    let config = try FormFixtures.config {
      $0["password_login_enabled"] = true
      $0["allow_self_signup"] = true
      $0["signup_fields"] = Self.everyKind
    }
    let flow = SignInFlow(
      config: config,
      words: Words(
        try FormFixtures.standInText(adding: [
          "signupFields.team.label": "Équipe", "signupFields.team.choices.eng": "Ingénierie",
        ])),
      platform: FormPlatform(passkeys: false, webAuthn: true), hasReturnURL: true)
    let team = try #require(
      Self.signupFields(try Self.draw(Self.register, flow)).first { $0.key == .profile("team") })

    #expect(team.label == "Équipe")
    #expect(
      team.control
        == .dropdown(
          choices: [
            ChoiceOption(value: "eng", label: "Ingénierie"),
            ChoiceOption(value: "ops", label: "Operations"),
          ], placeholder: said(.fieldsChoose)))
  }

  @Test("sign up, checkbox: a box, named by its words without the link address")
  func signUpCheckbox() throws {
    let flow = try Self.flow(fields: Self.everyKind)
    let terms = try #require(
      Self.signupFields(try Self.draw(Self.register, flow)).first { $0.key == .profile("terms") })

    #expect(terms.control == .checkbox)
    #expect(terms.role == .check)
    #expect(terms.label == "I accept the [terms](https://example.test/terms)")
    #expect(terms.accessibilityLabel == "I accept the terms")
  }

  @Test("sign up, number: the range line under it")
  func signUpNumber() throws {
    let flow = try Self.flow(fields: Self.everyKind)
    let seats = try #require(
      Self.signupFields(try Self.draw(Self.register, flow)).first { $0.key == .profile("seats") })

    #expect(seats.control == .number)
    #expect(seats.role == .number)
    #expect(seats.role.keyboard == .decimalPad)
    #expect(seats.note == said(.fieldsRangeBetween, "1", "50"))
  }

  @Test("sign up, each control empty or filled: the screen is the same, the values stay typed")
  func signUpFilled() throws {
    let flow = try Self.flow(fields: Self.everyKind)
    let filled = FormFields(
      email: Self.email, password: "secret", firstName: "Ada", lastName: "Lovelace",
      profile: [
        "company": "Analytical", "about": "Notes", "team": "eng", "seats": "3", "terms": "true",
      ])

    #expect(
      try Self.draw(Self.register, flow, fields: filled).blocks
        == (try Self.draw(Self.register, flow)).blocks)
  }

  @Test("sign up, each control disabled while submitting, and Create account busy")
  func signUpSubmitting() throws {
    let flow = try Self.flow(fields: Self.everyKind)
    let content = try Self.draw(Self.register, flow, activity: .submitSignUp)

    #expect(Self.signupFields(content).allSatisfy { $0.disabled })
    #expect(Self.fields(content).allSatisfy { $0.disabled })
    #expect(try Self.button(content, .submitSignUp).busy)
  }

  @Test("sign up, required and optional: only an optional field says so")
  func signUpRequiredOptional() throws {
    let flow = try Self.flow(fields: Self.everyKind)
    let drawn = Self.signupFields(try Self.draw(Self.register, flow))
    let company = try #require(drawn.first { $0.key == .profile("company") })
    let about = try #require(drawn.first { $0.key == .profile("about") })
    let last = try #require(drawn.first { $0.key == .lastName })

    #expect(company.required)
    #expect(company.optional == nil)
    #expect(company.accessibilityLabel == "Company")
    #expect(!about.required)
    #expect(about.optional == said(.commonOptional))
    #expect(about.accessibilityLabel == "About, \(said(.commonOptional))")
    #expect(last.optional == said(.commonOptional))
  }

  @Test("sign up, one error: beside its field, which takes focus, and no list")
  func signUpOneError() throws {
    let flow = try Self.flow(fields: Self.everyKind)
    let state = SignInState(
      .register(
        RegisterPage(
          problems: try Self.problems([
            ["key": "company", "code": "required", "message": "Required"]
          ]))))
    let content = try Self.draw(state, flow)
    let company = try #require(
      Self.signupFields(content).first { $0.key == .profile("company") })

    #expect(company.error == said(.fieldsRequired))
    #expect(company.accessibilityHint == "\(said(.fieldsRequired)) Where you work")
    #expect(content.focus == .field(.profile("company")))
    #expect(!content.blocks.contains { if case .errorSummary = $0 { true } else { false } })
    #expect(content.alert == nil)
  }

  @Test("sign up, several errors: each beside its field, and the list first, which takes focus")
  func signUpSeveralErrors() throws {
    let flow = try Self.flow(fields: Self.everyKind)
    let state = SignInState(
      .register(
        RegisterPage(
          problems: try Self.problems([
            ["key": "first_name", "code": "required", "message": "Required"],
            ["key": "seats", "code": "too_high", "max": 50, "message": "Too high"],
            ["key": "terms", "code": "required", "message": "Required"],
            ["key": "team", "code": "not_a_choice", "message": "Not a choice"],
          ]))))
    let content = try Self.draw(state, flow)
    let drawn = Self.signupFields(content)
    let error = { (key: FieldKey) in drawn.first { $0.key == key }?.error }

    #expect(content.focus == .errorSummary)
    #expect(
      content.blocks.first
        == .errorSummary(
          ErrorSummaryBlock(
            title: said(.fieldsSummary),
            items: [
              .init(text: said(.registerFirstNameLabel), field: .firstName),
              .init(text: "Team", field: .profile("team")),
              .init(text: "Seats", field: .profile("seats")),
              .init(text: "I accept the terms", field: .profile("terms")),
            ])))
    #expect(error(.firstName) == said(.fieldsFirstNameRequired))
    #expect(error(.profile("seats")) == said(.fieldsNumberBetween, "1", "50"))
    #expect(error(.profile("terms")) == said(.fieldsRequiredCheck))
    #expect(error(.profile("team")) == said(.fieldsNotAChoice))
    // The range is what the error says, so the line under the number is not said twice.
    #expect(drawn.first { $0.key == .profile("seats") }?.note == nil)
  }

  @Test("sign up, an error for a field the form does not draw: the generic sentence")
  func signUpStrayError() throws {
    let flow = try Self.flow(fields: Self.builtIns)
    let state = SignInState(
      .register(
        RegisterPage(
          problems: try Self.problems([["key": "nickname", "code": "not_asked", "message": "No"]])))
    )

    #expect(
      try Self.draw(state, flow).alert
        == FormMessage(tone: .error, text: said(.commonGenericError)))
  }

  @Test("sign up, password too short")
  func signUpPasswordTooShort() throws {
    let flow = try Self.flow(fields: Self.builtIns)
    let state = SignInState(
      .register(RegisterPage()), alert: flow.refusal(Self.refused("auth.password_length")))

    #expect(
      try Self.draw(state, flow).alert == FormMessage(tone: .error, text: "R(auth.password_length)")
    )
  }

  @Test("sign up, password found in a breach")
  func signUpPasswordBreached() throws {
    let flow = try Self.flow(fields: Self.builtIns)
    let state = SignInState(
      .register(RegisterPage()), alert: flow.refusal(Self.refused("auth.password_breached")))

    #expect(
      try Self.draw(state, flow).alert
        == FormMessage(tone: .error, text: "R(auth.password_breached)"))
  }

  @Test("sign up unavailable: the sentence and the way back to signing in")
  func signUpUnavailable() throws {
    let flow = try Self.flow(signup: false)
    let state = flow.opening(.signUp)
    let content = try Self.draw(state, flow)

    #expect(state == SignInState(.register(RegisterPage(unavailable: true))))
    #expect(content.alert == FormMessage(tone: .error, text: said(.registerUnavailable)))
    #expect(Self.fields(content).isEmpty)
    #expect(Self.actions(content) == [.openSignIn])
  }

  @Test("sign up with social providers: their buttons above the fields")
  func signUpSocial() throws {
    let flow = try Self.flow(providers: [Self.google], fields: Self.builtIns)
    let content = try Self.draw(Self.register, flow)

    #expect(Self.providerButtons(content).map(\.action) == [.signInWithProvider("google")])
    #expect(content.blocks.dropFirst().first == .divider(said(.loginOr)))
  }

  // MARK: - Confirm the email

  private static let verifyFirst = SignInState(
    .verifyFirst(VerifyFirstPage(email: email, reason: .signUp)))

  @Test("confirm the email, code entry: the address in the subtitle and the code")
  func confirmCodeEntry() throws {
    let flow = try Self.flow()
    let content = try Self.draw(Self.verifyFirst, flow)

    #expect(content.heading == said(.formVerifySignUpHeading))
    #expect(content.subtitle == said(.formVerifyCodeBody, Self.email))
    #expect(try Self.field(content, .code).role == .oneTimeCode)
    #expect(content.focus == .field(.code))
    #expect(try Self.button(content, .verifyEmailCode).label == said(.formVerifyVerify))
    #expect(try Self.button(content, .resendVerificationCode).style == .secondary)
  }

  @Test("confirm the email, after signing in: its own heading")
  func confirmAfterSignIn() throws {
    let flow = try Self.flow()
    let state = SignInState(.verifyFirst(VerifyFirstPage(email: Self.email, reason: .signIn)))

    #expect(try Self.draw(state, flow).heading == said(.formVerifySignInHeading))
  }

  @Test("confirm the email, wrong code")
  func confirmWrongCode() throws {
    let flow = try Self.flow()
    var state = Self.verifyFirst

    state.alert = FormMessage(tone: .error, text: flow.words.get(.formVerifyCodeInvalid))

    #expect(
      try Self.draw(state, flow).alert
        == FormMessage(tone: .error, text: said(.formVerifyCodeInvalid)))
  }

  @Test("confirm the email, sent again")
  func confirmSentAgain() throws {
    let flow = try Self.flow()
    let sent = flow.words.get(.formVerifyCodeResent, ["email": .init(Self.email)])
    var state = Self.verifyFirst

    state.alert = FormMessage(tone: .success, text: "\(sent) \(flow.words.get(.deliveryTip))")

    #expect(
      try Self.draw(state, flow).alert?.text
        == "\(said(.formVerifyCodeResent, Self.email)) \(said(.deliveryTip))")
  }

  @Test("confirm the email, confirmed: signing in, with the success message")
  func confirmConfirmed() throws {
    let flow = try Self.flow()
    let state = SignInState(
      .login(LoginPage(view: flow.openingView())),
      alert: FormMessage(tone: .success, text: flow.words.get(.verifyEmailSuccess)))

    #expect(
      try Self.draw(state, flow).alert
        == FormMessage(tone: .success, text: said(.verifyEmailSuccess)))
  }

  @Test("confirm the email by link: a button to verify, then verified")
  func confirmByLink() throws {
    let flow = try Self.flow()
    let waiting = try Self.draw(SignInState(.verifyEmail(VerifyEmailPage(token: "t"))), flow)
    let verified = try Self.draw(
      SignInState(.verifyEmail(VerifyEmailPage(token: "t", outcome: .verified))), flow)

    #expect(waiting.focus == .button(.verifyEmailLink))
    #expect(try Self.button(waiting, .verifyEmailLink).label == said(.verifyEmailVerify))
    #expect(verified.heading == said(.verifyEmailSuccessTitle))
    #expect(Self.actions(verified) == [.openSignIn])
  }

  @Test("confirm the email by link, expired or replaced: a fresh link in one press")
  func confirmLinkExpired() throws {
    let flow = try Self.flow()

    for (outcome, title, icon) in [
      (VerifyEmailPage.Outcome.expired, WordingKey.verifyEmailRefusedExpiredTitle, FormIcon.clock),
      (.replaced, .verifyEmailRefusedReplacedTitle, .mail),
    ] {
      let content = try Self.draw(
        SignInState(.verifyEmail(VerifyEmailPage(token: "t", outcome: outcome))), flow)

      #expect(content.heading == said(title))
      #expect(content.mark == ScreenMark(icon: icon, tone: .quiet))
      #expect(
        try Self.button(content, .resendVerificationLink).label == said(.verifyEmailResendButton))
    }
  }

  @Test("confirm the email by link, not valid: only signing in")
  func confirmLinkInvalid() throws {
    let flow = try Self.flow()
    let content = try Self.draw(
      SignInState(.verifyEmail(VerifyEmailPage(token: "", outcome: .invalid))), flow)

    #expect(content.heading == said(.verifyEmailRefusedInvalidTitle))
    #expect(Self.buttons(content).isEmpty)
    #expect(Self.actions(content) == [.openSignIn])
  }

  // MARK: - Forgot password and reset

  private static func resetCode(_ change: (inout ResetPasswordCodePage) -> Void = { _ in })
    -> SignInState
  {
    var page = ResetPasswordCodePage(email: email)

    change(&page)

    return SignInState(.resetPasswordCode(page))
  }

  @Test("forgot password, asking for the email: the field and Send a code")
  func forgotAsk() throws {
    let flow = try Self.flow()
    let content = try Self.draw(SignInState(.forgotPassword), flow)

    #expect(content.heading == said(.forgotPasswordTitle))
    #expect(content.subtitle == said(.formResetSubtitle))
    #expect(try Self.field(content, .email).role == .email)
    #expect(try Self.button(content, .requestPasswordReset).label == said(.formResetSend))
    #expect(content.focus == .field(.email))
  }

  @Test("forgot password, sent: the code and the new password, for the address it went to")
  func forgotSent() throws {
    let flow = try Self.flow()
    let content = try Self.draw(Self.resetCode(), flow)

    #expect(content.subtitle == said(.formResetCodeBody, Self.email))
    #expect(try Self.field(content, .code).label == said(.formResetCodeLabel))
    #expect(Self.fields(content).map(\.key) == [.code, .password, .confirmPassword])
    #expect(
      try Self.field(content, .confirmPassword).note == said(.resetPasswordPolicyHint, "8", "64"))
    #expect(try Self.button(content, .resendPasswordResetCode).label == said(.formResetResend))
  }

  @Test("reset by code, new password empty or typed: the code takes focus, nothing refused")
  func resetCodeEmptyOrTyped() throws {
    let flow = try Self.flow()
    let empty = try Self.draw(Self.resetCode(), flow)
    let typed = try Self.draw(
      Self.resetCode(), flow,
      fields: FormFields(email: Self.email, password: "new-secret", code: "123456"))

    #expect(empty == typed)
    #expect(empty.focus == .field(.code))
    #expect(Self.fields(empty).allSatisfy { $0.error == nil })
    #expect(try Self.field(empty, .password).role == .newPassword)
  }

  @Test("reset by code, mismatch: said beside the second password, the first takes focus")
  func resetCodeMismatch() throws {
    let flow = try Self.flow()
    let content = try Self.draw(Self.resetCode { $0.errorField = .confirmPassword }, flow)

    #expect(try Self.field(content, .confirmPassword).error == said(.resetPasswordEnterSameTwice))
    #expect(content.focus == .field(.password))
  }

  @Test("reset by code, found in a breach: said beside the first password")
  func resetCodeBreached() throws {
    let flow = try Self.flow()
    var state = Self.resetCode { $0.errorField = .password }

    state.alert = flow.refusal(Self.refused("auth.password_breached"))

    let content = try Self.draw(state, flow)

    #expect(try Self.field(content, .password).error == said(.resetPasswordChooseDifferent))
    #expect(content.alert == FormMessage(tone: .error, text: "R(auth.password_breached)"))
    #expect(content.focus == .field(.password))
  }

  @Test("reset by code, saving: the button busy")
  func resetCodeSaving() throws {
    let flow = try Self.flow()
    let content = try Self.draw(Self.resetCode(), flow, activity: .resetPasswordWithCode)

    #expect(try Self.button(content, .resetPasswordWithCode).busy)
    #expect(Self.fields(content).allSatisfy { $0.disabled })
  }

  @Test("reset by code, updated: the success and the way to sign in")
  func resetCodeUpdated() throws {
    let flow = try Self.flow()
    let content = try Self.draw(Self.resetCode { $0.updated = true }, flow)

    #expect(content.heading == said(.resetPasswordSuccessTitle))
    #expect(content.alert == FormMessage(tone: .success, text: said(.resetPasswordSuccess)))
    #expect(Self.fields(content).isEmpty)
    #expect(Self.actions(content) == [.openSignIn])
  }

  @Test("reset by code, code not valid: said in the alert, the code takes focus")
  func resetCodeInvalid() throws {
    let flow = try Self.flow()
    var state = Self.resetCode { $0.errorField = .code }

    state.alert = FormMessage(tone: .error, text: flow.words.get(.formResetCodeInvalid))

    let content = try Self.draw(state, flow)

    #expect(content.alert == FormMessage(tone: .error, text: said(.formResetCodeInvalid)))
    #expect(content.focus == .field(.code))
  }

  @Test("reset by link: the new password twice")
  func resetLink() throws {
    let flow = try Self.flow()
    let content = try Self.draw(SignInState(.resetPassword(ResetPasswordPage(token: "t"))), flow)

    #expect(content.subtitle == said(.resetPasswordSubtitle))
    #expect(Self.fields(content).map(\.key) == [.password, .confirmPassword])
    #expect(content.focus == .field(.password))
  }

  @Test("reset link expired, used, replaced or not valid: why, and a new link")
  func resetLinkRefused() throws {
    let flow = try Self.flow()

    for (refusal, title, icon) in [
      (LinkRefusal.expired, WordingKey.resetPasswordRefusedExpiredTitle, FormIcon.clock),
      (.used, .resetPasswordRefusedUsedTitle, .lock),
      (.replaced, .resetPasswordRefusedReplacedTitle, .mail),
      (.invalid, .resetPasswordRefusedInvalidTitle, .lock),
    ] {
      let content = try Self.draw(
        SignInState(.resetPassword(ResetPasswordPage(token: "t", outcome: .refused(refusal)))),
        flow)

      #expect(content.heading == said(title))
      #expect(content.mark == ScreenMark(icon: icon, tone: .quiet))
      #expect(Self.actions(content) == [.showForgotPassword])
      #expect(Self.fields(content).isEmpty)
    }
  }

  // MARK: - Signed in, offline, failed load, cancel

  @Test("signed in: who, with the success mark")
  func signedIn() throws {
    let flow = try Self.flow()
    let content = try Self.draw(SignInState(.signedIn(identity: Self.identity)), flow)

    #expect(content.heading == said(.profileSignedInAs, Self.email))
    #expect(content.mark == ScreenMark(icon: .success, tone: .success))
    #expect(content.blocks.isEmpty)
  }

  @Test("no connection: the offline sentence in the alert, on any screen")
  func offline() throws {
    let flow = try Self.flow(code: true)
    let alert = flow.refusal(Self.offline)

    #expect(alert == FormMessage(tone: .error, text: said(.commonOffline)))

    for page in [
      SignInPage.login(LoginPage(view: .password)), .login(LoginPage(view: .code, otpSent: true)),
      .register(RegisterPage()), .forgotPassword,
      .verifyFirst(VerifyFirstPage(email: Self.email, reason: .signIn)),
      .resetPasswordCode(ResetPasswordCodePage(email: Self.email)),
      .resetPassword(ResetPasswordPage(token: "t")), .verifyEmail(VerifyEmailPage(token: "t")),
    ] {
      #expect(try Self.draw(SignInState(page, alert: alert), flow).alert == alert)
    }
  }

  @Test("the failed first load: one sentence, Try again, and Cancel when the app asked for it")
  func failedLoad() {
    let failure = LoadFailure(
      error: Self.offline, message: "Something went wrong.", retry: "Try again", cancel: "Cancel")
    let content = failure.content(showsCancel: true)

    #expect(content.blocks.first == .paragraph("Something went wrong."))
    #expect(
      content.blocks.last.map {
        if case .button(let button) = $0 {
          button.action == .retryLoad && button.label == "Try again"
        } else {
          false
        }
      } == true)
    #expect(content.cancel?.action == .cancel)
    #expect(failure.content(showsCancel: false).cancel == nil)
  }

  @Test("Cancel, when the app asked for it, on every screen")
  func cancelControl() throws {
    let flow = try Self.flow()

    #expect(
      try Self.draw(flow.opening(.signIn), flow, cancel: true).cancel?.label
        == said(.commonCancel))
    #expect(try Self.draw(flow.opening(.signIn), flow).cancel == nil)
  }
}
