import Foundation
import Testing

@testable import Canopy

/// Both clients keep their session in the one `Session` actor, so refreshing, ending and signing
/// out behave the same whichever way the person signed in. The same steps run against each, and
/// only how they sign in and what their endpoints are called differ.
@Suite("Session layer")
struct SessionLayerTests {
  enum Kind: String, CaseIterable, Sendable {
    case hosted
    case direct
  }

  @Test(
    "refreshing, ending and signing out are the same for both clients", arguments: Kind.allCases)
  func sameSteps(_ kind: Kind) async throws {
    let harness = Harness(kind)

    // Neither client grows a session layer of its own.
    #expect(type(of: harness.session) == Session.self)

    // 1. Sign in.
    try await harness.signIn(refresh: "refresh-1")

    #expect(await harness.session.isSignedIn)
    #expect(harness.storedRefreshToken == "refresh-1")

    // 2. Past the expiry less the leeway, two calls together send one refresh, and both get the
    // new token.
    harness.advance(900 - Session.refreshLeeway + 1)
    await harness.transport.script(
      harness.refreshPath, harness.tokens(access: "access-2", refresh: "refresh-2"))
    await harness.transport.pause(harness.refreshPath)

    let before = await harness.session.callsReceived
    // Hosted Login's sign-in also posts to the token endpoint, to exchange its code.
    let earlier = await harness.transport.requests(to: harness.refreshPath).count
    let first = Task { try await harness.accessToken() }
    let second = Task { try await harness.accessToken() }

    while true {
      let waiting = await harness.transport.isWaiting(harness.refreshPath)
      let received = await harness.session.callsReceived

      if waiting && received >= before + 2 {
        break
      }

      await Task.yield()
    }

    await harness.transport.resume(harness.refreshPath)

    #expect(try await first.value == "access-2")
    #expect(try await second.value == "access-2")
    let refreshes = await harness.transport.requests(to: harness.refreshPath).dropFirst(earlier)

    #expect(refreshes.count == 1)
    #expect(refreshes.first.flatMap(harness.refreshTokenSent) == "refresh-1")

    // 3. The store holds the rotated refresh token.
    #expect(harness.storedRefreshToken == "refresh-2")

    // 4. A refused refresh ends the session, reported once.
    await harness.transport.script(harness.refreshPath, harness.refusedRefresh)

    await #expect(throws: CanopyError.self) { try await harness.refresh() }
    #expect(harness.reportedEnds.count == 1)
    #expect(await harness.session.snapshot.status == .signedOut)
    #expect(harness.storedRefreshToken == nil)

    // 5. Signed in again, a sign-out forgets the session before it asks Canopy to end it, and
    // carries the refresh token.
    try await harness.signIn(refresh: "refresh-3")

    let storedWhenAsked = Locked<Data??>(nil)
    let store = harness.store

    await harness.transport.script(harness.signOutPath) { _ in
      storedWhenAsked.withLock { $0 = .some(store.box.current) }

      return harness.signOutAnswer
    }

    try await harness.signOut()

    let signOut = try #require(await harness.transport.requests(to: harness.signOutPath).last)

    #expect(storedWhenAsked.current == .some(nil))
    #expect(harness.refreshTokenSent(in: signOut) == "refresh-3")
    #expect(await harness.session.isSignedIn == false)
    #expect(harness.reportedEnds.count == 1)
  }
}

extension SessionLayerTests {
  @Test("waiting for a restore in flight sees its outcome and starts none of its own")
  func restoreSettled() async throws {
    let first = Harness(.direct)

    try await first.signIn(refresh: "refresh-1")

    let second = Harness(.direct, store: first.store)
    let client = try #require(second.direct)

    // Nothing in flight: nothing is waited for and nothing is sent.
    await client.restoreSettled()
    #expect(await second.transport.requests(to: second.refreshPath).isEmpty)

    await second.transport.script(
      second.refreshPath, second.tokens(access: "access-2", refresh: "refresh-2"))
    await second.transport.pause(second.refreshPath)

    let starting = Task { try await client.start() }

    while await !second.transport.isWaiting(second.refreshPath) {
      await Task.yield()
    }

    #expect(await client.getSnapshot().status == .loading)

    let settled = Task {
      await client.restoreSettled()

      return await client.getSnapshot().status
    }

    // Let the waiter reach the refresh before it is answered.
    for _ in 0..<100 {
      await Task.yield()
    }

    await second.transport.resume(second.refreshPath)

    #expect(await settled.value == .signedIn)
    _ = try await starting.value
    #expect(await second.transport.requests(to: second.refreshPath).count == 1)
  }
}

/// One client over the stand-ins, with what its kind calls its endpoints.
private struct Harness: Sendable {
  let kind: SessionLayerTests.Kind
  let transport = ScriptedTransport()
  let store: SharedTokenStore
  let clock = Locked(Fixture.start)
  let ended = Locked<[CanopyError]>([])
  let hosted: TestClient?
  let direct: CanopyDirectClient?
  let session: Session

  static let baseURL = "https://auth.example.test"

  init(_ kind: SessionLayerTests.Kind, store: SharedTokenStore = SharedTokenStore()) {
    let clock = clock
    let ended = ended

    self.kind = kind
    self.store = store

    switch kind {
    case .hosted:
      let hosted = TestClient(transport: transport, store: store)

      self.hosted = hosted
      direct = nil
      session = hosted.client.session
    case .direct:
      let direct = CanopyDirectClient(
        configuration: DirectConfiguration(
          baseURL: URL(string: Self.baseURL) ?? URL(fileURLWithPath: "/"),
          publishableKey: "pk_test"
        ),
        store: store,
        pendingStore: InMemoryTokenStore(),
        deviceStore: InMemoryTokenStore(),
        transport: transport,
        authenticator: ScriptedSheet(),
        passkeys: NoPasskeys(),
        clock: SessionClock(now: { clock.current }, batchWindow: {}),
        random: .system,
        onSessionEnd: { error in ended.withLock { $0.append(error) } }
      )

      hosted = nil
      self.direct = direct
      session = direct.session
    }
  }

  var refreshPath: String {
    kind == .hosted ? "/oauth/token" : "/v1/identity/auth/refresh"
  }

  var signOutPath: String {
    kind == .hosted ? "/oauth/revoke" : "/v1/identity/auth/logout"
  }

  var reportedEnds: [CanopyError] {
    hosted?.ended.current ?? ended.current
  }

  func advance(_ seconds: TimeInterval) {
    hosted?.advance(seconds)
    clock.withLock { $0 = $0.addingTimeInterval(seconds) }
  }

  func signIn(refresh: String) async throws {
    if let hosted {
      try await hosted.signIn(access: Fixture.accessToken("a1"), refresh: refresh)

      return
    }

    await transport.script(
      "/v1/identity/auth/login",
      Fixture.json(
        200,
        .object([
          "data": .object([
            "requires_mfa_challenge": .bool(false),
            "expires_in": .number(900),
            "identity": identity,
            "access_token": .string(Fixture.accessToken("a1")),
            "token_type": .string("Bearer"),
            "refresh_token": .string(refresh),
          ])
        ])
      )
    )

    _ = try await direct?.signInWithPassword(email: "ada@example.test", password: "secret")
  }

  func tokens(access: String, refresh: String) -> HTTPResponse {
    if kind == .hosted {
      return Fixture.tokenResponse(access: access, refresh: refresh, idToken: nil)
    }

    return Fixture.json(
      200,
      .object([
        "data": .object([
          "access_token": .string(access),
          "token_type": .string("Bearer"),
          "expires_in": .number(900),
          "refresh_token": .string(refresh),
          "identity": identity,
        ])
      ])
    )
  }

  var refusedRefresh: HTTPResponse {
    if kind == .hosted {
      return Fixture.json(400, .object(["error": .string("invalid_grant")]))
    }

    return Fixture.json(
      401, .object(["error": .object(["code": .string("auth.invalid_refresh_token")])]))
  }

  var signOutAnswer: HTTPResponse {
    kind == .hosted
      ? HTTPResponse(status: 200)
      : Fixture.json(200, .object(["data": .object(["message": .string("Signed out")])]))
  }

  private var identity: JSON {
    .object([
      "id": .string("person-1"), "email": .string("ada@example.test"),
      "first_name": .string("Ada"), "last_name": .string("Lovelace"),
    ])
  }

  var storedRefreshToken: String? {
    guard let data = store.box.current else {
      return nil
    }

    if kind == .hosted {
      return (try? JSONDecoder().decode(StoredSession.self, from: data))?.refreshToken
    }

    return (try? JSONDecoder().decode(StoredRefreshToken.self, from: data))?.refreshToken
  }

  /// The refresh token a refresh or a sign-out request carried: in the form for Hosted Login,
  /// in the JSON body for the Direct API.
  func refreshTokenSent(in request: HTTPRequest) -> String? {
    if kind == .hosted {
      let form = formOf(request.body)

      return form["refresh_token"] ?? form["token"]
    }

    return request.body.flatMap { try? JSONReader.parse($0) }?["refresh_token"]?.string
  }

  func accessToken() async throws -> String? {
    if let hosted {
      return try await hosted.client.getAccessToken()
    }

    return try await direct?.getAccessToken()
  }

  func refresh() async throws {
    if let hosted {
      try await hosted.client.refresh()
    } else {
      try await direct?.refresh()
    }
  }

  func signOut() async throws {
    if let hosted {
      // The person closes the end-session page.
      await hosted.sheet.setAnswer { _ in .failure(CancellationError()) }
      try await hosted.client.signOut()
    } else {
      try await direct?.signOut()
    }
  }
}

/// No ceremony runs in these steps.
private struct NoPasskeys: PasskeyAuthenticator {
  func assert(_ request: PasskeyAssertionRequest) async throws -> PasskeyAssertion {
    throw PasskeyRefusal.notSupported
  }

  func register(_ request: PasskeyRegistrationRequest) async throws -> PasskeyRegistration {
    throw PasskeyRefusal.notSupported
  }
}
