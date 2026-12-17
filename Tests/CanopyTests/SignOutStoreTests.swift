import Foundation
import Security
import Testing

@testable import Canopy

/// A sign-out forgets the session first, whatever fails after it, and a store that cannot delete
/// it is never read back: the next launch starts signed out, and the deletion is tried again.
/// A store that cannot be written is written again at the next call.
@Suite("Sign-out and the store")
struct SignOutStoreTests {
  // MARK: - Hosted Login

  @Test("with no network, a hosted sign-out still forgets the session, then throws")
  func hostedSignOutOffline() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.transport.setDiscoveryStatus(503)

    // A fresh client, whose discovery document is not yet read.
    let offline = TestClient(transport: test.transport, store: test.store)

    try await offline.client.restoreSession()

    await #expect(throws: CanopyError.self) { try await offline.client.signOut() }

    #expect(await !offline.client.isSignedIn())
    #expect(await offline.client.getSnapshot().status == .signedOut)
    #expect(test.store.box.current == nil)
    #expect(await offline.sheet.opened.isEmpty)
    #expect(offline.ended.current.isEmpty)
  }

  /// The answer that brings the end-session sheet back on the post-logout address, with the
  /// state it was sent.
  private static let backWithState: @Sendable (URL) -> Result<URL, any Error> = { url in
    .success(URL(string: "\(Fixture.postLogout)?state=\(queryOf(url)["state"] ?? "")") ?? url)
  }

  @Test("a revocation with no answer, then the sheet back with its state: Canopy ended it")
  func hostedSignOutUnansweredThenBack() async throws {
    let test = TestClient()

    try await test.signIn()

    let opened = await test.sheet.opened.count

    await test.transport.scriptFailure("/oauth/revoke")
    await test.sheet.setAnswer(Self.backWithState)

    try await test.client.signOut()

    #expect(await test.sheet.opened.count == opened + 1)
    #expect(await test.client.getSnapshot().status == .signedOut)
    #expect(test.store.box.current == nil)
  }

  @Test("a revocation with no answer, then the sheet closed: throws unreachable, signed out")
  func hostedSignOutUnansweredThenClosed() async throws {
    let test = TestClient()

    try await test.signIn()

    let opened = await test.sheet.opened.count

    await test.transport.scriptFailure("/oauth/revoke")
    await test.sheet.setAnswer { _ in .failure(CancellationError()) }

    let error = await #expect(throws: CanopyError.self) { try await test.client.signOut() }

    #expect(error.map(Self.isUnreachable) == true)
    #expect(await test.transport.requests(to: "/oauth/revoke").count == 1)
    #expect(await test.sheet.opened.count == opened + 1)
    #expect(await test.client.getSnapshot().status == .signedOut)
    #expect(test.store.box.current == nil)
  }

  @Test(
    "a revocation Canopy answered, then the sheet closed: quiet, whatever the answer",
    arguments: [200, 400, 503])
  func hostedSignOutAnsweredThenClosed(_ status: Int) async throws {
    let test = TestClient()

    try await test.signIn()

    let opened = await test.sheet.opened.count

    await test.transport.script(
      "/oauth/revoke",
      status == 200
        ? HTTPResponse(status: 200)
        : Fixture.json(status, .object(["error": .string("invalid_request")])))
    await test.sheet.setAnswer { _ in .failure(CancellationError()) }

    try await test.client.signOut()

    #expect(await test.sheet.opened.count == opened + 1)
    #expect(await test.client.getSnapshot().status == .signedOut)
    #expect(test.store.box.current == nil)
  }

  @Test("with no post-logout address, a revocation with no answer and the sheet closed is quiet")
  func hostedSignOutUnansweredWithoutPostLogout() async throws {
    let test = TestClient(postLogout: nil)

    try await test.signIn()

    let opened = await test.sheet.opened.count

    await test.transport.scriptFailure("/oauth/revoke")
    await test.sheet.setAnswer { _ in .failure(CancellationError()) }

    try await test.client.signOut()

    #expect(await test.sheet.opened.count == opened + 1)
    #expect(await test.client.getSnapshot().status == .signedOut)
    #expect(test.store.box.current == nil)
  }

  @Test("with no end-session endpoint, a revocation with no answer throws unreachable")
  func hostedSignOutUnansweredWithoutEndSession() async throws {
    let test = TestClient()

    guard case .object(let members) = Fixture.discovery else {
      Issue.record("the discovery fixture is not an object")

      return
    }

    await test.transport.setDiscovery(
      .object(members.filter { $0.key != "end_session_endpoint" }))
    try await test.signIn()

    let opened = await test.sheet.opened.count

    await test.transport.scriptFailure("/oauth/revoke")

    let error = await #expect(throws: CanopyError.self) { try await test.client.signOut() }

    #expect(error.map(Self.isUnreachable) == true)
    #expect(await test.sheet.opened.count == opened)
    #expect(await test.client.getSnapshot().status == .signedOut)
    #expect(test.store.box.current == nil)
  }

  @Test("a sign-out whose own task is cancelled during the revocation is never unreachable")
  func hostedSignOutCancelledDuringRevocation() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.transport.scriptFailure("/oauth/revoke", URLError(.cancelled))
    await test.transport.pause("/oauth/revoke")
    await test.sheet.setAnswer { _ in .failure(CancellationError()) }

    let client = test.client
    let signingOut = Task { try await client.signOut() }

    while await !test.transport.isWaiting("/oauth/revoke") {
      await Task.yield()
    }

    signingOut.cancel()
    await test.transport.resume("/oauth/revoke")

    let result = await signingOut.result

    if case .failure(let error as CanopyError) = result {
      #expect(!Self.isUnreachable(error))
    }

    #expect(await test.client.getSnapshot().status == .signedOut)
    #expect(test.store.box.current == nil)
  }

  private static func isUnreachable(_ error: CanopyError) -> Bool {
    if case .unreachable = error {
      return true
    }

    return false
  }

  @Test("a hosted sign-out with a store it cannot read or delete ends signed out, then throws")
  func hostedSignOutUnreadableStore() async throws {
    let pendingWipe = MemoryPendingWipe()
    let first = TestClient()

    try await first.signIn()

    first.store.readFails.withLock { $0 = true }
    first.store.deleteFails.withLock { $0 = true }

    let test = TestClient(store: first.store, pendingWipe: pendingWipe)

    await test.sheet.setAnswer { url in
      .success(URL(string: "\(Fixture.postLogout)?state=\(queryOf(url)["state"] ?? "")") ?? url)
    }

    let error = await #expect(throws: KeychainTokenStore.Failure.self) {
      try await test.client.signOut()
    }

    #expect(error?.status == errSecNotAvailable)
    #expect(await test.client.getSnapshot().status == .signedOut)
    #expect(await test.sheet.opened.count == 1)
    #expect(pendingWipe.isOwed)

    // The next launch, with the Keychain back: the session is deleted, not restored.
    first.store.readFails.withLock { $0 = false }
    first.store.deleteFails.withLock { $0 = false }

    let next = TestClient(store: first.store, pendingWipe: pendingWipe)

    try await next.client.restoreSession()

    #expect(await next.client.getSnapshot().status == .signedOut)
    #expect(first.store.box.current == nil)
    #expect(!pendingWipe.isOwed)
  }

  @Test("a deletion that fails at sign-out is owed: the next launch never restores the session")
  func failedDeletionIsNotRestored() async throws {
    let pendingWipe = MemoryPendingWipe()
    let test = TestClient(pendingWipe: pendingWipe, postLogout: nil)

    try await test.signIn()
    await test.sheet.setAnswer { _ in .failure(CancellationError()) }
    test.store.deleteFails.withLock { $0 = true }

    await #expect(throws: KeychainTokenStore.Failure.self) { try await test.client.signOut() }

    #expect(await !test.client.isSignedIn())
    #expect(await test.transport.requests(to: "/oauth/revoke").count == 1)
    #expect(await test.sheet.opened.count == 2)
    #expect(test.store.box.current != nil)
    #expect(pendingWipe.isOwed)

    // The next launch, whose deletion fails again: still signed out, still owed.
    let stillFailing = TestClient(store: test.store, pendingWipe: pendingWipe)

    try await stillFailing.client.restoreSession()

    #expect(await stillFailing.client.getSnapshot().status == .signedOut)
    #expect(try await stillFailing.client.getAccessToken() == nil)
    #expect(pendingWipe.isOwed)

    // And the one after, whose deletion succeeds.
    test.store.deleteFails.withLock { $0 = false }

    let next = TestClient(store: test.store, pendingWipe: pendingWipe)

    try await next.client.restoreSession()

    #expect(await next.client.getSnapshot().status == .signedOut)
    #expect(test.store.box.current == nil)
    #expect(!pendingWipe.isOwed)
  }

  @Test("a sign-in after a failed deletion writes over it, and the next launch restores it")
  func signInAfterFailedDeletion() async throws {
    let pendingWipe = MemoryPendingWipe()
    let test = TestClient(pendingWipe: pendingWipe, postLogout: nil)

    try await test.signIn()
    await test.sheet.setAnswer { _ in .failure(CancellationError()) }
    test.store.deleteFails.withLock { $0 = true }

    await #expect(throws: KeychainTokenStore.Failure.self) { try await test.client.signOut() }

    test.store.deleteFails.withLock { $0 = false }
    try await test.signIn(access: Fixture.accessToken("a9"), refresh: "refresh-9")

    #expect(!pendingWipe.isOwed)
    #expect(test.store.stored?.refreshToken == "refresh-9")

    let next = TestClient(store: test.store, pendingWipe: pendingWipe)

    try await next.client.restoreSession()

    #expect(await next.client.getSnapshot().status == .signedIn)
    #expect(try await next.client.getAccessToken() == Fixture.accessToken("a9"))
  }

  @Test("a stored session written by a sign-in before the owed deletion is read stands")
  func signInBeforeRestoreSettlesWipe() async throws {
    let pendingWipe = MemoryPendingWipe()

    pendingWipe.owe()

    let test = TestClient(pendingWipe: pendingWipe)

    try await test.signIn()

    #expect(!pendingWipe.isOwed)

    let next = TestClient(store: test.store, pendingWipe: pendingWipe)

    try await next.client.restoreSession()

    #expect(await next.client.getSnapshot().status == .signedIn)
  }

  // MARK: - Writing

  @Test("a refreshed session the store could not write is written at the next call")
  func failedWriteIsRetried() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.transport.script(
      "/oauth/token",
      Fixture.tokenResponse(access: Fixture.accessToken("a2"), refresh: "refresh-2", idToken: nil)
    )
    test.store.writeFails.withLock { $0 = true }

    try await test.client.refresh()

    #expect(test.store.stored?.refreshToken == "refresh-1")

    test.store.writeFails.withLock { $0 = false }

    #expect(try await test.client.getAccessToken() == Fixture.accessToken("a2"))
    #expect(test.store.stored?.refreshToken == "refresh-2")
  }

  // MARK: - Direct API

  @Test("a Direct sign-out whose deletion fails throws after logout, and is never restored")
  func directFailedDeletion() async throws {
    let pendingWipe = MemoryPendingWipe()
    let world = DirectStoreWorld(pendingWipe: pendingWipe)

    await world.transport.script(DirectStoreWorld.path("login"), DirectStoreWorld.signedIn())
    _ = try await world.client.signInWithPassword(email: "ada@example.test", password: "pw")

    world.store.deleteFails.withLock { $0 = true }
    await world.transport.script(DirectStoreWorld.path("logout"), HTTPResponse(status: 204))

    await #expect(throws: KeychainTokenStore.Failure.self) { try await world.client.signOut() }

    #expect(await !world.client.isSignedIn())
    #expect(await world.transport.requests(to: DirectStoreWorld.path("logout")).count == 1)
    #expect(world.store.box.current != nil)
    #expect(pendingWipe.isOwed)

    let next = DirectStoreWorld(store: world.store, pendingWipe: pendingWipe)
    let result = try await next.client.start()

    #expect(result == .signedOut)
    #expect(await next.transport.requests(to: DirectStoreWorld.path("refresh")).isEmpty)
  }

  @Test("a Direct refresh in flight when the session is forgotten has its session ended")
  func directSignOutEndsRefreshInFlight() async throws {
    let world = DirectStoreWorld(pendingWipe: MemoryPendingWipe())

    await world.transport.script(DirectStoreWorld.path("login"), DirectStoreWorld.signedIn())
    _ = try await world.client.signInWithPassword(email: "ada@example.test", password: "pw")
    await world.transport.pause(DirectStoreWorld.path("refresh"))
    await world.transport.script(
      DirectStoreWorld.path("refresh"),
      Fixture.json(
        200,
        .object([
          "data": .object([
            "access_token": .string(Fixture.accessToken("a2")),
            "token_type": .string("Bearer"),
            "expires_in": .number(900),
            "refresh_token": .string("refresh-2"),
            "identity": .object([
              "id": .string("person-1"), "email": .string("ada@example.test"),
              "first_name": .string("Ada"), "last_name": .string("Lovelace"),
            ]),
          ])
        ])))
    await world.transport.script(DirectStoreWorld.path("logout"), HTTPResponse(status: 204))
    await world.transport.script(DirectStoreWorld.path("logout"), HTTPResponse(status: 204))

    let client = world.client
    let refresh = Task { try await client.refresh() }

    while await !world.transport.isWaiting(DirectStoreWorld.path("refresh")) {
      await Task.yield()
    }

    try await world.client.signOut()
    await world.transport.resume(DirectStoreWorld.path("refresh"))

    let error = await #expect(throws: CanopyError.self) { try await refresh.value }
    let logouts = await world.transport.requests(to: DirectStoreWorld.path("logout"))

    #expect(error?.code == "session_changed")
    #expect(logouts.map { formOrJSON($0)["refresh_token"] } == ["refresh-1", "refresh-2"])
    #expect(logouts.last?.headers["Authorization"] == "Bearer \(Fixture.accessToken("a2"))")
    #expect(await !world.client.isSignedIn())
    #expect(world.store.box.current == nil)
  }

  @Test("a Direct refresh answered after an organization switch ends nothing")
  func directSwitchDuringRefreshKeepsSession() async throws {
    let world = DirectStoreWorld(pendingWipe: MemoryPendingWipe())
    let refresh = try await world.refreshHeldAfterSwitch()

    let error = await #expect(throws: CanopyError.self) { try await refresh.value }

    #expect(error?.code == "session_changed")
    #expect(await world.transport.requests(to: DirectStoreWorld.path("logout")).isEmpty)
    #expect(await world.client.isSignedIn())
    #expect(try await world.client.getAccessToken() == Fixture.accessToken("a3"))
    #expect(
      world.store.box.current.map { String(decoding: $0, as: UTF8.self) }?.contains("refresh-3")
        == true)
  }

  @Test("a Direct refresh answered after a switch and then a sign-out has its session ended")
  func directSwitchThenSignOutDuringRefresh() async throws {
    let world = DirectStoreWorld(pendingWipe: MemoryPendingWipe())

    await world.transport.script(DirectStoreWorld.path("logout"), HTTPResponse(status: 204))
    await world.transport.script(DirectStoreWorld.path("logout"), HTTPResponse(status: 204))

    let refresh = try await world.refreshHeldAfterSwitch(thenSignOut: true)

    let error = await #expect(throws: CanopyError.self) { try await refresh.value }
    let logouts = await world.transport.requests(to: DirectStoreWorld.path("logout"))

    #expect(error?.code == "session_changed")
    #expect(logouts.map { formOrJSON($0)["refresh_token"] } == ["refresh-3", "refresh-2"])
    #expect(await !world.client.isSignedIn())
  }

  @Test("a Direct sign-out with a store it cannot read still forgets the session")
  func directSignOutUnreadableStore() async throws {
    let pendingWipe = MemoryPendingWipe()
    let world = DirectStoreWorld(pendingWipe: pendingWipe)

    await world.transport.script(DirectStoreWorld.path("login"), DirectStoreWorld.signedIn())
    _ = try await world.client.signInWithPassword(email: "ada@example.test", password: "pw")

    world.store.readFails.withLock { $0 = true }
    world.store.deleteFails.withLock { $0 = true }

    let next = DirectStoreWorld(store: world.store, pendingWipe: pendingWipe)

    await #expect(throws: (any Error).self) { try await next.client.signOut() }

    #expect(await next.client.getSnapshot().status == .signedOut)
    #expect(pendingWipe.isOwed)
  }
}

/// A JSON request body's string members.
private func formOrJSON(_ request: HTTPRequest) -> [String: String] {
  guard let body = request.body,
    let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
  else {
    return [:]
  }

  return object.compactMapValues { $0 as? String }
}

/// A Direct API client over the stand-ins, with its store and owed deletion in view.
private struct DirectStoreWorld {
  let transport = ScriptedTransport()
  let store: SharedTokenStore
  let client: CanopyDirectClient

  init(store: SharedTokenStore = SharedTokenStore(), pendingWipe: MemoryPendingWipe) {
    self.store = store
    client = CanopyDirectClient(
      configuration: DirectConfiguration(
        baseURL: URL(string: "https://auth.example.test") ?? URL(fileURLWithPath: "/"),
        publishableKey: "pk_test"
      ),
      store: store,
      pendingWipe: pendingWipe,
      pendingStore: InMemoryTokenStore(),
      deviceStore: InMemoryTokenStore(),
      transport: transport,
      authenticator: ScriptedSheet(),
      passkeys: NoPasskeys(),
      clock: SessionClock(now: { Fixture.start }, batchWindow: {}),
      random: .system,
      onSessionEnd: nil
    )
  }

  static func path(_ route: String) -> String {
    "/v1/identity/auth/\(route)"
  }

  /// Sign in, start a refresh and hold its answer, switch organization (and sign out, when
  /// `thenSignOut`) while it is held, then let the refresh answer. Returns the refresh.
  func refreshHeldAfterSwitch(thenSignOut: Bool = false) async throws -> Task<Void, any Error> {
    let person: JSON = .object([
      "id": .string("person-1"), "email": .string("ada@example.test"),
      "first_name": .string("Ada"), "last_name": .string("Lovelace"),
    ])

    await transport.script(Self.path("login"), Self.signedIn())
    _ = try await client.signInWithPassword(email: "ada@example.test", password: "pw")
    await transport.pause(Self.path("refresh"))
    await transport.script(
      Self.path("refresh"),
      Fixture.json(
        200,
        .object([
          "data": .object([
            "access_token": .string(Fixture.accessToken("a2")),
            "token_type": .string("Bearer"),
            "expires_in": .number(900),
            "refresh_token": .string("refresh-2"),
            "identity": person,
          ])
        ])))
    await transport.script(
      Self.path("switch-organization"),
      Fixture.json(
        200,
        .object([
          "data": .object([
            "requires_mfa_challenge": .bool(false),
            "expires_in": .number(900),
            "access_token": .string(Fixture.accessToken("a3")),
            "token_type": .string("Bearer"),
            "refresh_token": .string("refresh-3"),
          ])
        ])))

    let client = client
    let refresh = Task { try await client.refresh() }

    while await !transport.isWaiting(Self.path("refresh")) {
      await Task.yield()
    }

    _ = try await client.switchOrganization("org-2")

    if thenSignOut {
      try await client.signOut()
    }

    await transport.resume(Self.path("refresh"))

    return refresh
  }

  /// A sign-in answer that opens a session.
  static func signedIn() -> HTTPResponse {
    Fixture.json(
      200,
      .object([
        "data": .object([
          "requires_mfa_challenge": .bool(false),
          "expires_in": .number(900),
          "identity": .object([
            "id": .string("person-1"), "email": .string("ada@example.test"),
            "first_name": .string("Ada"), "last_name": .string("Lovelace"),
          ]),
          "access_token": .string(Fixture.accessToken("a1")),
          "token_type": .string("Bearer"),
          "refresh_token": .string("refresh-1"),
        ])
      ]))
  }
}
