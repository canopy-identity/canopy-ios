import Combine
import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// A stand-in for the client the account form reads through: the sample reads, failures and
/// holds set by the test, and every call made, by name.
final class AccountStubCalls: AccountCalls, @unchecked Sendable {
  /// The calls made, by name, with what each sent.
  let made = Locked<[String]>([])
  /// The languages and forms each text read asked for.
  let texts = Locked<[String]>([])
  /// How many first reads of the configuration fail before one succeeds.
  let configFailures: Locked<Int>
  /// What the reads of the security settings throw, if anything.
  let readError = Locked<CanopyError?>(nil)
  /// What each call that changes something throws, if anything.
  let changeError = Locked<CanopyError?>(nil)
  /// What one call throws, by its name, before `changeError` is asked.
  let refusals = Locked<[String: any Error]>([:])
  /// What a verified authenticator app, an added key and new recovery codes answer.
  let enrolledCodes = Locked<[String]>([])
  let keyIsSecondFactor = Locked(true)
  /// What the browser sheet of a link answers.
  let linkResult = Locked<DirectSignInResult?>(nil)
  /// What a profile save throws, once each, first first.
  let saveErrors = Locked<[CanopyError]>([])
  /// The security settings the reads answer.
  let overview: Locked<AccountOverview>
  /// The profile the reads answer; a save answers it with the version moved on.
  let profile: Locked<AccountProfile>
  /// The session the client holds.
  let snapshot = Locked(
    SessionSnapshot(status: .signedIn, claims: nil, identity: nil, error: nil))
  /// Whether a revoke waits until the test lets it answer.
  let holdRevoke = Locked(false)
  private let revokeGate = HeldCall()
  /// The call that changes something, by its name, that waits until the test lets it answer.
  let holdChange = Locked<String?>(nil)
  private let changeGate = HeldCall()
  /// The streams `changes()` handed out.
  let changeStreams = Locked<[AsyncStream<Void>.Continuation]>([])
  /// A change to the recorded configuration, set before the form loads.
  var configure: (inout [String: Any]) -> Void = { _ in }

  init(configFailures: Int = 0, overview: AccountOverview? = nil) throws {
    let read = try overview ?? AccountSamples.full()

    self.configFailures = Locked(configFailures)
    self.overview = Locked(read)
    self.profile = Locked(read.profile)
  }

  static func refusal(_ code: String, status: Int = 400, problems: [SignupFieldProblem] = [])
    -> CanopyError
  {
    .refused(
      code: code, description: nil, status: status, retryAfterSeconds: nil,
      details: problems.isEmpty ? nil : RefusalDetails(signupFields: problems))
  }

  static let unreachable = CanopyError.unreachable(
    url: URL(fileURLWithPath: "/v1/identity/account/security"), reason: "offline")

  private func record(_ call: String) {
    made.withLock { $0.append(call) }
  }

  func calls(_ name: String) -> [String] {
    made.current.filter { $0 == name || $0.hasPrefix("\(name) ") }
  }

  func releaseRevoke() async {
    await revokeGate.open()
  }

  /// Let the held change answer.
  func releaseChange() async {
    await changeGate.open()
  }

  func getConfig() async throws -> DirectAuthConfig {
    record("get_config")

    let fails = configFailures.withLock { left in
      defer { left = max(0, left - 1) }

      return left > 0
    }

    if fails {
      throw Self.unreachable
    }

    return try FormFixtures.config { config in
      // The recorded Environment names no phone app; the account form runs in one.
      config["native_passkeys_available"] = true
      configure(&config)
    }
  }

  func getText(language: String?, form: EmbeddedForm?) async throws -> DirectAuthText {
    texts.withLock { $0.append("\(language ?? "-") \(form?.rawValue ?? "-")") }

    return try FormFixtures.accountStandInText()
  }

  func getTheme() async throws -> DirectAuthTheme {
    try FormFixtures.theme()
  }

  func getSnapshot() async -> SessionSnapshot {
    snapshot.current
  }

  func start(url: URL?) async throws -> DirectSignInResult {
    record("start")
    snapshot.withLock {
      $0 = SessionSnapshot(status: .signedIn, claims: nil, identity: nil, error: nil)
    }

    return .step(
      .signedIn(
        identity: DirectIdentity(
          id: "1", email: AccountSamples.email, firstName: "Ada", lastName: "Lovelace"),
        mfaEnrollmentPending: nil, recoveryCodes: nil, deviceRemembered: nil))
  }

  func changes() async -> AsyncStream<Void> {
    let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))

    changeStreams.withLock { $0.append(continuation) }

    return stream
  }

  /// Tell every follower the session changed to `status`.
  func sessionChanged(to status: SessionSnapshot.Status) {
    snapshot.withLock {
      $0 = SessionSnapshot(status: status, claims: nil, identity: nil, error: nil)
    }

    for continuation in changeStreams.current {
      continuation.yield()
    }
  }

  private func read<Value>(_ call: String, _ value: Value) throws -> Value {
    record(call)

    if let error = readError.current {
      throw error
    }

    return value
  }

  func getProfile() async throws -> AccountProfile {
    try read("get_profile", profile.current)
  }

  func getSecurity() async throws -> AccountSecurity {
    try read("get_security", overview.current.security)
  }

  func listMfaFactors() async throws -> [AccountFactor] {
    try read("list_mfa_factors", overview.current.factors)
  }

  func listTrustedDevices() async throws -> [TrustedDevice] {
    try read("list_trusted_devices", overview.current.devices)
  }

  func listSessions(page: Int?, take: Int?) async throws -> AccountSessionPage {
    let overview = overview.current

    return try read(
      "list_sessions",
      AccountSessionPage(
        sessions: overview.sessions,
        pagination: AccountSamples.decode([
          "page": 1, "take": 20, "item_count": overview.sessionsTotal, "page_count": 1,
          "has_previous_page": false, "has_next_page": false,
        ])))
  }

  func listLinkedAccounts() async throws -> [LinkedAccount] {
    try read("list_linked_accounts", overview.current.links)
  }

  func updateProfile(
    firstName: String?, lastName: String?, profile change: [String: SignupAnswer?]?, version: Int
  ) async throws -> AccountProfile {
    let keys = (change ?? [:]).keys.sorted().joined(separator: ",")

    record("update_profile \(firstName ?? "-") \(lastName ?? "-") [\(keys)] v\(version)")

    let refused = saveErrors.withLock { errors in
      errors.isEmpty ? nil : errors.removeFirst()
    }

    if let refused {
      throw refused
    }

    let saved = profile.current
    let next = try AccountSamples.profile {
      $0["first_name"] = firstName ?? saved.firstName
      $0["last_name"] = lastName ?? saved.lastName
      $0["version"] = saved.version + 1
    }

    profile.withLock { $0 = next }

    return next
  }

  private func change(_ call: String) async throws {
    record(call)

    let name = String(call.split(separator: " ").first ?? "")

    if holdChange.current == name {
      await changeGate.wait()
    }

    if let refusal = refusals.current[name] {
      throw refusal
    }

    if let error = changeError.current {
      throw error
    }
  }

  func changePassword(currentPassword: String, newPassword: String) async throws {
    try await change("change_password \(currentPassword) \(newPassword)")
  }

  func setPassword(_ newPassword: String) async throws {
    try await change("set_password \(newPassword)")
  }

  func requestEmailChange(newEmail: String, currentPassword: String?, language: String?)
    async throws
  {
    try await change(
      "request_email_change \(newEmail) \(currentPassword ?? "-") \(language ?? "-")")
  }

  func confirmEmailChange(code: String) async throws {
    try await change("confirm_email_change \(code)")
  }

  private func held(_ call: String) async throws -> StepUpHeld {
    try await change(call)

    return StepUpHeld(expiresAt: "2026-12-08T12:00:00.000Z")
  }

  func stepUpWithTotp(_ code: String) async throws -> StepUpHeld {
    try await held("step_up_totp \(code)")
  }

  func stepUpWithRecoveryCode(_ code: String) async throws -> StepUpHeld {
    try await held("step_up_recovery_code \(code)")
  }

  func stepUpWithPassword(_ password: String) async throws -> StepUpHeld {
    try await held("step_up_password \(password)")
  }

  func sendStepUpEmailCode(language: String?) async throws {
    try await change("send_step_up_email_code \(language ?? "-")")
  }

  func stepUpWithEmailCode(_ code: String) async throws -> StepUpHeld {
    try await held("step_up_email_code \(code)")
  }

  func stepUpWithPasskey() async throws -> StepUpHeld {
    try await held("step_up_passkey")
  }

  func clearStepUp() async {
    record("clear_step_up")
  }

  func startTotpEnrollment() async throws -> TotpEnrollmentStart {
    try await change("start_totp_enrollment")

    return try AccountSamples.decode([
      "enrollment_token": "e", "otpauth_uri": "otpauth://totp/Example:ada",
      "manual_entry_key": "K",
    ])
  }

  func verifyTotpEnrollment(enrollmentToken: String, code: String, label: String, language: String?)
    async throws -> FactorEnrolled
  {
    try await change("verify_totp_enrollment \(enrollmentToken) \(code) \(label)")

    return try AccountSamples.decode([
      "factor": Self.enrolled("totp", label: label, secondFactor: true),
      "recovery_codes": enrolledCodes.current, "recovery_codes_generation": 1,
    ])
  }

  static func enrolled(_ type: String, label: String, secondFactor: Bool) -> [String: Any] {
    [
      "id": "new", "type": type, "label": label, "enrolled_at": AccountSamples.enrolled,
      "last_used_at": NSNull(), "webauthn_rp_id": NSNull(), "second_factor": secondFactor,
    ]
  }

  private func key(_ call: String, label: String) async throws -> KeyEnrolled {
    try await change("\(call) \(label)")

    let codes = enrolledCodes.current

    return try AccountSamples.decode([
      "factor": Self.enrolled("webauthn", label: label, secondFactor: keyIsSecondFactor.current),
      "recovery_codes": codes.isEmpty ? NSNull() : codes as Any,
    ])
  }

  func addSecurityKey(label: String, language: String?) async throws -> KeyEnrolled {
    try await key("add_security_key", label: label)
  }

  func addSignInPasskey(label: String, language: String?) async throws -> KeyEnrolled {
    try await key("add_sign_in_passkey", label: label)
  }

  func removeMfaFactor(id: String, language: String?) async throws {
    try await change("remove_mfa_factor \(id)")
  }

  func regenerateRecoveryCodes(language: String?) async throws -> RecoveryCodes {
    try await change("regenerate_recovery_codes")

    return try AccountSamples.decode([
      "recovery_codes": enrolledCodes.current, "recovery_codes_generation": 2,
    ])
  }

  func revokeSession(id: String) async throws {
    record("revoke_session \(id)")

    if holdRevoke.current {
      await revokeGate.wait()
    }

    if let error = changeError.current {
      throw error
    }

    overview.withLock { $0.sessions.removeAll { $0.id == id } }
  }

  func revokeOtherSessions() async throws -> Int {
    try await change("revoke_other_sessions")

    return 0
  }

  func revokeAllSessions() async throws {
    try await change("revoke_all_sessions")
  }

  func revokeTrustedDevice(id: String) async throws {
    try await change("revoke_trusted_device \(id)")
    overview.withLock { $0.devices.removeAll { $0.id == id } }
  }

  func revokeAllTrustedDevices() async throws {
    try await change("revoke_all_trusted_devices")
  }

  func linkSocialAccount(provider: String, returnURL: URL, currentPassword: String?) async throws
    -> DirectSignInResult
  {
    try await change("link_social_account \(provider) \(currentPassword ?? "-")")

    return linkResult.current ?? .error(Self.refusal("unexpected"))
  }

  func unlinkSocialAccount(id: String, currentPassword: String?) async throws {
    try await change("unlink_social_account \(id) \(currentPassword ?? "-")")
  }
}

/// The account form's model: the first load and Try again, the screens it moves between, the
/// session ending, one request at a time, and the profile's saves.
@MainActor
@Suite("Account model")
struct AccountModelTests {
  private final class Reported {
    var outcomes: [CanopyAccountOutcome] = []
    var screens: [CanopyAccountScreen] = []
  }

  private func model(
    _ calls: AccountStubCalls, _ reported: Reported = Reported(),
    start: CanopyAccountStart = .security
  ) -> AccountModel {
    AccountModel(
      calls: calls,
      options: CanopyAccountOptions(
        initialScreen: start,
        onScreenChange: { screen in reported.screens.append(screen) }),
      platform: FormPlatform(passkeys: true, webAuthn: true),
      deviceLanguages: ["en"],
      timeZone: TimeZone(identifier: "UTC") ?? .current,
      onOutcome: { reported.outcomes.append($0) })
  }

  private func profileCalls() throws -> AccountStubCalls {
    let calls = try AccountStubCalls()

    calls.configure = { $0["signup_fields"] = AccountSamples.profileFields() }
    calls.profile.withLock {
      $0 = (try? AccountSamples.profile { $0["profile"] = AccountSamples.answers }) ?? $0
    }

    return calls
  }

  private func profilePage(_ model: AccountModel) -> ProfilePage? {
    if case .profile(let page)? = model.state?.page {
      return page
    }

    return nil
  }

  // MARK: - Loading

  @Test("the first load reads the configuration, the account form's words, then the settings")
  func loadsSecurity() async throws {
    let calls = try AccountStubCalls()
    let reported = Reported()
    let model = model(calls, reported)

    await model.load()

    #expect(model.phase == .ready)
    #expect(calls.texts.current == ["en account"])
    #expect(calls.made.current.first == "get_config")
    #expect(
      Set(calls.made.current.dropFirst()) == [
        "get_security", "get_profile", "list_mfa_factors", "list_trusted_devices",
        "list_sessions", "list_linked_accounts",
      ])
    #expect(model.state == AccountState(.security(try AccountSamples.full())))
    #expect(reported.screens == [.security])
    #expect(model.content?.heading == FormFixtures.said(.title))
  }

  @Test("opening on the profile reads the profile alone and fills the fields with what is saved")
  func loadsProfile() async throws {
    let calls = try profileCalls()
    let reported = Reported()
    let model = model(calls, reported, start: .profile)

    await model.load()

    #expect(calls.made.current == ["get_config", "get_profile"])
    #expect(reported.screens == [.profile])
    #expect(model.fields.firstName == "Ada")
    #expect(model.fields.profile["company"] == "Analytical Engines")
    #expect(model.fields.profile["newsletter"] == FormFields.ticked)
    #expect(profilePage(model)?.edited == false)
  }

  @Test("a session still being restored is restored before the first read")
  func restoresFirst() async throws {
    let calls = try AccountStubCalls()

    calls.snapshot.withLock {
      $0 = SessionSnapshot(status: .loading, claims: nil, identity: nil, error: nil)
    }

    let model = model(calls)

    await model.load()

    #expect(calls.made.current.prefix(2) == ["get_config", "start"])
    #expect(model.phase == .ready)
  }

  @Test("a failed first load shows the plain message and Try again, which loads again")
  func failedLoadAndRetry() async throws {
    let calls = try AccountStubCalls(configFailures: 1)
    let model = model(calls)

    await model.load()

    guard case .failed(let failure) = model.phase else {
      Issue.record("the load did not fail")

      return
    }

    #expect(failure.message == FallbackWords.accountMessage)
    #expect(failure.retry == FallbackWords.retry)
    #expect(model.content?.cancel == nil)
    #expect(
      model.content?.blocks.contains { $0 == .paragraph(FallbackWords.accountMessage) } == true)

    await model.run(.retryLoad)

    #expect(model.phase == .ready)
    #expect(model.state != nil)
  }

  @Test("a failure once the words are read is said in them")
  func failedLoadInWords() async throws {
    let calls = try AccountStubCalls()

    calls.readError.withLock { $0 = AccountStubCalls.unreachable }

    let model = model(calls)

    await model.load()

    guard case .failed(let failure) = model.phase else {
      Issue.record("the load did not fail")

      return
    }

    #expect(failure.message == FormFixtures.said(.commonGenericError))
  }

  @Test("a session already over when the form loads shows that it ended, and tells the app once")
  func sessionOverOnLoad() async throws {
    let calls = try AccountStubCalls()
    let reported = Reported()

    calls.readError.withLock { $0 = AccountStubCalls.refusal("auth.invalid_token", status: 401) }

    let model = model(calls, reported)

    await model.load()

    #expect(model.phase == .ready)
    #expect(model.state?.page == .ended)
    #expect(reported.outcomes == [.sessionEnded])
    #expect(reported.screens == [.sessionEnded])
    #expect(model.content?.heading == FormFixtures.said(.expiredTitle))
  }

  @Test("every code that says the session is over ends the form")
  func sessionOverCodes() {
    for code in [
      "login_required", "auth.invalid_token", "auth.missing_token", "auth.no_account_context",
      "auth.account_deactivated",
    ] {
      #expect(SessionOver.ends(AccountStubCalls.refusal(code, status: 401)))
    }

    #expect(!SessionOver.ends(AccountStubCalls.refusal("auth.step_up_required", status: 403)))
    #expect(!SessionOver.ends(AccountStubCalls.unreachable))
  }

  // MARK: - The session ending

  @Test("a session that ends while the form is open shows so and tells the app, once")
  func sessionEndsWhileOpen() async throws {
    let calls = try AccountStubCalls()
    let reported = Reported()
    let model = model(calls, reported)

    await model.load()
    model.startFollowingSession()

    while calls.changeStreams.current.isEmpty {
      await Task.yield()
    }

    // The follower reads the status it starts from before it waits.
    try await Task.sleep(nanoseconds: 20_000_000)
    calls.sessionChanged(to: .signedOut)

    while reported.outcomes.isEmpty {
      await Task.yield()
    }

    #expect(model.state?.page == .ended)
    #expect(reported.outcomes == [.sessionEnded])

    calls.sessionChanged(to: .signedIn)
    calls.sessionChanged(to: .signedOut)
    try await Task.sleep(nanoseconds: 20_000_000)

    #expect(reported.outcomes == [.sessionEnded])
    model.stopFollowingSession()
  }

  @Test("a request refused because the session ended shows that it ended")
  func sessionOverOnAction() async throws {
    let calls = try AccountStubCalls()
    let reported = Reported()
    let model = model(calls, reported)

    await model.load()
    calls.changeError.withLock { $0 = AccountStubCalls.refusal("login_required", status: 401) }
    await model.run(.signOutSession("s2"))

    #expect(model.state?.page == .ended)
    #expect(reported.outcomes == [.sessionEnded])
    #expect(!model.busy)

    await model.run(.showAccountTab(.profile))

    #expect(model.state?.page == .ended)
  }

  // MARK: - Moving between screens

  @Test("the tabs read the other page afresh, dropping the step-up held")
  func tabs() async throws {
    let calls = try profileCalls()
    let reported = Reported()
    let model = model(calls, reported)

    await model.load()
    await model.run(.showAccountTab(.profile))

    #expect(calls.calls("clear_step_up").count == 1)
    #expect(profilePage(model) != nil)
    #expect(model.fields.profile["company"] == "Analytical Engines")

    await model.run(.showAccountTab(.security))

    #expect(reported.screens == [.security, .profile, .security])
    #expect(calls.calls("get_security").count == 2)
  }

  /// The name fields of each screen the model moved to, as it was drawn the moment it arrived:
  /// whether each could be typed in.
  @MainActor private final class Arrivals {
    var drawn: [Bool] = []
    /// Whether the request was still out when each arrived.
    var busy: [Bool] = []
    var watching: AnyCancellable?

    init(_ model: AccountModel) {
      // Focus is asked for once the screen is set, so this reads the screen as it arrived.
      watching = model.$focusRequest.sink { [weak self, weak model] _ in
        MainActor.assumeIsolated {
          self?.arrived(model?.content, busy: model?.busy ?? false)
        }
      }
    }

    private func arrived(_ content: ScreenContent?, busy: Bool) {
      guard let content else {
        return
      }

      let names = content.sections.joined().flatMap(Self.names)

      if !names.isEmpty {
        drawn.append(names.allSatisfy { !$0.disabled })
        self.busy.append(busy)
      }
    }

    private static func names(_ block: Block) -> [SignupFieldBlock] {
      switch block {
      case .pair(let first, let second):
        return [first, second].filter { $0.key == .firstName || $0.key == .lastName }
      case .section(let section):
        return section.blocks.flatMap(names)
      case .group(let group):
        return group.blocks.flatMap(names)
      default:
        return []
      }
    }
  }

  /// Every way onto the profile holds the shown name in the fields the screen edits, never
  /// draws them busy on arrival, and adds what the person types to it.
  private func editsShownName(_ model: AccountModel, _ arrivals: Arrivals, _ route: String) {
    #expect(!arrivals.drawn.isEmpty, "\(route)")
    #expect(arrivals.drawn.allSatisfy { $0 }, "\(route): drawn busy on arrival")
    #expect(model.fields.firstName == "Ada", "\(route)")
    #expect(model.fields.lastName == "Lovelace", "\(route)")

    model.fields.lastName += "-X"

    #expect(model.fields.lastName == "Lovelace-X", "\(route)")
    #expect(profilePage(model)?.edited == true, "\(route)")
  }

  @Test("a draft left by a tab is dropped, as the web's tabs drop it: no question, no save")
  func tabDropsDraft() async throws {
    let calls = try profileCalls()
    let reported = Reported()
    let model = model(calls, reported, start: .profile)

    await model.load()
    model.fields.lastName = "Byron"

    #expect(profilePage(model)?.edited == true)

    await model.run(.showAccountTab(.security))

    #expect(model.fields.lastName.isEmpty)

    await model.run(.showAccountTab(.profile))

    #expect(model.fields.lastName == "Lovelace")
    #expect(profilePage(model)?.edited == false)
    #expect(calls.calls("update_profile").isEmpty)
    #expect(reported.screens == [.profile, .security, .profile])
  }

  @Test("the profile opened at the start edits the name shown")
  func profileFromStart() async throws {
    let model = model(try profileCalls(), start: .profile)
    let arrivals = Arrivals(model)

    await model.load()

    editsShownName(model, arrivals, "start")
  }

  @Test("the profile opened from its tab edits the name shown")
  func profileFromTab() async throws {
    let model = model(try profileCalls())

    await model.load()

    let arrivals = Arrivals(model)

    await model.run(.showAccountTab(.profile))

    editsShownName(model, arrivals, "tab")
    // It arrived with the request still out, which refuses a second press until it is done.
    #expect(arrivals.busy.first == true)
  }

  @Test("the profile opened after leaving a change screen edits the name shown")
  func profileAfterChange() async throws {
    let model = model(try profileCalls())

    await model.load()
    await model.run(.openChange(.changeEmail))
    model.fields.email = "ada@example.com"
    await model.run(.backToSecurity)

    let arrivals = Arrivals(model)

    await model.run(.showAccountTab(.profile))

    editsShownName(model, arrivals, "back from a change")
  }

  @Test("the profile read again after a version mismatch edits the name shown")
  func profileAfterMismatch() async throws {
    let calls = try profileCalls()
    let model = model(calls, start: .profile)

    await model.load()
    calls.saveErrors.withLock { $0 = [AccountStubCalls.refusal("version_mismatch", status: 409)] }
    model.fields.lastName = "Byron"

    let arrivals = Arrivals(model)

    await model.run(.saveProfile)

    editsShownName(model, arrivals, "mismatch")
  }

  @Test("each change is routed to its screen, with its heading and the way back")
  func routes() async throws {
    let calls = try AccountStubCalls()
    let reported = Reported()
    let model = model(calls, reported)

    await model.load()

    let routes: [(AccountChange, CanopyAccountScreen)] = [
      (.changeEmail, .changeEmail),
      (.password, .changePassword),
      (.addSignInPasskey, .verify),
      (.addSecondFactor, .verify),
      (.removeFactor("f2"), .removeMethod),
      (.regenerateCodes, .regenerateCodes),
      (.link("github"), .linkAccount),
      (.unlink("l1"), .unlinkAccount),
      (.signOutEverywhere, .signOutEverywhere),
      (.stopTrustingDevices, .stopTrustingDevices),
    ]

    for (change, screen) in routes {
      await model.run(.openChange(change))

      let state = try #require(model.state)

      #expect(model.screen(state) == screen, "\(change)")
      #expect(model.content?.heading != nil, "\(change) has no heading")
      #expect(model.content?.back?.action == .backToSecurity)

      await model.run(.backToSecurity)

      #expect(model.screen(try #require(model.state)) == .security)
    }

    #expect(reported.screens.filter { $0 != .security } == routes.map(\.1))
  }

  @Test("proving who you are: a second factor when the person holds one, else the first proof")
  func provingRoute() async throws {
    let held = try AccountStubCalls()
    let model = model(held)

    await model.load()
    await model.run(.openChange(.addSecondFactor))

    #expect(model.state?.page == .stepUp(StepUpPage(purpose: .add)))

    let none = try AccountStubCalls(overview: AccountSamples.plain())
    let first = self.model(none)

    await first.load()
    await first.run(.openChange(.addSecondFactor))

    #expect(first.state?.page == .firstProof(FirstProofPage(purpose: .add)))

    await first.run(.openChange(.removeFactor("unknown")))

    #expect(first.state?.page == .firstProof(FirstProofPage(purpose: .add)))
  }

  @Test("the password screen is named for setting one when the person has none")
  func setPasswordScreen() async throws {
    var plain = try AccountSamples.plain()

    plain.security = try AccountSamples.security {
      $0["can_change_password"] = false
      $0["can_set_password"] = true
    }

    let calls = try AccountStubCalls(overview: plain)
    let model = model(calls)

    await model.load()
    await model.run(.openChange(.password))

    #expect(model.screen(try #require(model.state)) == .setPassword)
  }

  // MARK: - Sessions and devices

  @Test("signing out another session reads the settings again and says it is signed out")
  func signOutSession() async throws {
    let calls = try AccountStubCalls()
    let model = model(calls)

    await model.load()
    await model.run(.signOutSession("s2"))

    #expect(calls.calls("revoke_session") == ["revoke_session s2"])
    #expect(calls.calls("clear_step_up").count == 1)

    guard case .security(let data)? = model.state?.page else {
      Issue.record("not back on the security settings")

      return
    }

    #expect(!data.sessions.contains { $0.id == "s2" })
    #expect(
      model.state?.alert
        == FormMessage(tone: .success, text: FormFixtures.said(.noticeSessionSignedOut)))
  }

  @Test("stopping trusting a device reads the settings again and says what it did")
  func stopTrustingDevice() async throws {
    let calls = try AccountStubCalls()
    let model = model(calls)

    await model.load()
    await model.run(.stopTrustingDevice("d1"))

    #expect(calls.calls("revoke_trusted_device") == ["revoke_trusted_device d1"])
    #expect(
      model.state?.alert
        == FormMessage(tone: .success, text: FormFixtures.said(.noticeDeviceRevoked)))
  }

  @Test("a refused request keeps the screen and shows the refusal in its alert")
  func refusalKeepsScreen() async throws {
    let calls = try AccountStubCalls()
    let model = model(calls)

    await model.load()

    let before = try #require(model.state)

    calls.changeError.withLock { $0 = AccountStubCalls.unreachable }
    await model.run(.signOutSession("s2"))

    #expect(model.state?.page == before.page)
    #expect(model.state?.alert?.tone == .error)
    #expect(model.state?.alert?.text == FormFixtures.said(.commonGenericError))
    #expect(!model.busy)
  }

  @Test("a second press while a request is out does nothing")
  func busyRefusesSecondPress() async throws {
    let calls = try AccountStubCalls()
    let model = model(calls)

    await model.load()
    calls.holdRevoke.withLock { $0 = true }

    let first = Task { await model.run(.signOutSession("s2")) }

    while calls.calls("revoke_session").isEmpty {
      await Task.yield()
    }

    #expect(model.busy)
    #expect(model.content?.blocks.isEmpty == false)

    await model.run(.signOutSession("s3"))
    await model.run(.openChange(.changeEmail))
    await model.run(.showAccountTab(.profile))

    await calls.releaseRevoke()
    await first.value

    #expect(calls.calls("revoke_session") == ["revoke_session s2"])
    #expect(!model.busy)

    guard case .security? = model.state?.page else {
      Issue.record("left the security settings")

      return
    }
  }

  // MARK: - The profile

  @Test("editing marks the profile edited; saving sends the change with the version read")
  func saveProfile() async throws {
    let calls = try profileCalls()
    let model = model(calls, start: .profile)

    await model.load()
    model.fields.firstName = "Augusta"

    #expect(profilePage(model)?.edited == true)

    await model.run(.saveProfile)

    #expect(
      calls.calls("update_profile") == [
        "update_profile Augusta Lovelace [company,newsletter,seats,team] v3"
      ])
    #expect(profilePage(model)?.saved == true)
    #expect(profilePage(model)?.edited == false)
    #expect(profilePage(model)?.profile.version == 4)
    #expect(model.fields.firstName == "Augusta")
  }

  @Test("a name is sent without the spaces and line breaks around it, as the web form trims it")
  func saveProfileTrimmed() async throws {
    let calls = try profileCalls()
    let model = model(calls, start: .profile)

    await model.load()
    model.fields.firstName = " Augusta\n"
    model.fields.lastName = "Lovelace\r\n"
    await model.run(.saveProfile)

    #expect(
      calls.calls("update_profile") == [
        "update_profile Augusta Lovelace [company,newsletter,seats,team] v3"
      ])
  }

  @Test("a save refused for its fields shows each refusal and keeps what was typed")
  func saveRefusedFields() async throws {
    let calls = try profileCalls()
    let model = model(calls, start: .profile)
    let problem: SignupFieldProblem = try AccountSamples.decode([
      "key": "seats", "code": "too_high", "message": "", "max": 50,
    ])

    await model.load()
    calls.saveErrors.withLock {
      $0 = [AccountStubCalls.refusal(AccountModel.fieldsInvalid, problems: [problem])]
    }
    model.fields.profile["seats"] = "99"
    await model.run(.saveProfile)

    #expect(profilePage(model)?.problems == [problem])
    #expect(model.fields.profile["seats"] == "99")
    #expect(model.content?.focus == .field(.profile("seats")))
  }

  @Test("a profile changed elsewhere is read again, saying so")
  func saveVersionMismatch() async throws {
    let calls = try profileCalls()
    let model = model(calls, start: .profile)

    await model.load()
    calls.saveErrors.withLock { $0 = [AccountStubCalls.refusal("version_mismatch", status: 409)] }
    model.fields.firstName = "Augusta"
    await model.run(.saveProfile)

    #expect(calls.calls("get_profile").count == 2)
    #expect(
      model.state?.alert == FormMessage(tone: .error, text: FormFixtures.said(.profileConflict)))
    #expect(model.fields.firstName == "Ada")
    #expect(profilePage(model)?.edited == false)
  }

  @Test("a name now managed elsewhere is read again, read-only")
  func saveNameManaged() async throws {
    let calls = try profileCalls()
    let model = model(calls, start: .profile)

    await model.load()
    calls.saveErrors.withLock { $0 = [AccountStubCalls.refusal("auth.name_managed", status: 409)] }
    calls.profile.withLock {
      $0 = (try? AccountSamples.profile { $0["name_managed"] = true }) ?? $0
    }
    model.fields.firstName = "Augusta"
    await model.run(.saveProfile)

    #expect(profilePage(model)?.profile.nameManaged == true)
    #expect(model.state?.alert == nil)
  }

  @Test("a required field emptied stops the save, marked until it is edited")
  func saveInputChecks() async throws {
    let calls = try profileCalls()
    let model = model(calls, start: .profile)

    await model.load()
    model.fields.profile["company"] = ""
    await model.run(.saveProfile)

    #expect(calls.calls("update_profile").isEmpty)
    #expect(
      model.state?.invalid == [
        InvalidInput(key: .profile("company"), problem: .required, action: .saveProfile)
      ])

    model.fields.profile["about"] = "Notes"

    #expect(model.state?.invalid.count == 1)

    model.fields.profile["company"] = "B"

    #expect(model.state?.invalid.isEmpty == true)
  }

  @Test("Discard puts back what is saved, with no request")
  func discard() async throws {
    let calls = try profileCalls()
    let model = model(calls, start: .profile)

    await model.load()
    model.fields.firstName = "Augusta"
    model.perform(.discardProfile)

    #expect(model.fields.firstName == "Ada")
    #expect(profilePage(model)?.edited == false)
    #expect(calls.calls("get_profile").count == 1)
  }
}
