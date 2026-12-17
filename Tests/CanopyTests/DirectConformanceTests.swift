import Foundation
import Testing

@testable import Canopy

/// The Direct API conformance cases Canopy publishes at
/// `https://canopy-io.com/conformance/direct.json`: what a client signing a person in through the
/// Direct API must send for each call and what it must do with each answer, recorded from the
/// API's own end-to-end run.
///
/// `Resources/direct-conformance.json` is generated, never edited by hand:
/// `swift run --package-path Tools generate` writes it, and
/// `swift run --package-path Tools generate --check` fails when it is stale.
///
/// Every case the client's capabilities reach is replayed through the real `CanopyDirectClient`
/// with these stand-ins and no per-case handling: a transport that checks each request against
/// the case and answers it with the recorded response, a clock the case moves, and in-memory
/// durable storage that outlives a reload. The format is specified in Canopy's repository
/// (`apps/canopy-api/src/auth/conformance/types.ts`).
@Suite("Direct conformance")
struct DirectConformanceTests {
  /// The format version this replay understands.
  static let formatVersion = 2
  /// Every capability the format names, as this replay knows them.
  static let knownCapabilities: Set<String> = [
    "cookie_session", "body_refresh_token", "passkey", "native_form", "web_form",
  ]
  /// What `CanopyDirectClient` can do: it is an installed app with a native publishable key,
  /// keeping the refresh token in its own storage, it runs WebAuthn ceremonies on the platform's
  /// authenticator, and it draws the form with the platform's own views from the look as values.
  /// It keeps no cookie jar and styles no web page.
  static let capabilities: Set<String> = ["body_refresh_token", "native_form", "passkey"]

  static let bundle: JSON = {
    guard
      let url = Foundation.Bundle.module.url(
        forResource: "direct-conformance",
        withExtension: "json"
      ),
      let data = try? Data(contentsOf: url),
      let bundle = try? JSONReader.parse(data)
    else {
      return .null
    }

    return bundle
  }()

  static var cases: [JSON] {
    bundle["cases"]?.array ?? []
  }

  static var caseNames: [String] {
    cases.compactMap { $0["name"]?.string }
  }

  /// A replayer refuses a version of the format it does not know.
  @Test("the bundle is version 2 of the format")
  func versionIsTwo() {
    #expect(Self.bundle["version"] == .number(Double(Self.formatVersion)))
  }

  /// A case is reported by its name, so two cases sharing one would make a failure ambiguous.
  @Test("every case has a unique name")
  func caseNamesAreUnique() {
    let names = Self.caseNames

    #expect(!names.isEmpty)
    #expect(Set(names).count == names.count)
  }

  /// A new capability means a case this replay cannot tell whether to run.
  @Test("every case requires only capabilities this replay knows")
  func capabilitiesAreKnown() {
    let unknown = Self.cases.flatMap { testCase in
      (testCase["requires"]?.array ?? []).compactMap(\.string)
        .filter { !Self.knownCapabilities.contains($0) }
        .map { "\(testCase["name"]?.string ?? "?"): \($0)" }
    }

    #expect(unknown == [])
  }

  private static func lacking(_ testCase: JSON) -> [String] {
    (testCase["requires"]?.array ?? []).compactMap(\.string).filter { !capabilities.contains($0) }
  }

  /// The cases that require a capability `CanopyDirectClient` lacks.
  static var skippedCaseNames: [String] {
    cases.filter { !lacking($0).isEmpty }.compactMap { $0["name"]?.string }
  }

  /// Cases that require no capability but start a single sign-on as a `cookie_session` client
  /// does, with no `code_challenge`, which the format says a `body_refresh_token` client always
  /// sends. They need `requires: ["cookie_session"]` in Canopy's bundle; until then they are
  /// listed here, and `writtenForCookieClientStillSo` fails once the bundle changes them.
  static let writtenForCookieClient: Set<String> = [
    "sso-return-organization-refused", "sso-unknown-publishable-key", "sso-validation-refused",
    "sso-custom-domain-key-mismatch", "sso-rate-limited",
  ]

  /// The cases this replay runs.
  static var runnableCaseNames: [String] {
    cases.filter { lacking($0).isEmpty }.compactMap { $0["name"]?.string }
      .filter { !writtenForCookieClient.contains($0) }
  }

  /// Whether a case starts a sign-in that leaves the app with no `code_challenge` named.
  private static func leavesWithoutChallenge(_ testCase: JSON) -> Bool {
    (testCase["steps"]?.array ?? []).contains { step in
      ["sign_in_with_sso", "sign_in_with_social"].contains(step["call"]?["name"]?.string ?? "")
        && step["expect"]?["navigate"]?["query"]?["code_challenge"] == nil
    }
  }

  static var skipReason: Comment {
    let names = cases.compactMap { testCase -> String? in
      let lacking = lacking(testCase)

      guard !lacking.isEmpty, let name = testCase["name"]?.string else {
        return nil
      }

      return "\(name) (requires \(lacking.joined(separator: ", ")))"
    }

    return Comment(
      rawValue: "Not replayed, because CanopyDirectClient lacks a capability they require: "
        + names.joined(separator: "; ")
    )
  }

  /// Listed, and reported as skipped with the reason, so a skipped case is never counted as run.
  @Test(
    "case skipped",
    .disabled(DirectConformanceTests.skipReason),
    arguments: DirectConformanceTests.skippedCaseNames
  )
  func skipped(_ name: String) {}

  @Test(
    "case written for a cookie_session client",
    .disabled(
      Comment(
        rawValue: "Not replayed: it requires no capability, but leaves for single sign-on with "
          + "no code_challenge, as only a cookie_session client does")),
    arguments: DirectConformanceTests.writtenForCookieClient.sorted()
  )
  func cookieClientCase(_ name: String) {}

  @Test("each case listed as written for a cookie_session client still is")
  func writtenForCookieClientStillSo() {
    for name in Self.writtenForCookieClient.sorted() {
      let testCase = Self.cases.first { $0["name"]?.string == name }

      #expect(testCase != nil, "\(name) is no longer in the bundle")
      #expect(testCase?["requires"] == nil, "\(name) now names what it requires")
      #expect(
        testCase.map(Self.leavesWithoutChallenge) == true,
        "\(name) no longer leaves without a challenge")
    }
  }

  @Test("every case is either replayed or skipped")
  func everyCaseIsAccountedFor() {
    #expect(
      Set(Self.runnableCaseNames).union(Self.skippedCaseNames).union(Self.writtenForCookieClient)
        == Set(Self.caseNames))
  }

  @Test("case", arguments: DirectConformanceTests.runnableCaseNames)
  func replay(_ name: String) async throws {
    let testCase = try #require(Self.cases.first { $0["name"]?.string == name })

    await DirectReplay(testCase).run()
  }
}

/// One case's replay: the stand-ins, and the client, made again at each reload over the same
/// transport, clock and durable storage.
final class DirectReplay {
  private let testCase: JSON
  private let clock = Locked(replayStart)
  private let ended = Locked<[CanopyError]>([])
  private let store = SharedTokenStore()
  private let pendingStore = SharedTokenStore()
  private let deviceStore = SharedTokenStore()
  private let world: DirectReplayWorld
  private var client: CanopyDirectClient

  init(_ testCase: JSON) {
    let world = DirectReplayWorld(testCase: testCase, clock: clock)

    self.testCase = testCase
    self.world = world
    client = Self.makeClient(
      testCase, world: world, store: store, pendingStore: pendingStore, deviceStore: deviceStore,
      clock: clock,
      ended: ended)
  }

  /// A client as the application makes one at launch, over the replay's stand-ins.
  private static func makeClient(
    _ testCase: JSON,
    world: DirectReplayWorld,
    store: SharedTokenStore,
    pendingStore: SharedTokenStore,
    deviceStore: SharedTokenStore,
    clock: Locked<Double>,
    ended: Locked<[CanopyError]>
  ) -> CanopyDirectClient {
    let config = testCase["client"] ?? .null

    return CanopyDirectClient(
      configuration: DirectConfiguration(
        baseURL: URL(string: config["base_url"]?.string ?? "") ?? URL(fileURLWithPath: "/"),
        publishableKey: config["publishable_key"]?.string ?? ""
      ),
      store: store,
      pendingStore: pendingStore,
      deviceStore: deviceStore,
      transport: world,
      authenticator: world,
      passkeys: world,
      clock: SessionClock(now: { Date(timeIntervalSince1970: clock.current) }, batchWindow: {}),
      random: .system,
      onSessionEnd: { error in ended.withLock { $0.append(error) } }
    )
  }

  func run() async {
    for (index, step) in (testCase["steps"]?.array ?? []).enumerated() {
      await runStep(step, label: "step \(index)")
    }
  }

  private func runStep(_ step: JSON, label: String) async {
    if let seconds = step["advance_clock_seconds"].flatMap(number) {
      clock.withLock { $0 += seconds }

      return
    }

    if step["reload"] != nil {
      client = Self.makeClient(
        testCase, world: world, store: store, pendingStore: pendingStore, deviceStore: deviceStore,
        clock: clock,
        ended: ended)

      return
    }

    let call = await world.resolve(step["call"] ?? .null)
    let name = call["name"]?.string ?? "?"
    let endedFrom = ended.current.count
    let expect = step["expect"] ?? .object([])

    await world.expect(step["exchanges"]?.array ?? [])

    let (settled, navigated) = await run(call)

    await check(settled, expect, "\(label) \(name)")
    await checkNavigation(navigated, expect["navigate"], "\(label) \(name)")
    await checkSession(expect["session"], "\(label) \(name)")

    let expectedEnded = expect["session_ended"]?.array ?? []
    let reported = Array(ended.current.dropFirst(endedFrom)).enumerated().map { index, error in
      asExpected(
        errorJSON(error), index < expectedEnded.count ? expectedEnded[index] : .object([]))
    }

    expectEqual("\(label) \(name) session ended", .array(reported), .array(expectedEnded))
    expectEqual(
      "\(label) \(name) requests",
      .array((await world.unmadeExchanges() + world.takeProblems()).map(JSON.string)),
      .array([])
    )
  }

  // MARK: - Calls

  /// Make `call`, returning what it settled on and the address it sent the person to.
  private func run(_ call: JSON) async -> (Settled, URL?) {
    let client = client
    let args = call["args"] ?? .object([])
    let text = { (key: String) in args[key]?.string }
    let required = { (key: String) in args[key]?.string ?? "" }
    var navigated: URL?

    let settled = await settle { () async throws -> JSON? in
      switch call["name"]?.string {
      case "sign_in_with_password":
        return stepJSON(
          try await client.signInWithPassword(
            email: required("email"),
            password: required("password"),
            captchaToken: text("captcha_token"),
            organization: text("organization")
          ))
      case "sign_in_with_sso_recovery_code":
        return stepJSON(
          try await client.signInWithSsoRecoveryCode(
            email: required("email"), code: required("code"))
        )
      case "sign_in_with_email_code":
        return stepJSON(
          try await client.signInWithEmailCode(
            email: required("email"), code: required("code"), organization: text("organization")))
      case "request_email_code":
        try await client.requestEmailCode(
          email: required("email"), captchaToken: text("captcha_token"), language: text("language"))

        return nil
      case "sign_up":
        return stepJSON(
          try await client.signUp(
            email: required("email"),
            password: required("password"),
            firstName: text("first_name"),
            lastName: text("last_name"),
            profile: answers(args["profile"]),
            captchaToken: text("captcha_token"),
            language: text("language")
          ))
      case "verify_mfa_code":
        let factor = MfaCodeFactor(rawValue: required("factor"))

        guard let factor else {
          return .string("the replay does not know the factor \(required("factor"))")
        }

        return stepJSON(
          try await client.verifyMfaCode(
            challengeToken: required("challenge_token"),
            factor: factor,
            code: required("code"),
            rememberDevice: args["remember_device"].flatMap(boolean)
          ))
      case "verify_mfa_webauthn":
        return stepJSON(
          try await client.verifyMfaWebAuthn(
            challengeToken: required("challenge_token"),
            rememberDevice: args["remember_device"].flatMap(boolean)
          ))
      case "enroll_webauthn":
        return stepJSON(
          try await client.enrollWebAuthn(
            enrollmentToken: required("enrollment_token"), label: text("label")))
      case "sign_in_with_passkey":
        return stepJSON(try await client.signInWithPasskey(organization: text("organization")))
      case "send_mfa_email_code":
        try await client.sendMfaEmailCode(
          challengeToken: required("challenge_token"), language: text("language"))

        return nil
      case "enroll_totp":
        return stepJSON(
          try await client.enrollTotp(
            enrollmentToken: required("enrollment_token"), code: required("code"),
            label: text("label")))
      case "complete_profile":
        return stepJSON(
          try await client.completeProfile(
            completionToken: required("completion_token"),
            firstName: text("first_name"),
            lastName: text("last_name"),
            profile: answers(args["profile"])
          ))
      case "verify_email":
        try await client.verifyEmail(token: required("token"))

        return nil
      case "verify_email_code":
        try await client.verifyEmailCode(email: required("email"), code: required("code"))

        return nil
      case "resend_verification_email":
        try await client.resendVerificationEmail(
          email: required("email"), language: text("language"))

        return nil
      case "resend_verification_link":
        try await client.resendVerificationLink(
          token: required("token"), language: text("language"))

        return nil
      case "request_password_reset":
        try await client.requestPasswordReset(email: required("email"), language: text("language"))

        return nil
      case "request_password_reset_code":
        try await client.requestPasswordResetCode(
          email: required("email"), language: text("language"))

        return nil
      case "reset_password":
        try await client.resetPassword(token: required("token"), password: required("password"))

        return nil
      case "reset_password_with_code":
        try await client.resetPasswordWithCode(
          email: required("email"), code: required("code"), password: required("password"))

        return nil
      case "refresh":
        try await client.refresh()

        return nil
      case "get_access_token":
        return try await client.getAccessToken().map(JSON.string) ?? .null
      case "start":
        return resultJSON(try await client.start(url: self.returnAddress(args)))
      case "sign_out":
        try await client.signOut()

        return nil
      case "switch_organization":
        return stepJSON(try await client.switchOrganization(required("organization_id")))
      case "revoke_all_sessions":
        try await client.revokeAllSessions()

        return nil
      case "revoke_all_trusted_devices":
        try await client.revokeAllTrustedDevices()

        return nil
      case "get_invitation":
        return try encoded(await client.getInvitation(token: required("token")))
      case "accept_invitation":
        return try encoded(
          await client.acceptInvitation(
            token: required("token"),
            firstName: text("first_name"),
            lastName: text("last_name"),
            profile: answers(args["profile"]),
            password: text("password"),
            language: text("language")
          ))
      case "get_config":
        return try encoded(await client.getConfig())
      case "get_text":
        return try encoded(
          await client.getText(
            language: text("language"), form: text("form").map(EmbeddedForm.init(rawValue:))))
      case "get_theme":
        return try encoded(await client.getTheme())
      case "resolve_sso":
        return try encoded(await client.resolveSso(email: required("email")))
      case "sign_in_with_sso":
        guard let type = SsoType(rawValue: required("type")),
          let returnURL = URL(string: required("return_url"))
        else {
          return .string("the replay cannot read the type or the return URL")
        }

        navigated = try await client.ssoSignInURL(
          connectionID: required("connection_id"),
          type: type,
          returnURL: returnURL,
          organization: text("organization"),
          language: text("language")
        )

        return nil
      default:
        await self.world.note("the replay does not know the call \(call["name"] ?? .null)")

        return nil
      }
    }

    return (settled, navigated)
  }

  /// `start`'s address: `url` with `return_params` as its query, in the order given.
  private func returnAddress(_ args: JSON) -> URL? {
    guard let url = args["url"]?.string else {
      return nil
    }

    let pairs = (args["return_params"]?.members ?? []).map {
      "\(queryEscape($0.key))=\(queryEscape($0.value.string ?? $0.value.description))"
    }

    return URL(string: pairs.isEmpty ? url : url + "?" + pairs.joined(separator: "&"))
  }

  private func settle(_ body: () async throws -> JSON?) async -> Settled {
    do {
      return .result(try await body())
    } catch {
      return .error(errorJSON(error))
    }
  }

  // MARK: - Checking

  private func check(_ settled: Settled, _ expect: JSON, _ label: String) async {
    if let expectedError = expect["error"] {
      switch settled {
      case .error(let error):
        expectEqual(label, asExpected(error, expectedError), expectedError)
      case .result(let result):
        expectEqual(label, .object(["result": result ?? .null]), expectedError)
      }

      return
    }

    switch settled {
    case .error(let error):
      expectEqual(label, .object(["error": error]), .object(["result": expect["result"] ?? .null]))
    case .result(let result):
      guard let wanted = expect["result"] else {
        return
      }

      let expected = withoutNulls(await world.resolve(wanted))

      expectEqual(label, narrow(withoutNulls(result ?? .null), expected), expected)
    }
  }

  private func checkNavigation(_ navigated: URL?, _ expected: JSON?, _ label: String) async {
    guard let expected else {
      if let navigated {
        Issue.record("\(label): sent the person to \(navigated), but the case navigates nowhere")
      }

      return
    }

    guard let navigated else {
      Issue.record("\(label): sent the person nowhere, but the case navigates")

      return
    }

    let base = testCase["client"]?["base_url"]?.string ?? ""
    let query = queryOf(navigated)

    expectEqual(
      "\(label) navigate", .string(originAndPath(navigated)),
      .string(base + (expected["path"]?.string ?? "")))
    await world.matchQuery(query, expected["query"], "\(label) navigate query")

    for name in query.keys.sorted() where expected["query"]?[name] == nil {
      Issue.record("\(label) navigate query.\(name): sent, but the case names no such parameter")
    }
  }

  /// The remembered device the device store keeps, as the client would send it: `null` when
  /// none is kept, or the clock has reached its expiry.
  private func rememberedDevice() -> JSON {
    guard let data = deviceStore.box.current,
      let kept = try? JSONDecoder().decode(RememberedDevice.Kept.self, from: data)
    else {
      return .null
    }

    if let text = kept.expiresAt, let expiresAt = CanopyDirectClient.date(text),
      Date(timeIntervalSince1970: clock.current) >= expiresAt
    {
      return .null
    }

    return .string(kept.token)
  }

  private func checkSession(_ expected: JSON?, _ label: String) async {
    guard let members = expected?.members else {
      return
    }

    var actual: [JSON.Member] = []
    var wanted: [JSON.Member] = []

    for member in members {
      let value: JSON

      switch member.key {
      case "status":
        value = .string(await client.isSignedIn() ? "signed_in" : "signed_out")
      case "identity":
        value = (try? await client.getIdentity().map(encoded)) ?? .null
      case "access_token":
        value = await client.session.tokens.map { .string($0.accessToken) } ?? .null
      case "refresh_token":
        value =
          store.box.current
          .flatMap { try? JSONDecoder().decode(StoredRefreshToken.self, from: $0) }
          .map { .string($0.refreshToken) } ?? .null
      case "trusted_device_token":
        value = rememberedDevice()
      default:
        value = .string("not reported")
      }

      actual.append(JSON.Member(key: member.key, value: value))
      wanted.append(JSON.Member(key: member.key, value: await world.resolve(member.value)))
    }

    expectEqual("\(label) session", .object(actual), .object(wanted))
  }
}

// MARK: - The client's answers as the cases write them

/// A sign-in step as the format's `SignInState`.
private func stepJSON(_ step: SignInStep) -> JSON {
  func list(_ values: [String]?) -> JSON {
    values.map { .array($0.map(JSON.string)) } ?? .null
  }

  func identity(_ identity: DirectIdentity) -> JSON {
    (try? encoded(identity)) ?? .null
  }

  switch step {
  case .signedIn(let person, let pending, let recoveryCodes, let deviceRemembered):
    return .object([
      "status": .string("signed_in"),
      "identity": identity(person),
      "mfa_enrollment_pending": pending.map { .object(["grace_expires_at": .string($0)]) } ?? .null,
      "recovery_codes": list(recoveryCodes),
      "device_remembered": deviceRemembered.map(JSON.bool) ?? .null,
    ])
  case .mfaRequired(let challengeToken, let factors, let expiresAt, let person):
    return .object([
      "status": .string("mfa_required"),
      "challenge_token": .string(challengeToken),
      "factors": list(factors),
      "expires_at": .string(expiresAt),
      "identity": identity(person),
    ])
  case .mfaEnrollmentRequired(let enrollmentToken, let factors, let totp, let person):
    return .object([
      "status": .string("mfa_enrollment_required"),
      "enrollment_token": .string(enrollmentToken),
      "factors": list(factors),
      "totp": totp.flatMap { try? encoded($0) } ?? .null,
      "identity": identity(person),
    ])
  case .profileCompletionRequired(
    let completionToken, let fields, let expiresAt, let person, let recoveryCodes):
    return .object([
      "status": .string("profile_completion_required"),
      "completion_token": .string(completionToken),
      "fields": (try? encoded(fields)) ?? .null,
      "expires_at": .string(expiresAt),
      "identity": identity(person),
      "recovery_codes": list(recoveryCodes),
    ])
  case .verifyEmail(let email):
    return .object(["status": .string("verify_email"), "email": email.map(JSON.string) ?? .null])
  }
}

/// `start`'s result as the format's `SignInState`.
private func resultJSON(_ result: DirectSignInResult) -> JSON {
  switch result {
  case .step(let step):
    return stepJSON(step)
  case .signedOut:
    return .object(["status": .string("signed_out")])
  case .linked(let account):
    return .object(["status": .string("linked"), "account": (try? encoded(account)) ?? .null])
  case .error(let error):
    return .object(["status": .string("error"), "error": errorJSON(error)])
  }
}

/// A typed answer encoded again, as the API sent it.
private func encoded(_ value: some Encodable) throws -> JSON {
  try JSONReader.parse(JSONEncoder().encode(value))
}

/// The answers a case gives to sign-up fields.
private func answers(_ value: JSON?) -> [String: SignupAnswer]? {
  guard let members = value?.members else {
    return nil
  }

  var answers: [String: SignupAnswer] = [:]

  for member in members {
    switch member.value {
    case .string(let text):
      answers[member.key] = .text(text)
    case .number(let number):
      answers[member.key] = .number(number)
    case .bool(let flag):
      answers[member.key] = .flag(flag)
    default:
      break
    }
  }

  return answers
}

private func boolean(_ value: JSON) -> Bool? {
  if case .bool(let flag) = value {
    return flag
  }

  return nil
}

/// An object's members whose value is `null` dropped, at every depth: a typed answer encoded
/// again leaves out a field the API sent as `null`.
private func withoutNulls(_ value: JSON) -> JSON {
  switch value {
  case .object(let members):
    return .object(
      members.filter { $0.value != .null }.map {
        JSON.Member(key: $0.key, value: withoutNulls($0.value))
      })
  case .array(let values):
    return .array(values.map(withoutNulls))
  default:
    return value
  }
}

private func expectEqual(_ label: String, _ actual: JSON, _ expected: JSON) {
  if actual != expected {
    Issue.record("\(label): got \(actual), expected \(expected)")
  }
}

/// An error as the cases write it: its kind, and what the client says of it. The client's own
/// codes name the kinds no answer gave.
private func errorJSON(_ error: any Error) -> JSON {
  guard let error = error as? CanopyError else {
    return .object(["kind": .string("not a CanopyError: \(error)")])
  }

  switch error {
  case .refused(let code, _, let status, let retryAfter, _):
    if status == nil,
      ["session_revoked", "state_mismatch", "passkey_cancelled", "passkey_failed"].contains(code)
    {
      return .object(["kind": .string(code == "session_revoked" ? "revoked" : code)])
    }

    var members = [
      JSON.Member(key: "kind", value: .string("refused")),
      JSON.Member(key: "code", value: .string(code)),
    ]

    if let status {
      members.append(JSON.Member(key: "status", value: .number(Double(status))))
    }

    if let retryAfter {
      members.append(JSON.Member(key: "retry_after_seconds", value: .number(retryAfter)))
    }

    return .object(members)
  case .unreachable:
    return .object(["kind": .string("unreachable")])
  case .unsupportedRedirectURI(let url):
    return .object(["kind": .string("unsupported redirect URI \(url)")])
  }
}

/// Only the fields an expected error names are compared.
private func asExpected(_ actual: JSON, _ expected: JSON) -> JSON {
  guard case .object = actual, let keys = expected.members?.map(\.key) else {
    return actual
  }

  return .object(keys.map { JSON.Member(key: $0, value: actual[$0] ?? .null) })
}

/// A result, with every `error` inside it narrowed to what the case names.
private func narrow(_ actual: JSON, _ expected: JSON) -> JSON {
  guard case .object(let members) = actual, case .object = expected else {
    return actual
  }

  return .object(
    members.map { member in
      if member.key == "error", let wanted = expected["error"] {
        return JSON.Member(key: "error", value: asExpected(member.value, wanted))
      }

      return member
    }
  )
}
