import Foundation

@testable import Canopy
@testable import CanopyUI

/// The thin layer between the form and a real `CanopyDirectClient`: it passes every call the
/// person's actions make through to the client, and answers what the form does around them that
/// a conformance case does not record.
///
/// - The three reads on opening are answered from the recorded `get_config`, `get_text` and
///   `get_theme` answers, the configuration turning on every way a phase of the form plays.
/// - The verification code the form emails on its own after an unverified sign-in is answered
///   here and noted, where the step is a sign-in.
/// - The address lookups the form makes on its own as a sign-in screen is drawn are answered
///   here as an address no organization claims, which changes nothing, except in a step whose
///   call is the lookup.
/// - The check of an emailed link the app was opened with is answered here as a link that can
///   be used, so the press that follows makes the case's call and the case's answer decides.
/// - The language the form names on every email request is noted and left out of the request,
///   because the cases' bare calls name none: it is the one difference between the form's request
///   and the case's, and the driver checks it is the language the form shows.
/// - The name the form gives a second factor it sets up is treated the same way where the case
///   names none: the form's name field is required and starts filled in, so the driver checks the
///   form sent that starting name and leaves it out of the request.
final class FormReplayCalls: SignInCalls, @unchecked Sendable {
  private struct Step: Sendable {
    var args: JSON = .object([])
    var answerOwnResend = false
    var lookupsThrough = false
    var ownResends: [String] = []
    var languages: [String?] = []
    var labels: [String?] = []
  }

  let client: CanopyDirectClient
  private let config: DirectAuthConfig
  private let text: DirectAuthText
  private let theme: DirectAuthTheme
  private let step = Locked(Step())

  init(
    client: CanopyDirectClient, config: DirectAuthConfig, text: DirectAuthText,
    theme: DirectAuthTheme
  ) {
    self.client = client
    self.config = config
    self.text = text
    self.theme = theme
  }

  /// Start a step whose call has `args`; `ownResend` answers the form's own resend here, and
  /// `lookups` passes the address lookups through to the client.
  func begin(args: JSON, ownResend: Bool, lookups: Bool) {
    step.withLock {
      $0 = Step(args: args, answerOwnResend: ownResend, lookupsThrough: lookups)
    }
  }

  /// The addresses the form emailed a verification code to on its own during the step.
  var ownResends: [String] { step.current.ownResends }
  /// The languages the form named on the step's email requests.
  var languages: [String?] { step.current.languages }

  /// The names the form gave the factors it set up during the step.
  var labels: [String?] { step.current.labels }

  private func label(_ sent: String?) -> String? {
    step.withLock { state in
      state.labels.append(sent)

      return state.args["label"]?.string
    }
  }

  private func language(_ sent: String?) -> String? {
    step.withLock { state in
      state.languages.append(sent)

      return state.args["language"]?.string
    }
  }

  func getConfig() async throws -> DirectAuthConfig { config }
  func getText(language: String?, form: EmbeddedForm?) async throws -> DirectAuthText { text }
  func getTheme() async throws -> DirectAuthTheme { theme }

  func solveCaptcha() async throws -> String {
    throw CanopyError.refused(
      code: "captcha_unsupported", description: "No case here asks the form for a CAPTCHA.",
      status: nil, retryAfterSeconds: nil, details: nil)
  }

  func signInWithPassword(
    email: String, password: String, captchaToken: String?, organization: String?
  ) async throws -> SignInStep {
    try await client.signInWithPassword(
      email: email, password: password, captchaToken: captchaToken, organization: organization)
  }

  func signUp(
    email: String, password: String, firstName: String?, lastName: String?,
    profile: [String: SignupAnswer]?, captchaToken: String?, language: String?
  ) async throws -> SignInStep {
    try await client.signUp(
      email: email, password: password, firstName: firstName, lastName: lastName,
      profile: profile, captchaToken: captchaToken, language: self.language(language))
  }

  func requestEmailCode(email: String, captchaToken: String?, language: String?) async throws {
    try await client.requestEmailCode(
      email: email, captchaToken: captchaToken, language: self.language(language))
  }

  func signInWithEmailCode(email: String, code: String, organization: String?) async throws
    -> SignInStep
  {
    try await client.signInWithEmailCode(email: email, code: code, organization: organization)
  }

  func verifyEmailCode(email: String, code: String) async throws {
    try await client.verifyEmailCode(email: email, code: code)
  }

  func resendVerificationEmail(email: String, language: String?) async throws {
    let own = step.withLock { state in
      guard state.answerOwnResend else {
        return false
      }

      state.ownResends.append(email)
      state.languages.append(language)

      return true
    }

    if own {
      return
    }

    try await client.resendVerificationEmail(email: email, language: self.language(language))
  }

  func requestPasswordResetCode(email: String, language: String?) async throws {
    try await client.requestPasswordResetCode(email: email, language: self.language(language))
  }

  func resetPasswordWithCode(email: String, code: String, password: String) async throws {
    try await client.resetPasswordWithCode(email: email, code: code, password: password)
  }

  func resolveSso(email: String) async throws -> SsoRoute {
    guard step.current.lookupsThrough else {
      return try FormFixtures.route(["sso_available": false])
    }

    return try await client.resolveSso(email: email)
  }

  func signInWithSso(
    connectionID: String, type: SsoType, returnURL: URL, organization: String?, language: String?,
    anchor: PresentationAnchor?
  ) async throws -> DirectSignInResult {
    try await client.signInWithSso(
      connectionID: connectionID, type: type, returnURL: returnURL, organization: organization,
      language: self.language(language), anchor: anchor)
  }

  func signInWithSocial(
    provider: String, returnURL: URL, organization: String?, language: String?,
    anchor: PresentationAnchor?
  ) async throws -> DirectSignInResult {
    try await client.signInWithSocial(
      provider: provider, returnURL: returnURL, organization: organization,
      language: self.language(language), anchor: anchor)
  }

  func signInWithPasskey(organization: String?, anchor: PresentationAnchor?) async throws
    -> SignInStep
  {
    try await client.signInWithPasskey(organization: organization, anchor: anchor)
  }

  func signInWithPasskeyFromAutoFill(organization: String?, anchor: PresentationAnchor?)
    async throws -> SignInStep
  {
    try await client.signInWithPasskeyFromAutoFill(organization: organization, anchor: anchor)
  }

  func signInWithSsoRecoveryCode(email: String, code: String) async throws -> SignInStep {
    try await client.signInWithSsoRecoveryCode(email: email, code: code)
  }

  func checkEmailVerificationLink(token: String) async throws -> EmailVerificationLink {
    EmailVerificationLink(state: .valid)
  }

  func verifyEmail(token: String) async throws {
    try await client.verifyEmail(token: token)
  }

  func resendVerificationLink(token: String, language: String?) async throws {
    try await client.resendVerificationLink(token: token, language: self.language(language))
  }

  func checkPasswordResetLink(token: String) async throws -> PasswordResetLink {
    PasswordResetLink(state: .valid)
  }

  func resetPassword(token: String, password: String) async throws {
    try await client.resetPassword(token: token, password: password)
  }

  func verifyMfaCode(
    challengeToken: String, factor: MfaCodeFactor, code: String, rememberDevice: Bool?
  ) async throws -> SignInStep {
    try await client.verifyMfaCode(
      challengeToken: challengeToken, factor: factor, code: code, rememberDevice: rememberDevice)
  }

  func verifyMfaWebAuthn(
    challengeToken: String, rememberDevice: Bool?, anchor: PresentationAnchor?
  ) async throws -> SignInStep {
    try await client.verifyMfaWebAuthn(
      challengeToken: challengeToken, rememberDevice: rememberDevice, anchor: anchor)
  }

  func sendMfaEmailCode(challengeToken: String, language: String?) async throws {
    try await client.sendMfaEmailCode(
      challengeToken: challengeToken, language: self.language(language))
  }

  func enrollTotp(enrollmentToken: String, code: String, label: String?) async throws
    -> SignInStep
  {
    try await client.enrollTotp(
      enrollmentToken: enrollmentToken, code: code, label: self.label(label))
  }

  func enrollWebAuthn(enrollmentToken: String, label: String?, anchor: PresentationAnchor?)
    async throws -> SignInStep
  {
    try await client.enrollWebAuthn(
      enrollmentToken: enrollmentToken, label: self.label(label), anchor: anchor)
  }

  func completeProfile(
    completionToken: String, firstName: String?, lastName: String?,
    profile: [String: SignupAnswer]?
  ) async throws -> SignInStep {
    try await client.completeProfile(
      completionToken: completionToken, firstName: firstName, lastName: lastName,
      profile: profile)
  }

  func getInvitation(token: String) async throws -> InvitationInfo {
    try await client.getInvitation(token: token)
  }

  func acceptInvitation(
    token: String, firstName: String?, lastName: String?, profile: [String: SignupAnswer]?,
    password: String?, language: String?
  ) async throws -> AcceptedInvitation {
    try await client.acceptInvitation(
      token: token, firstName: firstName, lastName: lastName, profile: profile,
      password: password, language: self.language(language))
  }

  func signOut() async throws {
    try await client.signOut()
  }

  func getSnapshot() async -> SessionSnapshot {
    await client.getSnapshot()
  }

  func restoreSettled() async {
    await client.restoreSettled()
  }

  func changes() async -> AsyncStream<Void> {
    await client.changes()
  }
}

/// One conformance case played through the form: for each step, the person brings the form to
/// the screen that makes the step's call, types the call's arguments into its fields and presses
/// its action, against a real `CanopyDirectClient` over `DirectReplayWorld`. Each step must send
/// exactly the recorded requests and land the form on the screen the step's expected answer
/// implies. A call the form has no control for, but an app makes beside it, is the app's own
/// call, made straight on the client.
@MainActor
final class FormReplay {
  /// The calls the form makes, by the case format's names.
  nonisolated static let playable: Set<String> = [
    "sign_in_with_password", "request_email_code", "sign_in_with_email_code", "sign_up",
    "verify_email_code", "resend_verification_email", "request_password_reset_code",
    "reset_password_with_code", "resolve_sso", "sign_in_with_sso_recovery_code", "verify_email",
    "resend_verification_link", "reset_password", "verify_mfa_code", "send_mfa_email_code",
    "verify_mfa_webauthn", "enroll_totp", "enroll_webauthn", "complete_profile",
    "get_invitation", "accept_invitation",
  ]

  /// The calls an app makes beside the form, which the form has no control for.
  nonisolated static let appCalls: Set<String> = [
    "refresh", "get_access_token", "sign_out", "start", "revoke_all_trusted_devices",
    "revoke_all_sessions",
  ]

  /// Where the form's emailed links open the app, as the replay builds them.
  nonisolated static let linkBase = "https://app.example.test/"

  private let testCase: JSON
  private let world: DirectReplayWorld
  private let clock: Locked<Double>
  private let calls: FormReplayCalls
  private let model: SignInModel
  /// The addresses the form reported signed in, in order.
  private let outcomes: Locked<[String]>
  private(set) var problems: [String] = []
  /// The steps, by index, the form cannot make, left out of the play.
  private let skipping: Set<Int>
  /// The name the factor field started with, when the step's case names none.
  private var prefilledLabel: String?

  init(_ testCase: JSON, skipping: Set<Int> = []) throws {
    self.skipping = skipping

    let clock = Locked(replayStart)
    let world = DirectReplayWorld(testCase: testCase, clock: clock)
    let settings = testCase["client"] ?? .null
    let client = CanopyDirectClient(
      configuration: DirectConfiguration(
        baseURL: URL(string: settings["base_url"]?.string ?? "") ?? URL(fileURLWithPath: "/"),
        publishableKey: settings["publishable_key"]?.string ?? ""
      ),
      store: SharedTokenStore(),
      pendingStore: SharedTokenStore(),
      deviceStore: SharedTokenStore(),
      transport: world,
      authenticator: world,
      passkeys: world,
      clock: SessionClock(now: { Date(timeIntervalSince1970: clock.current) }, batchWindow: {}),
      random: .system,
      onSessionEnd: { _ in }
    )
    let config = try FormFixtures.config {
      $0["password_login_enabled"] = true
      $0["email_otp_login_enabled"] = true
      $0["sso_login_enabled"] = true
      $0["allow_self_signup"] = true
      $0["require_captcha_login"] = false
      $0["require_captcha_signup"] = false
      $0["mfa_trusted_device_days"] = 30
      // A case recorded with a passkey ran in an Environment that runs one for a phone app.
      $0["native_passkeys_available"] = (testCase["requires"]?.array ?? []).contains {
        $0.string == "passkey"
      }
      $0["signup_fields"] = [
        ["key": "first_name", "type": "built_in", "required": false],
        ["key": "last_name", "type": "built_in", "required": false],
        ["key": "email", "type": "built_in", "required": true],
        ["key": "password", "type": "built_in", "required": true],
        [
          "key": "company", "type": "short_text", "required": false, "label": "Company",
          "person_can_see": true, "person_can_edit": true,
        ],
      ]
    }
    let calls = FormReplayCalls(
      client: client, config: config, text: try FormFixtures.text(), theme: try FormFixtures.theme()
    )
    let outcomes = Locked<[String]>([])

    self.outcomes = outcomes
    self.testCase = testCase
    self.world = world
    self.clock = clock
    self.calls = calls
    model = SignInModel(
      calls: calls,
      options: CanopySignInOptions(returnURL: URL(string: "com.example.app:/sso")),
      platform: FormPlatform(passkeys: false, webAuthn: true),
      deviceLanguages: ["en"],
      onOutcome: { outcome in
        if case .signedIn(let identity, _) = outcome {
          outcomes.withLock { $0.append(identity.email) }
        }
      })
  }

  func run() async {
    await model.load()

    guard model.phase == .ready, let flow = model.flow else {
      problems.append("the form did not load: \(model.phase)")

      return
    }

    for (index, step) in (testCase["steps"]?.array ?? []).enumerated() {
      if let seconds = step["advance_clock_seconds"].flatMap(number) {
        clock.withLock { $0 += seconds }

        continue
      }

      if skipping.contains(index) {
        continue
      }

      let call = await world.resolve(step["call"] ?? .null)
      let name = call["name"]?.string ?? "?"
      let label = "step \(index) \(name)"
      let args = call["args"] ?? .object([])
      let expect = step["expect"] ?? .object([])
      let signsIn = [
        "sign_in_with_password", "sign_in_with_email_code", "sign_in_with_sso_recovery_code",
      ].contains(name)

      await model.lookupsSettled()
      await world.expect(step["exchanges"]?.array ?? [])
      calls.begin(args: args, ownResend: signsIn, lookups: name == "resolve_sso")

      if Self.appCalls.contains(name) {
        await appCall(name, expect, label)
        problems += (await world.unmadeExchanges() + world.takeProblems()).map { "\(label): \($0)" }

        continue
      }

      let before = model.state

      prefilledLabel = nil

      guard await play(name, args) else {
        problems.append(
          "\(label): the form cannot make this call from \(String(describing: before))")

        return
      }

      await model.lookupsSettled()
      problems += (await world.unmadeExchanges() + world.takeProblems()).map { "\(label): \($0)" }

      // A read-only field shows what the form holds for it, never nothing.
      for case .field(let shown) in model.content?.blocks ?? []
      where shown.readOnly && model.fields[text: shown.key].isEmpty {
        problems.append("\(label): the read-only \(shown.key) field shows nothing")
      }

      for sent in calls.languages where sent != model.words?.text.language {
        problems.append("\(label): the form named the language \(String(describing: sent))")
      }

      if let prefilledLabel {
        if prefilledLabel.isEmpty || calls.labels != [prefilledLabel] {
          problems.append(
            "\(label): the form named the factor \(calls.labels), not the name it starts with "
              + "(\(prefilledLabel))")
        }
      }

      await check(name, args, expect, before: before, flow: flow, label)
    }
  }

  // MARK: - The app's own calls

  /// A call the app makes beside the form, made on the client as the app would: it must answer
  /// as the case expects, and leave the session as the case says.
  private func appCall(_ name: String, _ expect: JSON, _ label: String) async {
    let client = calls.client
    var thrown: (any Error)?

    do {
      switch name {
      case "refresh":
        try await client.refresh()
      case "get_access_token":
        _ = try await client.getAccessToken()
      case "sign_out":
        try await client.signOut()
      case "start":
        _ = try await client.start()
      case "revoke_all_trusted_devices":
        try await client.revokeAllTrustedDevices()
      case "revoke_all_sessions":
        try await client.revokeAllSessions()
      default:
        problems.append("\(label): not an app call this driver makes")
      }
    } catch {
      thrown = error
    }

    let expected = expect["error"]

    switch (thrown, expected) {
    case (nil, nil):
      break
    case (let error?, let wanted?):
      let caught = error as? CanopyError

      if let code = wanted["code"]?.string, caught?.code != code {
        problems.append("\(label): refused with \(String(describing: caught)), expected \(code)")
      }

      if wanted["kind"]?.string == "unreachable", case .unreachable? = caught {
      } else if wanted["kind"]?.string == "unreachable" {
        problems.append("\(label): expected no answer, got \(String(describing: caught))")
      }
    case (let error?, nil):
      problems.append("\(label): refused with \(error), expected an answer")
    case (nil, let wanted?):
      problems.append("\(label): answered, expected \(wanted)")
    }

    if let status = expect["session"]?["status"]?.string {
      let signedIn = await client.isSignedIn()

      if signedIn != (status == "signed_in") {
        problems.append(
          "\(label): the session is \(signedIn ? "held" : "gone"), expected \(status)")
      }
    }
  }

  // MARK: - Playing the person

  /// Bring the form to the screen that makes `name`, type its arguments and press its action.
  /// `false` when no screen the form is on, or can go to, makes it.
  private func play(_ name: String, _ args: JSON) async -> Bool {
    let text = { (key: String) in args[key]?.string ?? "" }

    guard args["captcha_token"] == nil else {
      return false
    }

    switch name {
    case "sign_in_with_password":
      if model.state?.page != .login(LoginPage(view: .password)) {
        model.showLogin(.password)
      }

      model.options.organization = args["organization"]?.string
      model.fields = FormFields(email: text("email"), password: text("password"))
      await model.signInWithPassword()
    case "request_email_code":
      if case .login(let page)? = model.state?.page, page.view == .code, page.otpSent,
        model.fields.email == text("email")
      {
        await model.requestCode()

        return true
      }

      model.showLogin(.code)
      model.fields = FormFields(email: text("email"))
      await model.requestCode()
    case "sign_in_with_email_code":
      guard case .login(let page)? = model.state?.page, page.otpSent,
        model.fields.email == text("email")
      else {
        return false
      }

      model.options.organization = args["organization"]?.string
      model.fields.code = text("code")
      await model.submitCode()
    case "sign_up":
      if model.state?.screen != .register {
        model.open(.signUp)
      }

      model.fields = FormFields(
        email: text("email"), password: text("password"), firstName: text("first_name"),
        lastName: text("last_name"), profile: typed(args["profile"]))
      await model.submitSignUp()
    case "verify_email_code":
      guard case .verifyFirst(let page)? = model.state?.page, page.email == text("email") else {
        return false
      }

      model.fields.code = text("code")
      await model.verifyEmailCode()
    case "resend_verification_email":
      guard case .verifyFirst(let page)? = model.state?.page, page.email == text("email") else {
        return false
      }

      await model.resendVerificationCode()
    case "request_password_reset_code":
      if case .resetPasswordCode(let page)? = model.state?.page, !page.updated,
        page.email == text("email")
      {
        await model.resendPasswordResetCode()

        return true
      }

      model.showForgotPassword()
      model.fields.email = text("email")
      await model.requestPasswordReset()
    case "reset_password_with_code":
      guard case .resetPasswordCode(let page)? = model.state?.page, !page.updated,
        page.email == text("email")
      else {
        return false
      }

      model.fields.code = text("code")
      model.fields.password = text("password")
      model.fields.confirmPassword = text("password")
      await model.resetPasswordWithCode()
    case "resolve_sso":
      guard case .login(let page)? = model.state?.page, page.view == .password else {
        model.showLogin(.password)

        return await play(name, args)
      }

      model.fields.email = text("email")
      await model.lookUp()
    case "sign_in_with_sso_recovery_code":
      model.showLogin(.sso)
      model.toggleSsoRecovery()
      model.fields.email = text("email")
      model.fields.code = text("code")
      await model.signInWithSsoRecoveryCode()
    case "verify_email":
      guard !text("token").isEmpty else {
        return false
      }

      await model.begin(at: .link(Self.link("verify-email", text("token"))))

      guard case .verifyEmail(let page)? = model.state?.page, page.outcome == nil else {
        return false
      }

      await model.verifyEmailLink()
    case "resend_verification_link":
      guard case .verifyEmail(let page)? = model.state?.page, page.token == text("token"),
        page.outcome == .expired || page.outcome == .replaced
      else {
        return false
      }

      await model.resendVerificationLink()
    case "reset_password":
      await model.begin(at: .link(Self.link("reset-password", text("token"))))

      guard case .resetPassword(let page)? = model.state?.page, page.outcome == nil else {
        return false
      }

      model.fields.password = text("password")
      model.fields.confirmPassword = text("password")
      await model.resetPasswordWithLink()
    case "verify_mfa_code", "send_mfa_email_code", "verify_mfa_webauthn":
      return await playChallenge(name, args)
    case "enroll_totp", "enroll_webauthn":
      guard case .mfaEnroll(let page)? = model.state?.page,
        page.enrollmentToken == text("enrollment_token")
      else {
        return false
      }

      let factor: MfaEnrollmentFactor = name == "enroll_totp" ? .totp : .webauthn

      if page.active != factor {
        model.chooseEnrollFactor(factor)
      }

      // A case that names no factor leaves the name the field starts with, which the form
      // must send.
      if let label = args["label"]?.string {
        model.fields.factorLabel = label
      } else {
        prefilledLabel = model.fields.factorLabel
      }

      if factor == .totp {
        model.fields.code = text("code")
        await model.enrollTotp()
      } else {
        await model.enrollWebAuthn()
      }
    case "complete_profile":
      guard case .finishProfile(let page)? = model.state?.page,
        page.hold.completionToken == text("completion_token")
      else {
        return false
      }

      model.fields.firstName = text("first_name")
      model.fields.lastName = text("last_name")
      model.fields.profile = typed(args["profile"])
      await model.completeProfile()
    case "get_invitation":
      // A link with no token is answered as an invalid one without asking.
      guard !text("token").isEmpty else {
        return false
      }

      await model.begin(at: .link(Self.link("accept-invite", text("token"))))
      await model.followingSettled()
    case "accept_invitation":
      return await playAcceptance(args)
    default:
      return false
    }

    return true
  }

  /// Accepting the invitation on screen as a person does: a new person's names, answers and
  /// password typed twice; someone holding an account types their password, choosing the
  /// password form where the screen offers another way. `false` when the screen has no Accept,
  /// or the form's own checks stop what the case sends.
  private func playAcceptance(_ args: JSON) async -> Bool {
    guard case .acceptInvite(let page)? = model.state?.page, page.token == args["token"]?.string,
      page.refusal == nil, page.accepted == nil, let invite = page.invite
    else {
      return false
    }

    let password = args["password"]?.string

    switch invite.intent {
    case .activate, .passwordReset:
      if let first = args["first_name"]?.string {
        model.fields.firstName = first
      }

      if let last = args["last_name"]?.string {
        model.fields.lastName = last
      }

      model.fields.profile = typed(args["profile"])
      model.fields.password = password ?? ""
      model.fields.confirmPassword = password ?? ""
    default:
      if password != nil, invite.signedInAsInvitee == false {
        model.useInvitePassword()
      }

      model.fields.password = password ?? ""
    }

    await model.acceptInvitation()

    return model.state?.invalid.isEmpty ?? false
  }

  /// A step of the second-factor challenge: the person picks the factor the call names, types
  /// its code and ticks "Remember this device" as the call asks.
  private func playChallenge(_ name: String, _ args: JSON) async -> Bool {
    guard case .mfaChallenge(let page)? = model.state?.page, !page.ended,
      page.challengeToken == args["challenge_token"]?.string
    else {
      return false
    }

    let factor: MfaFactor? =
      switch name {
      case "send_mfa_email_code":
        .emailOtp
      case "verify_mfa_webauthn":
        .webauthn
      default:
        args["factor"]?.string.flatMap(MfaFactor.init(rawValue:))
      }

    guard let factor, page.factors.contains(factor) else {
      return false
    }

    if page.active != factor {
      model.chooseFactor(factor)
    }

    model.fields.rememberDevice = args["remember_device"] == .bool(true)

    switch name {
    case "send_mfa_email_code":
      await model.sendMfaEmailCode()
    case "verify_mfa_webauthn":
      await model.verifyMfaWebAuthn()
    default:
      guard factor != .emailOtp || page.emailOtpSent else {
        return false
      }

      model.fields.code = args["code"]?.string ?? ""
      await model.verifyMfaCode()
    }

    return true
  }

  /// The emailed link that opens the app on `path` with `token`.
  static func link(_ path: String, _ token: String) -> URL {
    var parts = URLComponents(string: linkBase + path)

    parts?.queryItems = [URLQueryItem(name: "token", value: token)]

    return parts?.url ?? URL(fileURLWithPath: "/")
  }

  // MARK: - Where the form must land

  private func check(
    _ name: String, _ args: JSON, _ expect: JSON, before: SignInState?, flow: SignInFlow,
    _ label: String
  ) async {
    let state = model.state
    let email = args["email"]?.string ?? ""
    let words = flow.words

    if let error = expect["error"] {
      let refused = CanopyError.refused(
        code: error["code"]?.string ?? "", description: nil,
        status: error["status"].flatMap(number).map { Int($0) },
        retryAfterSeconds: error["retry_after_seconds"].flatMap(number), details: nil)
      let code = refused.code ?? ""
      let alert = flow.refusal(refused)
      var expected: SignInState?

      switch name {
      case "sign_in_with_password", "request_email_code", "sign_in_with_email_code":
        expected = flow.loginRefused(
          refused, email: email, view: name == "sign_in_with_password" ? .password : .code)

        if name == "sign_in_with_email_code", case .login(var page)? = expected?.page,
          page.view == .code
        {
          page.otpSent = true
          expected?.page = .login(page)
        }
      case "sign_in_with_sso_recovery_code":
        expected = SignInState(
          .login(LoginPage(view: .sso, ssoRecoveryOpen: true)), alert: alert)
      case "sign_up":
        if code == "auth.signup_fields_invalid" {
          guard case .register(let page)? = state?.page, !page.problems.isEmpty,
            state?.alert == nil
          else {
            problems.append(
              "\(label): expected the refused fields marked, on \(String(describing: state))")

            return
          }

          return
        }

        expected = SignInState(.register(RegisterPage()), alert: alert)
      case "verify_email_code":
        expected = before.map {
          SignInState(
            $0.page,
            alert: code == "auth.verification_code_invalid"
              ? FormMessage(tone: .error, text: words.get(.formVerifyCodeInvalid)) : alert)
        }
      case "resend_verification_email":
        expected = before.map { SignInState($0.page, alert: alert) }
      case "request_password_reset_code":
        if case .resetPasswordCode? = before?.page {
          expected = SignInState(
            .resetPasswordCode(ResetPasswordCodePage(email: email)), alert: alert)
        } else {
          expected = SignInState(.forgotPassword, alert: alert)
        }
      case "reset_password_with_code":
        var page = ResetPasswordCodePage(email: email)
        var message = alert

        if code == "auth.reset_code_invalid" {
          page.errorField = .code
          message = FormMessage(tone: .error, text: words.get(.formResetCodeInvalid))
        } else if code == "auth.password_breached" {
          page.errorField = .password
        }

        expected = SignInState(.resetPasswordCode(page), alert: message)
      case "verify_email":
        let token = args["token"]?.string ?? ""

        if let outcome = SignInFlow.verifyRefusals[code] {
          expected = SignInState(.verifyEmail(VerifyEmailPage(token: token, outcome: outcome)))
        } else {
          expected = SignInState(.verifyEmail(VerifyEmailPage(token: token)), alert: alert)
        }
      case "resend_verification_link":
        expected = before.map { SignInState($0.page, alert: alert) }
      case "verify_mfa_code", "send_mfa_email_code", "verify_mfa_webauthn":
        guard var page = Self.chosen(before, name, args) else {
          break
        }

        let ended = flow.challengeEnded(refused, on: page)
        var message: FormMessage? = alert

        if name == "verify_mfa_code" {
          page.fieldError = true
        } else if name == "verify_mfa_webauthn" {
          page.webauthnFailed = true
          message = nil
        }

        expected = ended ?? SignInState(.mfaChallenge(page), alert: message)
      case "enroll_totp", "enroll_webauthn":
        guard case .mfaEnroll(var page)? = before?.page else {
          break
        }

        let factor: MfaEnrollmentFactor = name == "enroll_totp" ? .totp : .webauthn

        if page.active != factor {
          page.active = factor
          page.webauthnFailed = false
        }

        if code == "mfa.enrollment_token_invalid" {
          page.expired = true
          expected = SignInState(.mfaEnroll(page))
        } else if factor == .webauthn {
          page.webauthnFailed = true
          expected = SignInState(.mfaEnroll(page))
        } else {
          expected = SignInState(.mfaEnroll(page), alert: alert)
        }
      case "complete_profile":
        guard case .finishProfile(var page)? = before?.page else {
          break
        }

        if code == "auth.signup_fields_invalid" {
          guard case .finishProfile(let landed)? = state?.page, !landed.problems.isEmpty,
            state?.alert == nil
          else {
            problems.append(
              "\(label): expected the refused fields marked, on \(String(describing: state))")

            return
          }

          return
        }

        if code == "auth.profile_completion_invalid" || code == "auth.account_deactivated" {
          expected = flow.opening(.signIn)
          expected?.alert =
            code == "auth.account_deactivated"
            ? alert : FormMessage(tone: .error, text: words.get(.mfaChallengeExpired))
        } else {
          page.problems = []
          expected = SignInState(
            .finishProfile(page),
            alert: code == "version_mismatch"
              ? FormMessage(tone: .error, text: words.get(.profileChanged)) : alert)
        }
      case "get_invitation":
        let token = args["token"]?.string ?? ""
        let refusal = SignInFlow.inviteRefusals[code] ?? .invalid

        expected = SignInModel.invitationRefused(token, nil, refusal, refused)

        if refusal == .windowEnded {
          guard case .acceptInvite(let page)? = state?.page, page.endedAt != nil else {
            problems.append(
              "\(label): the window's end is not named, on \(String(describing: state))")

            return
          }

          expected = state
        }
      case "accept_invitation":
        guard case .acceptInvite(let page)? = before?.page, let invite = page.invite else {
          break
        }

        if let refusal = SignInFlow.inviteRefusals[code] {
          expected = SignInModel.invitationRefused(page.token, invite, refusal, refused)
        } else if code == "auth.signup_fields_invalid" {
          guard case .acceptInvite(let landed)? = state?.page, !landed.problems.isEmpty,
            state?.alert == nil
          else {
            problems.append(
              "\(label): expected the refused fields marked, on \(String(describing: state))")

            return
          }

          return
        } else {
          expected = SignInState(
            .acceptInvite(
              AcceptInvitePage(
                token: page.token, invite: invite, readAs: page.readAs,
                preferPassword: args["password"] != nil,
                errorField: SignInFlow.invitePasswordRefusals.contains(code) ? .password : nil)),
            alert: alert)
        }
      case "reset_password":
        let token = args["token"]?.string ?? ""

        if let refusal = SignInFlow.resetRefusals[code] {
          expected = SignInState(
            .resetPassword(ResetPasswordPage(token: token, outcome: .refused(refusal))))
        } else {
          expected = SignInState(
            .resetPassword(
              ResetPasswordPage(
                token: token, errorField: code == "auth.password_breached" ? .password : nil)),
            alert: alert)
        }
      default:
        break
      }

      if state != expected {
        problems.append(
          "\(label): landed on \(String(describing: state)), expected \(String(describing: expected))"
        )
      }

      return
    }

    guard let result = expect["result"], result.members != nil else {
      checkDone(name, args, before: before, flow: flow, label)

      return
    }

    if name == "resolve_sso" {
      checkLookup(args, result, before: before, label)

      return
    }

    if name == "get_invitation" || name == "accept_invitation" {
      checkInvitation(name, args, result, label)

      return
    }

    await checkStep(name, email, result, label)
  }

  /// The challenge `before` was on, with the factor the call names chosen as the person chose
  /// it.
  private static func chosen(_ before: SignInState?, _ name: String, _ args: JSON)
    -> MfaChallengePage?
  {
    guard case .mfaChallenge(var page)? = before?.page else {
      return nil
    }

    let factor: MfaFactor? =
      switch name {
      case "send_mfa_email_code":
        .emailOtp
      case "verify_mfa_webauthn":
        .webauthn
      default:
        args["factor"]?.string.flatMap(MfaFactor.init(rawValue:))
      }

    if let factor, page.active != factor {
      page.active = factor
      page.fieldError = false
      page.webauthnFailed = false
    }

    return page
  }

  /// A call that answers nothing, answered.
  private func checkDone(
    _ name: String, _ args: JSON, before: SignInState?, flow: SignInFlow, _ label: String
  ) {
    let words = flow.words
    let email = args["email"]?.string ?? ""
    let token = args["token"]?.string ?? ""
    var expected: SignInState?

    switch name {
    case "request_email_code":
      expected = SignInState(.login(LoginPage(view: .code, otpSent: true)))
    case "send_mfa_email_code":
      if var page = Self.chosen(before, name, args) {
        page.emailOtpSent = true
        page.fieldError = false
        expected = SignInState(.mfaChallenge(page))
      }
    case "verify_email_code":
      expected = SignInState(
        .login(LoginPage(view: flow.openingView())),
        alert: FormMessage(tone: .success, text: words.get(.verifyEmailSuccess)))

      if model.fields.email != email {
        problems.append("\(label): the address is not filled in on signing in")
      }
    case "resend_verification_email":
      let sent = words.get(.formVerifyCodeResent, ["email": .init(email)])

      expected = before.map {
        SignInState(
          $0.page, alert: FormMessage(tone: .success, text: "\(sent) \(words.get(.deliveryTip))"))
      }
    case "request_password_reset_code":
      if case .resetPasswordCode? = before?.page {
        let sent = words.get(.formResetCodeResent, ["email": .init(email)])

        expected = SignInState(
          .resetPasswordCode(ResetPasswordCodePage(email: email)),
          alert: FormMessage(tone: .success, text: "\(sent) \(words.get(.deliveryTip))"))
      } else {
        expected = SignInState(.resetPasswordCode(ResetPasswordCodePage(email: email)))
      }
    case "reset_password_with_code":
      expected = SignInState(.resetPasswordCode(ResetPasswordCodePage(email: email, updated: true)))
    case "verify_email":
      expected = SignInState(.verifyEmail(VerifyEmailPage(token: token, outcome: .verified)))
    case "resend_verification_link":
      expected = SignInState(.verifyEmail(VerifyEmailPage(token: token, outcome: .resent)))
    case "reset_password":
      expected = SignInState(.resetPassword(ResetPasswordPage(token: token, outcome: .updated)))
    default:
      problems.append("\(label): answered nothing, which this call never does")

      return
    }

    if model.state != expected {
      problems.append(
        "\(label): landed on \(String(describing: model.state)), expected \(String(describing: expected))"
      )
    }
  }

  /// An invitation read or accepted: its screen with what the API answered.
  private func checkInvitation(_ name: String, _ args: JSON, _ result: JSON, _ label: String) {
    let state = model.state
    let data = Data(result.description.utf8)

    guard case .acceptInvite(let page)? = state?.page, page.refusal == nil,
      page.token == args["token"]?.string
    else {
      problems.append("\(label): expected the invitation, landed on \(String(describing: state))")

      return
    }

    if name == "get_invitation" {
      let invite = try? JSONDecoder().decode(InvitationInfo.self, from: data)

      if invite == nil || page.invite != invite || page.accepted != nil {
        problems.append(
          "\(label): expected \(result) on screen, landed on \(String(describing: state))")
      }

      return
    }

    let accepted = try? JSONDecoder().decode(AcceptedInvitation.self, from: data)

    if accepted == nil || page.accepted != accepted || state?.alert != nil {
      problems.append(
        "\(label): expected \(result) accepted, landed on \(String(describing: state))")
    }
  }

  /// The address looked up: the sign-in screen as the organization's allowed ways leave it.
  private func checkLookup(_ args: JSON, _ result: JSON, before: SignInState?, _ label: String) {
    guard let before, let screens = model.screens else {
      problems.append("\(label): no screen to look the address up on")

      return
    }

    let email = args["email"]?.string ?? ""
    let route =
      (try? JSONSerialization.jsonObject(with: Data(result.description.utf8)) as? [String: Any])
      .flatMap { try? FormFixtures.route($0) }
    let expected =
      route.flatMap { screens.applyAllowedMethods($0, email: email, on: before)?.state } ?? before

    if model.state != expected {
      problems.append(
        "\(label): landed on \(String(describing: model.state)), expected \(String(describing: expected))"
      )
    }
  }

  /// A sign-in step answered: the screen it leads to.
  private func checkStep(_ name: String, _ email: String, _ result: JSON, _ label: String) async {
    // The codes of a factor just set up are shown once, before what follows them: they must be
    // the step's codes, and ticking the box and continuing goes on to the rest.
    if let codes = result["recovery_codes"]?.array?.compactMap(\.string), !codes.isEmpty {
      guard case .mfaEnrollmentCodes(let page)? = model.state?.page,
        Screens.codes(page.next) == codes
      else {
        problems.append(
          "\(label): expected the recovery codes, landed on \(String(describing: model.state))")

        return
      }

      model.fields.acknowledged = true
      await model.acknowledgeRecoveryCodes()
    }

    let state = model.state
    let landed = String(describing: state)

    switch result["status"]?.string {
    case "signed_in":
      let address = result["identity"]?["email"]?.string

      guard case .signedIn(let identity)? = state?.page, identity.email == address,
        outcomes.current.last == address
      else {
        problems.append("\(label): expected signed in and reported, landed on \(landed)")

        return
      }
    case "mfa_required":
      let factors = (result["factors"]?.array ?? []).compactMap {
        $0.string.flatMap(MfaFactor.init(rawValue:))
      }
      let ordered = SignInFlow.factorOrder.filter(factors.contains)

      guard case .mfaChallenge(let page)? = state?.page,
        page.challengeToken == result["challenge_token"]?.string, page.factors == ordered
      else {
        problems.append("\(label): expected the challenge, landed on \(landed)")

        return
      }
    case "mfa_enrollment_required":
      guard case .mfaEnroll(let page)? = state?.page,
        page.enrollmentToken == result["enrollment_token"]?.string
      else {
        problems.append("\(label): expected the enrolment, landed on \(landed)")

        return
      }
    case "profile_completion_required":
      guard case .finishProfile(let page)? = state?.page,
        page.hold.completionToken == result["completion_token"]?.string
      else {
        problems.append("\(label): expected the profile, landed on \(landed)")

        return
      }
    case "verify_email":
      let address = result["email"]?.string ?? email
      let signUp = name == "sign_up"
      let expected = SignInState(
        .verifyFirst(VerifyFirstPage(email: address, reason: signUp ? .signUp : .signIn)))

      if state != expected {
        problems.append("\(label): expected \(expected), landed on \(landed)")
      }

      if calls.ownResends != (signUp ? [] : [address]) {
        problems.append("\(label): the form's own resend went to \(calls.ownResends)")
      }
    default:
      problems.append("\(label): an answer this driver does not know: \(result)")
    }
  }
}

/// A case's answers to sign-up fields as a person types them: text as it is, a number as
/// written, a box as ticked or not.
private func typed(_ value: JSON?) -> [String: String] {
  var typed: [String: String] = [:]

  for member in value?.members ?? [] {
    switch member.value {
    case .string(let text):
      typed[member.key] = text
    case .number(let number):
      typed[member.key] = WordValue.written(number)
    case .bool(let flag):
      typed[member.key] = String(flag)
    default:
      break
    }
  }

  return typed
}
