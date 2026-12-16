import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// A stand-in for the client: the recorded reads, a sign-in that waits until the test lets it
/// answer, and failures set by the test.
final class StubCalls: SignInCalls, @unchecked Sendable {
  struct Counts: Sendable {
    var config = 0
    var signIns = 0
    var texts: [String?] = []
    var lookups: [String] = []
    var linkChecks = 0
  }

  let counts = Locked(Counts(config: 0, signIns: 0, texts: [], lookups: [], linkChecks: 0))
  /// What `resolveSso` answers, by address; an address not named has no organization.
  let routes = Locked<[String: SsoRoute]>([:])
  /// The addresses whose lookup waits until the test lets it answer.
  let heldLookups = Locked<Set<String>>([])
  private let lookupGate = HeldCall()
  /// The session the client holds.
  let snapshot = Locked(
    SessionSnapshot(status: .signedOut, claims: nil, identity: nil, error: nil))
  /// What a link check answers.
  let verifyLink = Locked(EmailVerificationLink.State.valid)
  let resetLink = Locked(PasswordResetLink.State.valid)
  /// How many first reads of the configuration fail before one succeeds.
  let configFailures: Locked<Int>
  /// Whether the look's read fails.
  let themeFails: Locked<Bool>
  /// What the sign-in answers in place of a challenge, if set.
  let signInStep = Locked<SignInStep?>(nil)
  /// What the sign-in throws, if anything.
  let signInError: Locked<CanopyError?>
  /// What a reset by code throws, if anything, and how many were sent.
  let resetError = Locked<CanopyError?>(nil)
  let resets = Locked(0)
  private let gate = HeldCall()
  let holdSignIn: Bool
  /// A change to the recorded configuration, set before the form loads.
  var configure: (inout [String: Any]) -> Void = { _ in }

  init(configFailures: Int = 0, themeFails: Bool = false, holdSignIn: Bool = false) {
    self.configFailures = Locked(configFailures)
    self.themeFails = Locked(themeFails)
    self.signInError = Locked(nil)
    self.holdSignIn = holdSignIn
  }

  static func refusal(_ code: String, status: Int = 400) -> CanopyError {
    .refused(code: code, description: nil, status: status, retryAfterSeconds: nil, details: nil)
  }

  static let unreachable = CanopyError.unreachable(
    url: URL(fileURLWithPath: "/v1/identity/auth/config"), reason: "offline")

  func release() async {
    await gate.open()
  }

  func releaseLookups() async {
    await lookupGate.open()
  }

  func getConfig() async throws -> DirectAuthConfig {
    counts.withLock { $0.config += 1 }

    let fails = configFailures.withLock { left in
      defer { left = max(0, left - 1) }

      return left > 0
    }

    if fails {
      throw Self.unreachable
    }

    return try FormFixtures.config(configure)
  }

  func getText(language: String?, form: EmbeddedForm?) async throws -> DirectAuthText {
    counts.withLock { $0.texts.append(language) }

    return try FormFixtures.text(language: language ?? "en")
  }

  func getTheme() async throws -> DirectAuthTheme {
    if themeFails.current {
      throw Self.unreachable
    }

    return try FormFixtures.theme()
  }

  /// Whether the CAPTCHA waits until the test lets it be solved, and the tokens each request
  /// that takes one sent, by call.
  let holdCaptcha = Locked(false)
  private let captchaGate = HeldCall()
  let captchaTokens = Locked<[String]>([])

  func releaseCaptcha() async {
    await captchaGate.open()
  }

  func solveCaptcha() async throws -> String {
    if holdCaptcha.current {
      await captchaGate.wait()
    }

    return "solved"
  }

  func signInWithPassword(
    email: String, password: String, captchaToken: String?, organization: String?
  ) async throws -> SignInStep {
    counts.withLock { $0.signIns += 1 }
    captchaTokens.withLock { $0.append("sign_in \(captchaToken ?? "-")") }

    if holdSignIn {
      await gate.wait()
    }

    if let error = signInError.current {
      throw error
    }

    if let step = signInStep.current {
      return step
    }

    return .mfaRequired(
      challengeToken: "t", factors: ["totp"], expiresAt: "",
      identity: DirectIdentity(id: "1", email: email, firstName: "", lastName: ""))
  }

  func signUp(
    email: String, password: String, firstName: String?, lastName: String?,
    profile: [String: SignupAnswer]?, captchaToken: String?, language: String?
  ) async throws -> SignInStep {
    captchaTokens.withLock { $0.append("sign_up \(captchaToken ?? "-")") }

    return .verifyEmail(email: email)
  }

  func requestEmailCode(email: String, captchaToken: String?, language: String?) async throws {
    captchaTokens.withLock { $0.append("email_code \(captchaToken ?? "-")") }
  }
  func signInWithEmailCode(email: String, code: String, organization: String?) async throws
    -> SignInStep
  { .verifyEmail(email: email) }
  func verifyEmailCode(email: String, code: String) async throws {}
  func resendVerificationEmail(email: String, language: String?) async throws {}
  func requestPasswordResetCode(email: String, language: String?) async throws {}
  func resetPasswordWithCode(email: String, code: String, password: String) async throws {
    resets.withLock { $0 += 1 }

    if let error = resetError.current {
      throw error
    }
  }

  func resolveSso(email: String) async throws -> SsoRoute {
    counts.withLock { $0.lookups.append(email) }

    if heldLookups.current.contains(email) {
      await lookupGate.wait()
    }

    return try routes.current[email] ?? FormFixtures.route(["sso_available": false])
  }

  func signInWithSsoRecoveryCode(email: String, code: String) async throws -> SignInStep {
    .verifyEmail(email: email)
  }

  func checkEmailVerificationLink(token: String) async throws -> EmailVerificationLink {
    counts.withLock { $0.linkChecks += 1 }

    return EmailVerificationLink(state: verifyLink.current)
  }

  func verifyEmail(token: String) async throws {}
  func resendVerificationLink(token: String, language: String?) async throws {}

  func checkPasswordResetLink(token: String) async throws -> PasswordResetLink {
    counts.withLock { $0.linkChecks += 1 }

    return PasswordResetLink(state: resetLink.current)
  }

  func resetPassword(token: String, password: String) async throws {}

  /// What the second-factor and profile calls answer, and what they throw instead.
  let nextStep = Locked<SignInStep?>(nil)
  let stepError = Locked<CanopyError?>(nil)
  /// The second-factor and profile calls made, by name, with what each sent.
  let made = Locked<[String]>([])

  private func step(_ call: String) throws -> SignInStep {
    made.withLock { $0.append(call) }

    if let error = stepError.current {
      throw error
    }

    return nextStep.current
      ?? .signedIn(
        identity: DirectIdentity(id: "1", email: "ada@example.test", firstName: "", lastName: ""),
        mfaEnrollmentPending: nil, recoveryCodes: nil, deviceRemembered: nil)
  }

  func verifyMfaCode(
    challengeToken: String, factor: MfaCodeFactor, code: String, rememberDevice: Bool?
  ) async throws -> SignInStep {
    try step("verify_mfa_code \(factor.rawValue) \(code) \(rememberDevice == true)")
  }

  func verifyMfaWebAuthn(
    challengeToken: String, rememberDevice: Bool?, anchor: PresentationAnchor?
  ) async throws -> SignInStep {
    try step("verify_mfa_webauthn \(rememberDevice == true)")
  }

  func sendMfaEmailCode(challengeToken: String, language: String?) async throws {
    _ = try step("send_mfa_email_code")
  }

  func enrollTotp(enrollmentToken: String, code: String, label: String?) async throws
    -> SignInStep
  {
    try step("enroll_totp \(code) \(label ?? "-")")
  }

  func enrollWebAuthn(enrollmentToken: String, label: String?, anchor: PresentationAnchor?)
    async throws -> SignInStep
  {
    try step("enroll_webauthn \(label ?? "-")")
  }

  /// What the browser sheet returns to, and what it throws instead.
  let sheetResult = Locked<DirectSignInResult?>(nil)
  let sheetError = Locked<(any Error & Sendable)?>(nil)

  private func sheet(_ call: String) throws -> DirectSignInResult {
    made.withLock { $0.append(call) }

    if let error = sheetError.current {
      throw error
    }

    return try sheetResult.current ?? .step(step("-"))
  }

  func signInWithSso(
    connectionID: String, type: SsoType, returnURL: URL, organization: String?, language: String?,
    anchor: PresentationAnchor?
  ) async throws -> DirectSignInResult {
    try sheet("sso \(connectionID) \(returnURL.absoluteString)")
  }

  func signInWithSocial(
    provider: String, returnURL: URL, organization: String?, language: String?,
    anchor: PresentationAnchor?
  ) async throws -> DirectSignInResult {
    try sheet("social \(provider) \(returnURL.absoluteString)")
  }

  func signInWithPasskey(organization: String?, anchor: PresentationAnchor?) async throws
    -> SignInStep
  {
    if let error = sheetError.current {
      made.withLock { $0.append("passkey") }

      throw error
    }

    return try step("passkey")
  }

  /// The passkey offers from the email field: each waits until the test answers it, or it is
  /// cancelled.
  let autoFill = AutoFillStub()

  func signInWithPasskeyFromAutoFill(organization: String?, anchor: PresentationAnchor?)
    async throws -> SignInStep
  {
    try await autoFill.wait()
  }

  func completeProfile(
    completionToken: String, firstName: String?, lastName: String?,
    profile: [String: SignupAnswer]?
  ) async throws -> SignInStep {
    try step("complete_profile \(firstName ?? "-")")
  }

  func getSnapshot() async -> SessionSnapshot {
    snapshot.current
  }

  /// Whether waiting for a restore in flight holds until the test lets it settle, and how many
  /// times the form waited.
  let holdRestore = Locked(false)
  let restoreWaits = Locked(0)
  private let restoreGate = HeldCall()

  func restoreSettled() async {
    restoreWaits.withLock { $0 += 1 }

    if holdRestore.current {
      await restoreGate.wait()
    }
  }

  /// Let a held restore settle on `settled`.
  func settleRestore(_ settled: SessionSnapshot) async {
    snapshot.withLock { $0 = settled }
    await restoreGate.open()
  }

  /// What reading an invitation answers, or throws; each read is counted.
  let invitation = Locked<InvitationInfo?>(nil)
  let invitationError = Locked<CanopyError?>(nil)
  let invitationReads = Locked(0)
  /// What accepting answers, or throws, and what each acceptance sent.
  let accepted = Locked<AcceptedInvitation?>(nil)
  let acceptError = Locked<CanopyError?>(nil)
  let acceptances = Locked<[String]>([])
  let signOuts = Locked(0)
  /// The streams `changes()` handed out, and how many of them ended.
  let changeStreams = Locked<[AsyncStream<Void>.Continuation]>([])
  let endedStreams = Locked(0)

  func getInvitation(token: String) async throws -> InvitationInfo {
    invitationReads.withLock { $0 += 1 }

    if let error = invitationError.current {
      throw error
    }

    guard let invitation = invitation.current else {
      throw CanopyError.refused(
        code: "invite.invalid", description: nil, status: 400, retryAfterSeconds: nil,
        details: nil)
    }

    return invitation
  }

  func acceptInvitation(
    token: String, firstName: String?, lastName: String?, profile: [String: SignupAnswer]?,
    password: String?, language: String?
  ) async throws -> AcceptedInvitation {
    let answers = (profile ?? [:]).keys.sorted().joined(separator: ",")

    acceptances.withLock {
      $0.append(
        "\(token) \(firstName ?? "-") \(lastName ?? "-") [\(profile == nil ? "-" : answers)] "
          + "\(password ?? "-")")
    }

    if let error = acceptError.current {
      throw error
    }

    return try accepted.current ?? FormFixtures.accepted()
  }

  func signOut() async throws {
    signOuts.withLock { $0 += 1 }
    snapshot.withLock {
      $0 = SessionSnapshot(status: .signedOut, claims: nil, identity: nil, error: nil)
    }
  }

  func changes() async -> AsyncStream<Void> {
    let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let ended = endedStreams

    continuation.onTermination = { _ in
      ended.withLock { $0 += 1 }
    }
    changeStreams.withLock { $0.append(continuation) }

    return stream
  }

  /// Tell every follower the session changed.
  func sessionChanged() {
    for continuation in changeStreams.current {
      continuation.yield()
    }
  }
}

/// Holds a call until the test opens it.
actor HeldCall {
  private var opened = false
  private var waiting: [CheckedContinuation<Void, Never>] = []

  func wait() async {
    if opened {
      return
    }

    await withCheckedContinuation { waiting.append($0) }
  }

  func open() {
    opened = true

    for continuation in waiting {
      continuation.resume()
    }

    waiting = []
  }
}

/// The passkey offer from the email field, held until the test answers it: counts the offers
/// started and those cancelled.
actor AutoFillStub {
  private(set) var started = 0
  private(set) var cancelled = 0
  private var pending: CheckedContinuation<SignInStep, any Error>?

  /// Whether an offer waits.
  var waiting: Bool { pending != nil }

  func wait() async throws -> SignInStep {
    started += 1

    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { pending = $0 }
    } onCancel: {
      Task { await self.cancel() }
    }
  }

  /// Answer the offer that waits as the system would: a passkey picked, or a refusal.
  func answer(_ result: Result<SignInStep, any Error>) {
    pending?.resume(with: result)
    pending = nil
  }

  private func cancel() {
    guard let pending else {
      return
    }

    cancelled += 1
    pending.resume(throwing: CancellationError())
    self.pending = nil
  }
}

/// The model's own rules: one request at a time, refusals kept on the screen, and the first load.
@MainActor
@Suite("Sign-in model")
struct SignInModelTests {
  private final class Outcomes {
    var failed: [CanopyError] = []
    var signedIn: [String] = []
  }

  private func model(_ calls: StubCalls, _ outcomes: Outcomes = Outcomes()) -> SignInModel {
    SignInModel(
      calls: calls, platform: FormPlatform(passkeys: false, webAuthn: true),
      deviceLanguages: ["en"],
      onOutcome: { outcome in
        if case .failed(let error) = outcome {
          outcomes.failed.append(error)
        }
      })
  }

  @Test("a second press while a request is out does nothing")
  func busyRefusesSecondPress() async throws {
    let calls = StubCalls(holdSignIn: true)
    let model = model(calls)

    await model.load()
    model.fields = FormFields(email: "ada@example.test", password: "secret")

    let first = Task { await model.signInWithPassword() }

    while calls.counts.current.signIns == 0 {
      await Task.yield()
    }

    #expect(model.busy)

    await model.signInWithPassword()

    #expect(calls.counts.current.signIns == 1)

    await calls.release()
    await first.value

    #expect(calls.counts.current.signIns == 1)
    #expect(!model.busy)
    #expect(model.state?.screen == .mfaChallenge)
  }

  @Test("a request that got no answer keeps the screen and says the person is offline")
  func unreachableKeepsState() async throws {
    let calls = StubCalls()
    let model = model(calls)

    await model.load()
    calls.signInError.withLock { $0 = StubCalls.unreachable }
    model.fields = FormFields(email: "ada@example.test", password: "secret")

    let before = try #require(model.state)

    await model.signInWithPassword()

    let words = try #require(model.words)

    #expect(model.state?.page == before.page)
    #expect(model.state?.alert == FormMessage(tone: .error, text: words.get(.commonOffline)))
    #expect(model.fields.email == "ada@example.test")
    #expect(model.fields.password.isEmpty)
  }

  @Test("a failed first load shows the built-in English and Try again loads the form")
  func failedLoadAndRetry() async throws {
    let calls = StubCalls(configFailures: 1)
    let outcomes = Outcomes()
    let model = model(calls, outcomes)

    await model.load()

    guard case .failed(let failure) = model.phase else {
      Issue.record("expected the load to fail, got \(model.phase)")

      return
    }

    #expect(failure.message == FallbackWords.message)
    #expect(failure.retry == FallbackWords.retry)
    #expect(failure.error == StubCalls.unreachable)
    #expect(model.state == nil)

    await model.retry()

    #expect(model.phase == .ready)
    #expect(model.state == SignInState(.login(LoginPage(view: .password))))
    #expect(outcomes.failed.count == 1)
  }

  @Test("the failure is reported to the app once, however often Try again fails")
  func failedReportedOnce() async throws {
    let calls = StubCalls(configFailures: 3)
    let outcomes = Outcomes()
    let model = model(calls, outcomes)

    await model.load()
    await model.retry()
    await model.retry()

    #expect(calls.counts.current.config == 3)
    #expect(outcomes.failed.count == 1)

    await model.retry()

    #expect(model.phase == .ready)
    #expect(outcomes.failed.count == 1)
  }

  // MARK: - Opening, links, language and lookups

  private func ready(
    _ calls: StubCalls, configure: @escaping (inout [String: Any]) -> Void = { _ in },
    start: CanopySignInStart = .signIn
  ) async throws -> SignInModel {
    calls.configure = configure

    let model = SignInModel(
      calls: calls, start: start,
      options: CanopySignInOptions(returnURL: URL(string: "com.example.app:/sso")),
      platform: FormPlatform(passkeys: false, webAuthn: true), deviceLanguages: ["en"])

    await model.load()
    await model.lookupsSettled()

    return model
  }

  @Test("opened with a session held: the opening screen, who is signed in, no request made")
  func sessionHeldOnOpen() async throws {
    let calls = StubCalls()

    calls.snapshot.withLock {
      $0 = SessionSnapshot(
        status: .signedIn, claims: nil,
        identity: DirectIdentity(
          id: "00000000-0000-4000-8000-000000000001", email: "ada@example.test", firstName: "Ada",
          lastName: "Lovelace"), error: nil)
    }

    let model = try await ready(calls)

    #expect(model.phase == .ready)
    #expect(model.state == model.flow?.opening(.signIn))
    #expect(model.signedInEmail == "ada@example.test")
    #expect(calls.counts.current.signIns == 0)
    #expect(calls.counts.current.lookups.isEmpty)
    #expect(calls.counts.current.config == 1)
  }

  @Test("only the latest lookup's answer narrows the ways")
  func lookupLatestOnly() async throws {
    let calls = StubCalls()

    calls.heldLookups.withLock { $0 = ["first@example.test"] }
    calls.routes.withLock {
      $0["first@example.test"] = try? FormFixtures.route([
        "sso_available": false, "allowed_methods": ["sso"],
      ])
      $0["second@example.test"] = try? FormFixtures.route([
        "sso_available": false, "allowed_methods": ["password"],
      ])
    }

    let model = try await ready(calls) { $0["sso_login_enabled"] = true }

    model.fields.email = "first@example.test"

    let first = Task { await model.lookUp() }

    while !calls.counts.current.lookups.contains("first@example.test") {
      await Task.yield()
    }

    model.fields.email = "second@example.test"
    await model.lookUp()
    await calls.releaseLookups()
    await first.value

    guard case .login(let page)? = model.state?.page else {
      Issue.record("not on the sign-in screen: \(String(describing: model.state))")

      return
    }

    #expect(page.narrowing?.allowed == ["password"])
    #expect(model.state?.alert == nil)
  }

  @Test("leaving the email field with a new address looks it up once, and narrows")
  func emailLeftLooksUp() async throws {
    let calls = StubCalls()

    calls.routes.withLock {
      $0["wren@thornbury.test"] = try? FormFixtures.route([
        "sso_available": true, "allowed_methods": ["sso"],
      ])
    }

    let model = try await ready(calls) { $0["sso_login_enabled"] = true }

    model.fields.email = "wren@thornbury.test"
    model.perform(.leftEmail)
    await model.lookupsSettled()

    guard case .login(let page)? = model.state?.page else {
      Issue.record("not on the sign-in screen: \(String(describing: model.state))")

      return
    }

    #expect(page.view == .sso)
    #expect(calls.counts.current.lookups.filter { $0 == "wren@thornbury.test" }.count == 1)
    // The password the person goes on to type must not land in the plain-text Work email.
    #expect(model.content?.focus == .button(.continueWithSso))
  }

  @Test("leaving the email field with the address last looked up does not ask again")
  func emailLeftUnchanged() async throws {
    let calls = StubCalls()
    let model = try await ready(calls)

    model.fields.email = "ada@example.test"
    model.perform(.leftEmail)
    await model.lookupsSettled()
    model.perform(.leftEmail)
    model.fields.email = " ada@example.test "
    model.perform(.leftEmail)
    await model.lookupsSettled()

    #expect(calls.counts.current.lookups == ["ada@example.test"])
  }

  @Test("Use a different email brings the other ways back, with the address cleared")
  func differentEmailRestores() async throws {
    let calls = StubCalls()

    calls.routes.withLock {
      $0["ada@example.test"] = try? FormFixtures.route([
        "sso_available": false, "allowed_methods": ["email_otp"],
      ])
    }

    let model = try await ready(calls) { $0["email_otp_login_enabled"] = true }

    model.fields.email = "ada@example.test"
    await model.lookUp()

    guard case .login(let narrowed)? = model.state?.page else {
      Issue.record("not on the sign-in screen")

      return
    }

    #expect(narrowed.narrowing?.ruledOutShown == true)

    model.useDifferentEmail()
    await model.lookupsSettled()

    #expect(model.state == model.flow?.opening(.signIn))
    #expect(model.fields.email.isEmpty)
  }

  @Test("single sign-on, Continue with no sign-in found: said beside the field")
  func ssoContinueNotFound() async throws {
    let calls = StubCalls()
    let model = try await ready(calls) { $0["sso_login_enabled"] = true }

    model.showLogin(.sso)
    model.fields.email = "nobody@example.test"
    await model.continueWithSso()

    #expect(model.state == SignInState(.login(LoginPage(view: .sso, ssoNotFound: true))))
    #expect(calls.counts.current.lookups == ["nobody@example.test"])
  }

  @Test("a language change re-reads the words and keeps the screen and what was typed")
  func languageChangeKeepsState() async throws {
    let calls = StubCalls()
    let model = try await ready(calls) {
      $0["languages"] = ["en", "fr"]
      $0["default_language"] = "en"
    }

    model.showForgotPassword()
    model.fields.email = "ada@example.test"

    let before = model.state

    await model.changeLanguage(to: "fr")

    #expect(model.words?.text.language == "fr")
    #expect(model.state == before)
    #expect(model.fields.email == "ada@example.test")
    #expect(calls.counts.current.texts.last == "fr")
  }

  @Test("a verification link opens on the button to verify, without spending it")
  func verifyLinkValid() async throws {
    let calls = StubCalls()
    let model = try await ready(
      calls, start: .link(FormReplay.link("verify-email", "abc")))

    #expect(model.state == SignInState(.verifyEmail(VerifyEmailPage(token: "abc"))))
    #expect(calls.counts.current.linkChecks == 1)

    await model.verifyEmailLink()

    #expect(
      model.state == SignInState(.verifyEmail(VerifyEmailPage(token: "abc", outcome: .verified))))
  }

  @Test("a verification link already used opens on verified")
  func verifyLinkVerified() async throws {
    let calls = StubCalls()

    calls.verifyLink.withLock { $0 = .verified }

    let model = try await ready(calls, start: .link(FormReplay.link("verify-email", "abc")))

    #expect(
      model.state == SignInState(.verifyEmail(VerifyEmailPage(token: "abc", outcome: .already))))
  }

  @Test("a link with no token opens as not valid, asking nothing")
  func linkWithoutToken() async throws {
    let calls = StubCalls()
    let model = try await ready(
      calls, start: .link(try #require(URL(string: "https://app.example.test/reset-password"))))

    #expect(
      model.state
        == SignInState(.resetPassword(ResetPasswordPage(token: "", outcome: .refused(.invalid)))))
    #expect(calls.counts.current.linkChecks == 0)
  }

  @Test("an expired reset link opens on why, with a new link offered")
  func resetLinkExpired() async throws {
    let calls = StubCalls()

    calls.resetLink.withLock { $0 = .expired }

    let model = try await ready(calls, start: .link(FormReplay.link("reset-password", "abc")))

    #expect(
      model.state
        == SignInState(.resetPassword(ResetPasswordPage(token: "abc", outcome: .refused(.expired))))
    )
  }

  // MARK: - The browser's own checks, before anything is sent

  private func field(_ model: SignInModel, _ key: FieldKey, submit: FormAction? = nil) throws
    -> FieldBlock
  {
    let content = try #require(model.content)
    var blocks = content.blocks
    var found: [FieldBlock] = []

    while let block = blocks.first {
      blocks.removeFirst()

      switch block {
      case .field(let field), .codeField(let field):
        found.append(field)
      case .disclosure(let inner):
        blocks += inner.blocks
      case .group(let group):
        blocks += group.blocks
      default:
        break
      }
    }

    return try #require(found.first { $0.key == key && (submit == nil || $0.submit == submit) })
  }

  private func signupField(_ model: SignInModel, _ key: FieldKey) throws -> SignupFieldBlock {
    let content = try #require(model.content)
    let found = content.blocks.flatMap { block -> [SignupFieldBlock] in
      switch block {
      case .signupField(let field):
        return [field]
      case .pair(let first, let second):
        return [first, second]
      default:
        return []
      }
    }

    return try #require(found.first { $0.key == key })
  }

  private func words(_ model: SignInModel, _ key: WordingKey) throws -> String {
    try #require(model.words).get(key)
  }

  @Test("password view, email empty: marked required and focused, nothing sent")
  func emailEmpty() async throws {
    let calls = StubCalls()
    let model = try await ready(calls)

    model.fields.password = "secret"
    await model.signInWithPassword()

    #expect(calls.counts.current.signIns == 0)
    #expect(try field(model, .email).error == words(model, .fieldsRequired))
    #expect(model.content?.focus == .field(.email))
    #expect(model.fields.password == "secret")
  }

  @Test("password view, email not valid: marked and focused, nothing sent")
  func emailNotValid() async throws {
    let calls = StubCalls()
    let model = try await ready(calls)

    for typed in ["ada", "ada@", "@example.test", "ada @example.test"] {
      model.fields = FormFields(email: typed, password: "secret")
      await model.signInWithPassword()

      #expect(calls.counts.current.signIns == 0, "sent \(typed)")
      #expect(try field(model, .email).error == words(model, .fieldsFormat), "for \(typed)")
    }

    #expect(model.content?.focus == .field(.email))
  }

  @Test("password view, an address with spaces around it is taken, as the browser trims it")
  func emailTrimmed() async throws {
    let calls = StubCalls()
    let model = try await ready(calls)

    model.fields = FormFields(email: " ada@example.test ", password: "secret")
    await model.signInWithPassword()

    #expect(calls.counts.current.signIns == 1)
  }

  @Test("password view, password empty: marked and focused, the email left alone")
  func passwordEmpty() async throws {
    let calls = StubCalls()
    let model = try await ready(calls)

    model.fields.email = "ada@example.test"
    await model.signInWithPassword()

    #expect(calls.counts.current.signIns == 0)
    #expect(try field(model, .password).error == words(model, .fieldsRequired))
    #expect(try field(model, .email).error == nil)
    #expect(model.content?.focus == .field(.password))
  }

  @Test("password view, both empty: both marked, the first focused")
  func bothEmpty() async throws {
    let calls = StubCalls()
    let model = try await ready(calls)

    await model.signInWithPassword()

    #expect(try field(model, .email).error == words(model, .fieldsRequired))
    #expect(try field(model, .password).error == words(model, .fieldsRequired))
    #expect(model.content?.focus == .field(.email))
  }

  @Test("a mark goes once the inputs pass")
  func markCleared() async throws {
    let calls = StubCalls()
    let model = try await ready(calls)

    await model.signInWithPassword()
    model.fields = FormFields(email: "ada@example.test", password: "secret")
    await model.signInWithPassword()

    #expect(model.state?.invalid == [])
    #expect(calls.counts.current.signIns == 1)
  }

  @Test("emailed code, email not valid, and the code empty")
  func codeInputs() async throws {
    let calls = StubCalls()
    let model = try await ready(calls) {
      $0["password_login_enabled"] = false
      $0["email_otp_login_enabled"] = true
    }

    model.fields.email = "ada"
    await model.requestCode()

    #expect(try field(model, .email).error == words(model, .fieldsFormat))

    model.fields.email = "ada@example.test"
    await model.requestCode()
    await model.submitCode()

    #expect(try field(model, .code).error == words(model, .fieldsRequired))
    #expect(try field(model, .email).error == nil)
    #expect(model.content?.focus == .field(.code))
  }

  @Test("single sign-on, work email not valid: only the work email marked, nothing asked")
  func ssoEmailNotValid() async throws {
    let calls = StubCalls()
    let model = try await ready(calls) { $0["sso_login_enabled"] = true }

    model.showLogin(.sso)
    model.fields.email = "ada"
    await model.continueWithSso()

    #expect(calls.counts.current.lookups.isEmpty)
    #expect(try field(model, .email, submit: .continueWithSso).error == words(model, .fieldsFormat))
    #expect(try field(model, .email, submit: .signInWithSsoRecoveryCode).error == nil)
  }

  @Test("single sign-on, recovery code empty: marked in the recovery form")
  func ssoRecoveryEmpty() async throws {
    let calls = StubCalls()
    let model = try await ready(calls) { $0["sso_login_enabled"] = true }

    model.showLogin(.sso)
    model.toggleSsoRecovery()
    model.fields.email = "ada@example.test"
    await model.signInWithSsoRecoveryCode()

    #expect(try field(model, .code).error == words(model, .fieldsRequired))
    #expect(try field(model, .email, submit: .continueWithSso).error == nil)
  }

  @Test("sign up, required fields empty: each marked by its kind, the first focused")
  func signUpRequiredEmpty() async throws {
    let calls = StubCalls()
    let model = try await ready(calls) {
      $0["allow_self_signup"] = true
      $0["signup_fields"] = [
        ["key": "first_name", "type": "built_in", "required": true],
        ["key": "last_name", "type": "built_in", "required": false],
        ["key": "email", "type": "built_in", "required": true],
        ["key": "password", "type": "built_in", "required": true],
        [
          "key": "team", "type": "dropdown", "required": true, "label": "Team",
          "person_can_see": true, "choices": [["value": "eng", "label": "Engineering"]],
        ],
        [
          "key": "seats", "type": "number", "required": true, "label": "Seats",
          "person_can_see": true, "min": 1, "max": 9,
        ],
        [
          "key": "about", "type": "long_text", "required": false, "label": "About",
          "person_can_see": true,
        ],
        [
          "key": "terms", "type": "checkbox", "required": true, "label": "Terms",
          "person_can_see": true,
        ],
      ]
    }

    model.open(.signUp)
    model.fields.email = "ada@example.test"
    model.fields.profile = ["terms": "false"]
    await model.submitSignUp()

    #expect(try signupField(model, .firstName).error == words(model, .fieldsRequired))
    #expect(try signupField(model, .lastName).error == nil)
    #expect(try field(model, .email).error == nil)
    #expect(try field(model, .password).error == words(model, .fieldsRequired))
    #expect(try signupField(model, .profile("team")).error == words(model, .fieldsRequiredChoice))
    #expect(try signupField(model, .profile("seats")).error == words(model, .fieldsRequired))
    #expect(try signupField(model, .profile("seats")).note == nil)
    #expect(try signupField(model, .profile("about")).error == nil)
    #expect(try signupField(model, .profile("terms")).error == words(model, .fieldsRequiredCheck))
    #expect(model.content?.focus == .field(.firstName))
    #expect(model.state?.page == .register(RegisterPage()))
  }

  @Test("confirm the email, code empty")
  func verifyCodeEmpty() async throws {
    let calls = StubCalls()
    let model = try await ready(calls)

    model.fields.email = "ada@example.test"
    calls.signInStep.withLock { $0 = .verifyEmail(email: "ada@example.test") }
    model.fields.password = "secret"
    await model.signInWithPassword()

    guard case .verifyFirst? = model.state?.page else {
      Issue.record("not on the screen that takes the code: \(String(describing: model.state))")

      return
    }

    await model.verifyEmailCode()

    #expect(try field(model, .code).error == words(model, .fieldsRequired))
  }

  @Test("forgot password, email empty")
  func forgotEmailEmpty() async throws {
    let calls = StubCalls()
    let model = try await ready(calls)

    model.showForgotPassword()
    await model.requestPasswordReset()

    #expect(model.state?.page == .forgotPassword)
    #expect(try field(model, .email).error == words(model, .fieldsRequired))
  }

  @Test("reset by code, the code and both passwords empty")
  func resetCodeEmpty() async throws {
    let calls = StubCalls()
    let model = try await ready(calls)

    model.showForgotPassword()
    model.fields.email = "ada@example.test"
    await model.requestPasswordReset()
    await model.resetPasswordWithCode()

    #expect(try field(model, .code).error == words(model, .fieldsRequired))
    #expect(try field(model, .password).error == words(model, .fieldsRequired))
    #expect(try field(model, .confirmPassword).error == words(model, .fieldsRequired))
    #expect(model.content?.focus == .field(.code))
    #expect(model.state?.alert == nil)
  }

  /// The reset-by-code screen for Ada, with the code and two passwords typed.
  private func resetCodeTyped(_ calls: StubCalls, confirm: String = "new-secret") async throws
    -> SignInModel
  {
    let model = try await ready(calls)

    model.showForgotPassword()
    model.fields.email = "ada@example.test"
    await model.requestPasswordReset()
    model.fields.code = "123456"
    model.fields.password = "new-secret"
    model.fields.confirmPassword = confirm

    return model
  }

  @Test("reset by code, two passwords that differ: nothing sent, the code kept, New password next")
  func resetCodeMismatch() async throws {
    let calls = StubCalls()
    let model = try await resetCodeTyped(calls, confirm: "other-secret")

    await model.resetPasswordWithCode()

    #expect(calls.resets.current == 0)
    #expect(model.state?.alert?.text == (try words(model, .resetPasswordMismatch)))
    #expect(try field(model, .confirmPassword).error != nil)
    #expect(model.fields.code == "123456")
    #expect(model.fields.password.isEmpty)
    #expect(model.fields.confirmPassword.isEmpty)
    #expect(model.content?.focus == .field(.password))
  }

  @Test(
    "reset by code, a refusal not about the code: the code kept, the passwords asked again",
    arguments: ["auth.password_breached", "request.rate_limited", "request.validation_failed"])
  func resetCodeKeptOnRefusal(_ code: String) async throws {
    let calls = StubCalls()
    let model = try await resetCodeTyped(calls)

    calls.resetError.withLock { $0 = StubCalls.refusal(code) }
    await model.resetPasswordWithCode()

    #expect(calls.resets.current == 1)
    #expect(model.fields.code == "123456")
    #expect(model.fields.password.isEmpty)
    #expect(model.fields.confirmPassword.isEmpty)
  }

  @Test("reset by code, the code refused: the code forgotten with the passwords, and focused")
  func resetCodeRefused() async throws {
    let calls = StubCalls()
    let model = try await resetCodeTyped(calls)

    calls.resetError.withLock { $0 = StubCalls.refusal("auth.reset_code_invalid") }
    await model.resetPasswordWithCode()

    #expect(model.fields.code.isEmpty)
    #expect(model.fields.password.isEmpty)
    #expect(model.state?.alert?.text == (try words(model, .formResetCodeInvalid)))
    #expect(model.content?.focus == .field(.code))
  }

  @Test("a mark the input checks left goes when its field is edited, and only that one")
  func inputMarkGoesOnEdit() async throws {
    let calls = StubCalls()
    let model = try await ready(calls)

    model.showForgotPassword()
    model.fields.email = "ada@example.test"
    await model.requestPasswordReset()
    await model.resetPasswordWithCode()

    #expect(try field(model, .code).error != nil)

    model.fields.code = "1"

    #expect(try field(model, .code).error == nil)
    #expect(try field(model, .password).error == words(model, .fieldsRequired))
    #expect(try field(model, .confirmPassword).error == words(model, .fieldsRequired))
  }

  @Test("an address the input checks refused is unmarked as it is corrected")
  func emailMarkGoesOnEdit() async throws {
    let calls = StubCalls()
    let model = try await ready(calls)

    model.showForgotPassword()
    model.fields.email = "ada"
    await model.requestPasswordReset()

    #expect(try field(model, .email).error != nil)

    model.fields.email = "ada@"

    #expect(try field(model, .email).error == nil)
  }

  @Test("an error the API gave stays while the field is edited, until the form is sent again")
  func refusalStaysOnEdit() async throws {
    let calls = StubCalls()
    let model = try await resetCodeTyped(calls)

    calls.resetError.withLock { $0 = StubCalls.refusal("auth.password_breached") }
    await model.resetPasswordWithCode()
    model.fields.password = "another"

    #expect(try field(model, .password).error != nil)
  }

  @Test("reset by link, the second password empty")
  func resetLinkConfirmEmpty() async throws {
    let calls = StubCalls()
    let model = try await ready(calls, start: .link(FormReplay.link("reset-password", "abc")))

    model.fields.password = "new-secret"
    await model.resetPasswordWithLink()

    #expect(try field(model, .confirmPassword).error == words(model, .fieldsRequired))
    #expect(try field(model, .password).error == nil)
    #expect(model.content?.focus == .field(.confirmPassword))
  }

  // MARK: - After the first step

  private static let ada = DirectIdentity(
    id: "00000000-0000-4000-8000-000000000001", email: "ada@example.test", firstName: "Ada",
    lastName: "Lovelace")

  private static func signedIn(codes: [String]? = nil) -> SignInStep {
    .signedIn(identity: ada, mfaEnrollmentPending: nil, recoveryCodes: codes, deviceRemembered: nil)
  }

  private static func held(codes: [String]? = nil) throws -> SignInStep {
    .profileCompletionRequired(
      completionToken: "hold",
      fields: try JSONDecoder().decode(
        [SignupField].self,
        from: JSONSerialization.data(withJSONObject: [
          [
            "key": "company", "type": "short_text", "required": true, "label": "Company",
            "person_can_see": true,
          ]
        ])), expiresAt: "", identity: ada, recoveryCodes: codes)
  }

  private static func enrolment() throws -> SignInStep {
    .mfaEnrollmentRequired(
      enrollmentToken: "enrol", factors: ["totp"],
      totp: try JSONDecoder().decode(
        MfaEnrollmentTotp.self,
        from: JSONSerialization.data(withJSONObject: [
          "otpauth_uri": "otpauth://totp/x?secret=KEY", "manual_entry_key": "KEY",
        ])), identity: ada)
  }

  /// A model signed in with a password whose answer is `first`.
  private func after(
    _ first: SignInStep, _ calls: StubCalls = StubCalls(), days: Int = 0,
    outcomes: Outcomes = Outcomes()
  ) async throws -> (SignInModel, StubCalls) {
    calls.signInStep.withLock { $0 = first }
    calls.configure = { $0["mfa_trusted_device_days"] = days }

    let model = SignInModel(
      calls: calls, platform: FormPlatform(passkeys: false, webAuthn: true),
      deviceLanguages: ["en"],
      onOutcome: { outcome in
        if case .signedIn(let identity, _) = outcome {
          outcomes.signedIn.append(identity.email)
        }
      })

    await model.load()
    model.fields = FormFields(email: "ada@example.test", password: "secret")
    await model.signInWithPassword()

    return (model, calls)
  }

  private static let challenge = SignInStep.mfaRequired(
    challengeToken: "challenge", factors: ["totp", "email_otp", "recovery_code"], expiresAt: "",
    identity: ada)

  @Test("second factor, signed in after the code, with Remember this device sent when ticked")
  func challengeSignedIn() async throws {
    let outcomes = Outcomes()
    let (model, calls) = try await after(Self.challenge, days: 30, outcomes: outcomes)

    calls.nextStep.withLock { $0 = Self.signedIn() }
    model.fields.code = "123456"
    model.fields.rememberDevice = true
    await model.verifyMfaCode()

    #expect(calls.made.current == ["verify_mfa_code totp 123456 true"])
    #expect(model.state == SignInState(.signedIn(identity: Self.ada)))
    #expect(outcomes.signedIn == ["ada@example.test"])
  }

  /// The refusals a step held partway answers with when something changed meanwhile, as the
  /// web form takes them: the refusal's sentence on the same step, except a person removed from
  /// the Environment at the profile, who signs in again.
  nonisolated static let heldRefusals: [(code: String, status: Int, retry: Double?)] = [
    ("auth.organization_membership_required", 403, nil),
    ("organization.staff_entry_refused", 403, nil),
    ("auth.account_deactivated", 401, nil),
    ("request.rate_limited", 429, 60),
    ("request.validation_failed", 400, nil),
  ]

  @Test("held step refused: the refusal's sentence on the step", arguments: heldRefusals)
  func heldStepRefused(_ refusal: (code: String, status: Int, retry: Double?)) async throws {
    let refused = CanopyError.refused(
      code: refusal.code, description: nil, status: refusal.status,
      retryAfterSeconds: refusal.retry, details: nil)

    let (challenge, challengeCalls) = try await after(Self.challenge)

    challengeCalls.stepError.withLock { $0 = refused }
    challenge.fields.code = "123456"
    await challenge.verifyMfaCode()

    guard case .mfaChallenge(let page)? = challenge.state?.page else {
      Issue.record("left the challenge on \(refusal.code)")

      return
    }

    #expect(page.fieldError && !page.ended)
    #expect(challenge.state?.alert == challenge.flow?.refusal(refused))

    let (enrol, enrolCalls) = try await after(try Self.enrolment())

    enrolCalls.stepError.withLock { $0 = refused }
    enrol.fields.code = "123456"
    await enrol.enrollTotp()

    guard case .mfaEnroll(let enrolPage)? = enrol.state?.page else {
      Issue.record("left the setup on \(refusal.code)")

      return
    }

    #expect(!enrolPage.expired)
    #expect(enrol.state?.alert == enrol.flow?.refusal(refused))

    let (profile, profileCalls) = try await after(try Self.held())

    profileCalls.stepError.withLock { $0 = refused }
    profile.fields.profile = ["company": "Analytical Engines"]
    await profile.completeProfile()

    if refusal.code == "auth.account_deactivated" {
      #expect(profile.state?.page == profile.flow?.opening(.signIn).page)
    } else {
      guard case .finishProfile? = profile.state?.page else {
        Issue.record("left the profile on \(refusal.code)")

        return
      }
    }

    #expect(profile.state?.alert == profile.flow?.refusal(refused))
  }

  @Test("second factor, code empty: marked, nothing sent")
  func challengeCodeEmpty() async throws {
    let (model, calls) = try await after(Self.challenge)

    await model.verifyMfaCode()

    #expect(calls.made.current.isEmpty)
    #expect(model.state?.invalid.map(\.key) == [.code])
  }

  @Test("second factor, wrong code: the field marked and the refusal, the challenge kept")
  func challengeWrongCode() async throws {
    let (model, calls) = try await after(Self.challenge)

    calls.stepError.withLock {
      $0 = .refused(
        code: "mfa.totp_code_invalid", description: nil, status: 401, retryAfterSeconds: nil,
        details: nil)
    }
    model.fields.code = "000000"
    await model.verifyMfaCode()

    guard case .mfaChallenge(let page)? = model.state?.page else {
      Issue.record("left the challenge")

      return
    }

    #expect(page.fieldError)
    #expect(model.state?.alert?.text == model.words?.text.refusals["mfa.totp_code_invalid"])
  }

  @Test("second factor, locked: the challenge ends")
  func challengeLockedEnds() async throws {
    let (model, calls) = try await after(Self.challenge)

    calls.stepError.withLock {
      $0 = .refused(
        code: "mfa.challenge_locked", description: nil, status: 401, retryAfterSeconds: nil,
        details: nil)
    }
    model.fields.code = "000000"
    await model.verifyMfaCode()

    guard case .mfaChallenge(let page)? = model.state?.page else {
      Issue.record("left the challenge")

      return
    }

    #expect(page.ended)
    #expect(model.state?.alert?.text == model.words?.get(.mfaChallengeLocked))
  }

  @Test("second factor, choosing the emailed code, sending it, then the code")
  func challengeEmailCode() async throws {
    let (model, calls) = try await after(Self.challenge)

    model.chooseFactor(.emailOtp)
    await model.sendMfaEmailCode()

    guard case .mfaChallenge(let page)? = model.state?.page else {
      Issue.record("left the challenge")

      return
    }

    #expect(page.active == .emailOtp)
    #expect(page.emailOtpSent)
    #expect(model.content?.focus == .field(.code))

    model.fields.code = "12345678"
    await model.verifyMfaCode()

    #expect(
      calls.made.current == ["send_mfa_email_code", "verify_mfa_code email_otp 12345678 false"])
  }

  @Test("set up, signed in after the first code, through the recovery codes")
  func enrolmentSignedIn() async throws {
    let outcomes = Outcomes()
    let (model, calls) = try await after(try Self.enrolment(), outcomes: outcomes)

    #expect(model.fields.factorLabel == model.words?.get(.mfaEnrollTotpDefaultName))

    calls.nextStep.withLock { $0 = Self.signedIn(codes: ["AAAA-BBBB"]) }
    model.fields.code = "123456"
    await model.enrollTotp()

    #expect(
      calls.made.current == [
        "enroll_totp 123456 \(model.words?.get(.mfaEnrollTotpDefaultName) ?? "")"
      ])

    guard case .mfaEnrollmentCodes? = model.state?.page else {
      Issue.record("the codes were not shown: \(String(describing: model.state))")

      return
    }

    #expect(outcomes.signedIn.isEmpty)

    await model.acknowledgeRecoveryCodes()

    guard case .mfaEnrollmentCodes(let unticked)? = model.state?.page else {
      Issue.record("moved on with the box unticked")

      return
    }

    #expect(unticked.ackError)
    #expect(outcomes.signedIn.isEmpty)

    model.fields.acknowledged = true
    await model.acknowledgeRecoveryCodes()

    #expect(model.state == SignInState(.signedIn(identity: Self.ada)))
    #expect(outcomes.signedIn == ["ada@example.test"])
  }

  @Test("set up, the factor's name empty: marked, nothing sent")
  func enrolmentNameEmpty() async throws {
    let (model, calls) = try await after(try Self.enrolment())

    model.fields.factorLabel = ""
    model.fields.code = "123456"
    await model.enrollTotp()

    #expect(calls.made.current.isEmpty)
    #expect(model.state?.invalid.map(\.key) == [.factorLabel])
  }

  @Test("set up, code rejected: the refusal, the same key")
  func enrolmentCodeRejected() async throws {
    let (model, calls) = try await after(try Self.enrolment())
    let before = model.state

    calls.stepError.withLock {
      $0 = .refused(
        code: "mfa.totp_code_invalid", description: nil, status: 400, retryAfterSeconds: nil,
        details: nil)
    }
    model.fields.code = "000000"
    await model.enrollTotp()

    #expect(model.state?.page == before?.page)
    #expect(model.state?.alert?.text == model.words?.text.refusals["mfa.totp_code_invalid"])
  }

  @Test("set up, expired: only the way back")
  func enrolmentExpired() async throws {
    let (model, calls) = try await after(try Self.enrolment())

    calls.stepError.withLock {
      $0 = .refused(
        code: "mfa.enrollment_token_invalid", description: nil, status: 401,
        retryAfterSeconds: nil, details: nil)
    }
    model.fields.code = "000000"
    await model.enrollTotp()

    guard case .mfaEnroll(let page)? = model.state?.page else {
      Issue.record("left the setup")

      return
    }

    #expect(page.expired)
  }

  @Test("set up, no authenticator app opened: said, and gone once one opens")
  func enrolmentNoApp() async throws {
    let (model, _) = try await after(try Self.enrolment())

    model.authenticatorOpened(false)

    guard case .mfaEnroll(let page)? = model.state?.page else {
      Issue.record("left the setup")

      return
    }

    #expect(page.appNotOpened)

    model.authenticatorOpened(true)

    guard case .mfaEnroll(let opened)? = model.state?.page else {
      Issue.record("left the setup")

      return
    }

    #expect(!opened.appNotOpened)
  }

  @Test("finish your profile, signed in after the answers")
  func profileSignedIn() async throws {
    let outcomes = Outcomes()
    let (model, calls) = try await after(try Self.held(), outcomes: outcomes)

    model.fields.profile = ["company": "Analytical Engines"]
    await model.completeProfile()

    #expect(calls.made.current == ["complete_profile -"])
    #expect(outcomes.signedIn == ["ada@example.test"])
  }

  @Test("finish your profile, a required answer empty: marked, nothing sent")
  func profileAnswerEmpty() async throws {
    let (model, calls) = try await after(try Self.held())

    await model.completeProfile()

    #expect(calls.made.current.isEmpty)
    #expect(model.state?.invalid.map(\.key) == [.profile("company")])
  }

  @Test("finish your profile, after the recovery codes of a factor set up on the way")
  func profileAfterCodes() async throws {
    let (model, _) = try await after(try Self.held(codes: ["AAAA-BBBB"]))

    model.fields.acknowledged = true
    await model.acknowledgeRecoveryCodes()

    guard case .finishProfile(let page)? = model.state?.page else {
      Issue.record("not on the profile: \(String(describing: model.state))")

      return
    }

    #expect(page.hold.recoveryCodes == nil)
  }

  @Test("finish your profile, changed meanwhile: said, the hold kept")
  func profileChangedMeanwhile() async throws {
    let (model, calls) = try await after(try Self.held())

    calls.stepError.withLock {
      $0 = .refused(
        code: "version_mismatch", description: nil, status: 409, retryAfterSeconds: nil,
        details: nil)
    }
    model.fields.profile = ["company": "Analytical Engines"]
    await model.completeProfile()

    guard case .finishProfile? = model.state?.page else {
      Issue.record("left the profile")

      return
    }

    #expect(model.state?.alert?.text == model.words?.get(.profileChanged))
  }

  @Test("finish your profile, expired: signing in again, with the address filled in")
  func profileExpired() async throws {
    let (model, calls) = try await after(try Self.held())

    calls.stepError.withLock {
      $0 = .refused(
        code: "auth.profile_completion_invalid", description: nil, status: 401,
        retryAfterSeconds: nil, details: nil)
    }
    model.fields.profile = ["company": "Analytical Engines"]
    await model.completeProfile()

    #expect(model.state?.page == model.flow?.opening(.signIn).page)
    #expect(model.state?.alert?.text == model.words?.get(.mfaChallengeExpired))
    #expect(model.fields.email == "ada@example.test")
  }

  @Test("finish your profile, Sign out: signing in again, with the address, nothing sent")
  func profileSignOut() async throws {
    let (model, calls) = try await after(try Self.held())

    model.signOutOfProfile()

    #expect(model.state == model.flow?.opening(.signIn))
    #expect(model.fields.email == "ada@example.test")
    #expect(calls.made.current.isEmpty)
  }
}
