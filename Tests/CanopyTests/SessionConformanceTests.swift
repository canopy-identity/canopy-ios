import Foundation
import Testing

@testable import Canopy

/// The session conformance cases Canopy publishes at
/// `https://canopy-io.com/conformance/session.json`: what a client signing a person in through
/// the hosted login must do, as cases a test suite replays.
///
/// `Resources/session-conformance.json` is generated, never edited by hand:
/// `swift run --package-path Tools generate` writes it, and
/// `swift run --package-path Tools generate --check` fails when it is stale.
///
/// Every case is replayed through the real `CanopyClient` with these stand-ins and no per-case
/// handling: a transport that checks each request against the case and answers it with the
/// case's canned response, a clock the case moves, an in-memory token store, and a browser sheet
/// that records where the client sends the person and returns the address the case names. The
/// format is specified in Canopy's repository (`apps/canopy-api/src/oauth/conformance/types.ts`).
///
/// A native sign-in is one call: `signIn()` opens the sheet and returns when the sheet is sent
/// back. The replay maps the format's `sign_in` to starting that call (the step settles once the
/// sheet is open), and its `handle_redirect` to the sheet being sent to the case's address, the
/// result being what `signIn()` then returns. A case that asks for something that mapping cannot
/// express fails at that step, naming the reason; the replay never bends a call to make a case
/// pass. What only a browser page can do is marked by the cases themselves (`page_redirect`), and
/// those cases are skipped by name.
@Suite("Session conformance")
struct SessionConformanceTests {
  /// The format version this replay understands.
  static let formatVersion = 1
  /// Every capability the format names, as this replay knows them.
  static let knownCapabilities: Set<String> = ["page_redirect", "silent_resume"]
  /// What `CanopyClient` can do. It has no `page_redirect`: a native sign-in is answered through
  /// the browser sheet it opened, never by a page load the client is handed an address on. It
  /// has no `silent_resume`: it keeps its session in a `TokenStore` and restores it from there,
  /// rather than resuming Canopy's session through the browser on every launch.
  static let capabilities: Set<String> = []

  static let bundle: JSON = {
    guard
      let url = Foundation.Bundle.module.url(
        forResource: "session-conformance",
        withExtension: "json"
      ),
      let data = try? Data(contentsOf: url),
      let bundle = try? JSONReader.parse(data)
    else {
      return .null
    }

    return bundle
  }()

  static var caseNames: [String] {
    (bundle["cases"]?.array ?? []).compactMap { $0["name"]?.string }
  }

  /// A replayer refuses a version of the format it does not know, so a new version is a change
  /// this SDK must be taught before it can pass.
  @Test("the bundle is version 1 of the format")
  func versionIsOne() {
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
    let unknown = (Self.bundle["cases"]?.array ?? []).flatMap { testCase in
      (testCase["requires"]?.array ?? []).compactMap(\.string)
        .filter { !Self.knownCapabilities.contains($0) }
        .map { "\(testCase["name"]?.string ?? "?"): \($0)" }
    }

    #expect(unknown == [])
  }

  /// The cases that require a capability `CanopyClient` lacks.
  static var skippedCaseNames: [String] {
    (bundle["cases"]?.array ?? []).filter { !lacking($0).isEmpty }.compactMap { $0["name"]?.string }
  }

  /// The cases this replay runs.
  static var runnableCaseNames: [String] {
    (bundle["cases"]?.array ?? []).filter { lacking($0).isEmpty }.compactMap { $0["name"]?.string }
  }

  static var skipReason: Comment {
    let names = (bundle["cases"]?.array ?? []).compactMap { testCase -> String? in
      let lacking = lacking(testCase)

      guard !lacking.isEmpty, let name = testCase["name"]?.string else {
        return nil
      }

      return "\(name) (requires \(lacking.joined(separator: ", ")))"
    }

    return Comment(
      rawValue: "Not replayed, because CanopyClient lacks a capability they require: "
        + names.joined(separator: "; ")
    )
  }

  private static func lacking(_ testCase: JSON) -> [String] {
    (testCase["requires"]?.array ?? []).compactMap(\.string).filter { !capabilities.contains($0) }
  }

  /// Listed, and reported as skipped with the reason, so a skipped case is never counted as run.
  @Test(
    "case skipped",
    .disabled(SessionConformanceTests.skipReason),
    arguments: SessionConformanceTests.skippedCaseNames
  )
  func skipped(_ name: String) {}

  @Test("every case is either replayed or skipped")
  func everyCaseIsAccountedFor() {
    #expect(
      Set(Self.runnableCaseNames).union(Self.skippedCaseNames) == Set(Self.caseNames)
    )
  }

  @Test("case", arguments: SessionConformanceTests.runnableCaseNames)
  func replay(_ name: String) async throws {
    let testCase = try #require(
      Self.bundle["cases"]?.array?.first { $0["name"]?.string == name }
    )
    let replay = Replay(testCase)

    do {
      try await replay.run()
    } catch let stopped as NotExpressible {
      Issue.record("\(name) stopped at \(stopped.step): \(stopped.reason)")
    }

    await replay.closeOpenSheet()
  }
}

/// A case that asks for something a native sign-in cannot express, at the step where it does: the
/// case fails there.
struct NotExpressible: Error {
  let step: String
  let reason: String
}

/// What a call did: returned (`nil` for no result), or failed with an error as the cases write
/// one.
enum Settled: Sendable {
  case result(JSON?)
  case error(JSON)
}

/// One case's replay: the stand-ins, the client, and the sign-in waiting on its sheet.
final class Replay {
  private let testCase: JSON
  private let world: ReplayWorld
  private let clock = Locked(replayStart)
  private let ended = Locked<[CanopyError]>([])
  private let client: CanopyClient
  private var signInWaiting: Task<Settled, Never>?

  init(_ testCase: JSON) {
    let config = testCase["client"] ?? .null
    let world = ReplayWorld(testCase: testCase)
    let clock = clock
    let ended = ended

    self.testCase = testCase
    self.world = world
    client = CanopyClient(
      configuration: HostedConfiguration(
        issuer: URL(string: config["issuer"]?.string ?? "") ?? URL(fileURLWithPath: "/"),
        clientID: config["client_id"]?.string ?? "",
        redirectURI: URL(string: config["redirect_uri"]?.string ?? "")
          ?? URL(fileURLWithPath: "/"),
        scopes: config["scopes"]?.array?.compactMap(\.string) ?? CanopyClient.defaultScopes,
        postLogoutRedirectURI: config["post_logout_redirect_uri"]?.string.flatMap(URL.init)
      ),
      store: InMemoryTokenStore(),
      transport: world,
      authenticator: world,
      clock: SessionClock(
        now: { Date(timeIntervalSince1970: clock.current) },
        batchWindow: { await world.batchGate() }
      ),
      random: .system,
      onSessionEnd: { error in ended.withLock { $0.append(error) } }
    )
  }

  func run() async throws {
    if let session = testCase["session"] {
      await establish(session["token_response"] ?? .null)
    }

    for (index, step) in (testCase["steps"]?.array ?? []).enumerated() {
      try await runStep(step, label: "step \(index)")
    }
  }

  /// Close a sheet a failed case left open, so its sign-in returns.
  func closeOpenSheet() async {
    if let signInWaiting {
      await world.resolveSheet(.failure(CancellationError()))
      _ = await signInWaiting.value
      self.signInWaiting = nil
    }
  }

  /// Reach the case's starting session by signing in: a sign-in whose code exchange is answered
  /// with the case's token response, at the clock's start. Its captures stand for the steps;
  /// its requests are not theirs.
  private func establish(_ tokenResponse: JSON) async {
    let client = client
    let (task, opened) = await startWithSheet { try await client.signIn() }

    guard opened, let authorize = await world.popNavigation() else {
      Issue.record("the starting session was not reached: no sheet opened")

      return
    }

    let query = queryOf(authorize)

    for name in ["state", "nonce", "code_challenge"] {
      await world.capture(name, query[name] ?? "")
    }

    await world.setSetupAnswer(.object(["status": .number(200), "body": tokenResponse]))
    await world.resolveSheet(
      .success(
        address(
          testCase["client"]?["redirect_uri"]?.string ?? "",
          [("code", "conformance-setup-code"), ("state", query["state"] ?? "")]
        )
      )
    )

    let settled = await task.value

    await world.setSetupAnswer(nil)

    if case .error(let error) = settled {
      Issue.record("the starting session was not reached: \(error)")
    }
  }

  private func runStep(_ step: JSON, label: String) async throws {
    if let seconds = step["advance_clock_seconds"].flatMap(number) {
      clock.withLock { $0 += seconds }

      return
    }

    if step["reload"] != nil {
      throw NotExpressible(
        step: label,
        reason: "a reload has no native equivalent outside silent_resume"
      )
    }

    let navigatedFrom = await world.navigations.count
    let endedFrom = ended.current.count

    await world.expect(step["exchanges"]?.array ?? [])

    if let together = step["together"]?.array {
      try await runTogether(together, label: label)
    } else {
      let call = step["call"] ?? .null
      let settled = try await run(call, label: label)

      await checkCall(settled, step["expect"] ?? .object([]), "\(label) \(name(of: call))")
    }

    expectEqual(
      label + " requests", .array(await world.unmadeExchanges().map(JSON.string)), .array([]))
    await checkEffects(step["expect"], navigatedFrom: navigatedFrom, endedFrom: endedFrom, label)
    expectEqual(
      label + " requests and navigations", .array(await world.takeProblems().map(JSON.string)),
      .array([]))
  }

  /// Calls made together: each is started, in order, and the replay waits until the client has
  /// taken it before starting the next; only then are answers delivered.
  private func runTogether(_ together: [JSON], label: String) async throws {
    let client = client
    var tasks: [Task<Settled, Never>] = []

    await world.hold()

    for entry in together {
      let call = await world.resolve(entry["call"] ?? .null)
      let before = await client.session.callsReceived

      guard Self.sessionCalls.contains(name(of: call)) else {
        await world.release()

        throw NotExpressible(step: label, reason: "\(name(of: call)) made together with others")
      }

      tasks.append(Self.spawn(call, on: client))

      while await client.session.callsReceived == before {
        await Task.yield()
      }
    }

    await world.release()

    for (index, entry) in together.enumerated() {
      let call = entry["call"] ?? .null

      await checkCall(
        await tasks[index].value,
        entry["expect"] ?? .object([]),
        "\(label) \(name(of: call))\(together.count > 1 ? " #\(index)" : "")"
      )
    }
  }

  // MARK: - Calls

  /// The calls that reach the session directly, as one call each.
  private static let sessionCalls: Set<String> = [
    "get_access_token", "refresh", "check_permission", "check_permissions", "list_permissions",
    "list_organizations",
  ]

  private func name(of call: JSON) -> String {
    call["name"]?.string ?? "?"
  }

  private func run(_ raw: JSON, label: String) async throws -> Settled {
    let call = await world.resolve(raw)

    switch name(of: call) {
    case "sign_in":
      return try await signIn(call, label: label)
    case "handle_redirect":
      return try await handleRedirect(call, label: label)
    case "sign_out":
      return await signOut()
    case "start":
      throw NotExpressible(
        step: label,
        reason: "start resumes Canopy's session through the browser (silent_resume)"
      )
    default:
      return await Self.direct(call, on: client)
    }
  }

  private func signIn(_ call: JSON, label: String) async throws -> Settled {
    if call["return_to"] != nil {
      throw NotExpressible(
        step: label,
        reason: "sign_in names return_to, an address the client holds across the redirect and "
          + "hands back with the answer. A native signIn() returns to its own caller, so "
          + "CanopyClient has no return_to."
      )
    }

    var options = SignInOptions()

    options.prompt = call["prompt"]?.string.flatMap(SignInOptions.Prompt.init(rawValue:))
    options.organization = call["organization"]?.string
    options.loginHint = call["login_hint"]?.string
    options.uiLocales = call["ui_locales"]?.string

    let client = client
    let chosen = options
    let (task, opened) = await startWithSheet { try await client.signIn(chosen) }

    if opened {
      signInWaiting = task

      return .result(nil)
    }

    return await task.value
  }

  private func handleRedirect(_ call: JSON, label: String) async throws -> Settled {
    var pairs: [(String, String)] = []

    for member in call["query"]?.members ?? [] {
      pairs.append((member.key, member.value.string ?? member.value.description))
    }

    let url = address(call["url"]?.string ?? "", pairs)
    let query = queryOf(url)

    guard let waiting = signInWaiting else {
      throw NotExpressible(
        step: label,
        reason: "handle_redirect with no sign-in waiting on the browser sheet. A native app "
          + "receives the redirect only as the answer to the sheet its own signIn() opened, "
          + "once; there is no other way to hand the client an address."
      )
    }

    guard query["state"] != nil, query["code"] != nil || query["error"] != nil else {
      throw NotExpressible(
        step: label,
        reason: "handle_redirect with an address that carries no answer, after which the case "
          + "expects the sign-in to stay open. The sheet closes on the first address it is sent "
          + "to, so a native sign-in cannot stay open; CanopyClient ends it with "
          + "CancellationError."
      )
    }

    await world.resolveSheet(.success(url))
    signInWaiting = nil

    switch await waiting.value {
    case .result:
      return .result(.object(["status": .string("signed-in")]))
    case .error(let error) where error["kind"] == .string("refused"):
      return .result(.object(["status": .string("error"), "error": error]))
    case .error(let error):
      return .error(error)
    }
  }

  /// Sign out, answering the end-session sheet as Canopy does: with a post-logout address, it
  /// sends the sheet there with the `state` it was given; without one, it shows its signed-out
  /// page and the person closes the sheet.
  private func signOut() async -> Settled {
    let client = client
    let (task, opened) = await startWithSheet { try await client.signOut() }

    if opened {
      let navigation = await world.navigations.last
      let state = navigation.flatMap { queryOf($0)["state"] }

      if let postLogout = testCase["client"]?["post_logout_redirect_uri"]?.string {
        await world.resolveSheet(.success(address(postLogout, state.map { [("state", $0)] } ?? [])))
      } else {
        await world.resolveSheet(.failure(CancellationError()))
      }
    }

    return await task.value
  }

  /// Start `body` and return once it has opened the browser sheet, or has finished without.
  private func startWithSheet(_ body: @escaping @Sendable () async throws -> Void) async -> (
    Task<Settled, Never>, opened: Bool
  ) {
    let done = Locked(false)
    let task = Self.spawn(body, done: done)

    while true {
      if await world.sheetIsOpen {
        return (task, true)
      }

      if done.current {
        return (task, false)
      }

      await Task.yield()
    }
  }

  private static func spawn(_ call: JSON, on client: CanopyClient) -> Task<Settled, Never> {
    Task { await direct(call, on: client) }
  }

  private static func spawn(
    _ body: @escaping @Sendable () async throws -> Void,
    done: Locked<Bool>
  ) -> Task<Settled, Never> {
    Task {
      let settled = await settle {
        try await body()

        return nil
      }

      done.withLock { $0 = true }

      return settled
    }
  }

  /// A call that needs no sheet, made on `client`.
  private static func direct(_ call: JSON, on client: CanopyClient) async -> Settled {
    let nodeID = call["node_id"]?.string
    let permission = call["permission"]?.string ?? ""

    return await settle {
      switch call["name"]?.string {
      case "get_access_token":
        return try await client.getAccessToken().map(JSON.string) ?? .null
      case "refresh":
        try await client.refresh()

        return nil
      case "check_permission":
        return .bool(try await client.checkPermission(permission, nodeID: nodeID))
      case "check_permissions":
        let checks = (call["checks"]?.array ?? []).map {
          PermissionCheck($0["permission"]?.string ?? "", nodeID: $0["node_id"]?.string)
        }

        return .array(try await client.checkPermissions(checks).map(JSON.bool))
      case "permission_state":
        return stateJSON(await client.getPermissionState(permission, nodeID: nodeID))
      case "list_permissions":
        return .array(try await client.listPermissions().map(JSON.string))
      case "list_organizations":
        return .array(try await client.listOrganizations().map(organizationJSON))
      case "organizations_state":
        return organizationsStateJSON(await client.getOrganizationsState())
      default:
        return .string("the replay does not know the call \(call["name"]?.description ?? "?")")
      }
    }
  }

  private static func settle(_ body: () async throws -> JSON?) async -> Settled {
    do {
      return .result(try await body())
    } catch {
      return .error(errorJSON(error))
    }
  }

  // MARK: - Checking

  /// What a call did, against what the case says it does.
  private func checkCall(_ settled: Settled, _ expect: JSON, _ label: String) async {
    if let expectedError = expect["error"] {
      switch settled {
      case .error(let error):
        expectEqual(label, asExpected(error, expectedError), expectedError)
      case .result(let result):
        expectEqual(label, .object(["result": result ?? .null]), expectedError)
      }

      return
    }

    let expected: JSON? =
      if let result = expect["result"] {
        await world.resolve(result)
      } else {
        nil
      }

    switch settled {
    case .error(let error):
      expectEqual(label, .object(["error": error]), expected ?? .null)
    case .result(let result):
      guard let expected else {
        return
      }

      expectEqual(label, narrow(result ?? .null, expected), expected)
    }
  }

  /// What a step left behind: the session, its reported ends and any navigation.
  private func checkEffects(
    _ effects: JSON?,
    navigatedFrom: Int,
    endedFrom: Int,
    _ label: String
  ) async {
    let navigations = Array(await world.navigations.dropFirst(navigatedFrom))

    if let navigation = effects?["navigation"] {
      expectEqual("\(label) navigations", .number(Double(navigations.count)), .number(1))

      if let first = navigations.first {
        expectEqual(
          "\(label) navigation",
          .string(originAndPath(first)),
          navigation["url"] ?? .null
        )
        await world.matchQuery(queryOf(first), navigation["query"], "\(label) navigation query")
      }
    } else {
      expectEqual(
        "\(label) navigations",
        .array(navigations.map { .string($0.absoluteString) }),
        .array([])
      )
    }

    let expectedEnded = effects?["session_ended"]?.array ?? []
    let reported = Array(ended.current.dropFirst(endedFrom)).enumerated().map { index, error in
      asExpected(
        errorJSON(error),
        index < expectedEnded.count ? expectedEnded[index] : .object([])
      )
    }

    expectEqual("\(label) session ended", .array(reported), .array(expectedEnded))

    guard let session = effects?["session"]?.members else {
      return
    }

    let snapshot = await client.getSnapshot()
    var actual: [JSON.Member] = []
    var expected: [JSON.Member] = []

    for member in session {
      let value: JSON

      switch member.key {
      case "signed_in":
        value = .bool(await client.isSignedIn())
      case "status":
        value = .string(statusName(snapshot.status))
      case "error":
        value = snapshot.error.map { asExpected(errorJSON($0), member.value) } ?? .null
      case "id_token":
        value = await client.getClaims().map { claimsJSON($0.values) } ?? .null
      case "access_token":
        value = await client.getAccessTokenClaims().map { claimsJSON($0.values) } ?? .null
      default:
        value = .string("not reported")
      }

      let wanted =
        member.key == "id_token" || member.key == "access_token"
        ? await world.claimsOf(member.value.string ?? "") : member.value

      actual.append(JSON.Member(key: member.key, value: value))
      expected.append(JSON.Member(key: member.key, value: wanted))
    }

    expectEqual("\(label) session", .object(actual), .object(expected))
  }

  private func address(_ base: String, _ pairs: [(String, String)]) -> URL {
    let query = pairs.map { "\(queryEscape($0.0))=\(queryEscape($0.1))" }.joined(separator: "&")
    let separator = base.contains("?") ? "&" : "?"

    return URL(string: query.isEmpty ? base : base + separator + query)
      ?? URL(fileURLWithPath: "/")
  }
}

private func expectEqual(_ label: String, _ actual: JSON, _ expected: JSON) {
  if actual != expected {
    Issue.record("\(label): got \(actual), expected \(expected)")
  }
}

/// An error as the cases write it: what kind, and what the client says of it.
private func errorJSON(_ error: any Error) -> JSON {
  guard let error = error as? CanopyError else {
    return .object(["kind": .string("not a CanopyError: \(error)")])
  }

  switch error {
  case .refused(let code, _, let status, let retryAfter, _):
    var members = [JSON.Member(key: "kind", value: .string("refused"))]

    members.append(JSON.Member(key: "code", value: .string(code)))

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
  if case .array(let values) = actual, case .array(let wanted) = expected {
    return .array(
      values.enumerated().map { index, value in
        narrow(value, index < wanted.count ? wanted[index] : .null)
      }
    )
  }

  guard case .object(let members) = actual, case .object = expected else {
    return actual
  }

  return .object(
    members.map { member in
      if member.key == "error", let wanted = expected["error"] {
        return JSON.Member(key: "error", value: asExpected(member.value, wanted))
      }

      return JSON.Member(
        key: member.key, value: narrow(member.value, expected[member.key] ?? .null))
    }
  )
}

private func statusName(_ status: SessionSnapshot.Status) -> String {
  switch status {
  case .loading:
    return "loading"
  case .signedIn:
    return "signed-in"
  case .signedOut:
    return "signed-out"
  }
}

private func stateJSON(_ state: PermissionState) -> JSON {
  switch state {
  case .loading:
    return .object(["status": .string("loading")])
  case .allowed:
    return .object(["status": .string("allowed")])
  case .denied(let reason):
    return .object(["status": .string("denied"), "reason": reason.map(JSON.string) ?? .null])
  case .error(let error):
    return .object(["status": .string("error"), "error": errorJSON(error)])
  }
}

private func organizationJSON(_ organization: Organization) -> JSON {
  .object([
    "id": .string(organization.id),
    "name": .string(organization.name),
    "slug": .string(organization.slug),
    "roles": .array(
      organization.roles.map { .object(["id": .string($0.id), "name": .string($0.name)]) }
    ),
    "administers": .bool(organization.administers),
    "portal_access": .bool(organization.portalAccess),
  ])
}

private func organizationsStateJSON(_ state: OrganizationsState) -> JSON {
  switch state {
  case .loading:
    return .object(["status": .string("loading")])
  case .loaded(let organizations):
    return .object([
      "status": .string("loaded"), "organizations": .array(organizations.map(organizationJSON)),
    ])
  case .error(let error):
    return .object(["status": .string("error"), "error": errorJSON(error)])
  }
}

/// Claims as the SDK reports them, as JSON to compare with what the token was served with.
private func claimsJSON(_ values: [String: JSONValue]) -> JSON {
  func convert(_ value: JSONValue) -> JSON {
    switch value {
    case .null:
      return .null
    case .bool(let value):
      return .bool(value)
    case .number(let value):
      return .number(value)
    case .string(let value):
      return .string(value)
    case .array(let values):
      return .array(values.map(convert))
    case .object(let object):
      return .object(object.map { JSON.Member(key: $0.key, value: convert($0.value)) })
    }
  }

  return .object(values.map { JSON.Member(key: $0.key, value: convert($0.value)) })
}
