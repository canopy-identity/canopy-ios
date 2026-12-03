import Foundation
import Security
import Testing

@testable import Canopy

/// Session behaviour the conformance cases leave out: what is kept and restored, which refresh
/// answers end the session, and a refresh answered after the session it was asked for.
@Suite("Session")
struct SessionTests {
  @Test("a refresh answer with no refresh token or ID token keeps the ones held")
  func refreshKeepsWhatIsNotReplaced() async throws {
    let test = TestClient()

    try await test.signIn()

    let idToken = test.store.stored?.idToken

    await test.transport.script(
      "/oauth/token",
      Fixture.tokenResponse(access: Fixture.accessToken("a2"), refresh: nil, idToken: nil)
    )
    await test.transport.script(
      "/oauth/token",
      Fixture.tokenResponse(access: Fixture.accessToken("a3"), refresh: "refresh-2", idToken: nil)
    )

    try await test.client.refresh()

    #expect(test.store.stored?.accessToken == Fixture.accessToken("a2"))
    #expect(test.store.stored?.refreshToken == "refresh-1")
    #expect(test.store.stored?.idToken == idToken)

    try await test.client.refresh()

    let sent = await test.transport.requests(to: "/oauth/token").dropFirst().map {
      formOf($0.body)["refresh_token"]
    }

    #expect(sent == ["refresh-1", "refresh-1"])
    #expect(test.store.stored?.refreshToken == "refresh-2")
    #expect(test.store.stored?.idToken == idToken)
  }

  @Test("a 4xx answer that cannot be read is a server error and keeps the session")
  func unreadableRefusalKeepsSession() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.transport.script(
      "/oauth/token",
      HTTPResponse(status: 400, headers: ["Content-Type": "text/html"], body: Data("<p>".utf8))
    )

    let error = await #expect(throws: CanopyError.self) { try await test.client.refresh() }

    #expect(error?.code == "server_error")
    #expect(await test.client.isSignedIn())
    #expect(test.store.stored != nil)
    #expect(test.ended.current.isEmpty)
  }

  @Test("a refused refresh ends the session once, and reports why")
  func refusedRefreshEndsSession() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.transport.script(
      "/oauth/token",
      Fixture.json(400, .object(["error": .string("invalid_grant")]))
    )

    let error = await #expect(throws: CanopyError.self) { try await test.client.refresh() }

    #expect(error?.code == "invalid_grant")
    #expect(await !test.client.isSignedIn())
    #expect(test.store.box.current == nil)
    #expect(test.ended.current.map(\.code) == ["invalid_grant"])
  }

  @Test("a refreshed ID token that fails its checks ends the session")
  func badRefreshedIDTokenEndsSession() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.transport.script(
      "/oauth/token",
      Fixture.tokenResponse(
        access: Fixture.accessToken("a2"),
        refresh: "refresh-2",
        idToken: Fixture.idToken(nonce: nil, issuer: "https://elsewhere.example.test")
      )
    )

    let error = await #expect(throws: CanopyError.self) { try await test.client.refresh() }

    #expect(error?.code == "invalid_token")
    #expect(await !test.client.isSignedIn())
    #expect(test.ended.current.count == 1)
  }

  @Test("a refresh whose discovery fails sends nothing and keeps the session")
  func discoveryFailureKeepsSession() async throws {
    let first = TestClient()

    try await first.signIn()

    let transport = ScriptedTransport()

    await transport.setDiscoveryStatus(503)

    let second = TestClient(transport: transport, store: first.store)

    await #expect(throws: CanopyError.self) { try await second.client.refresh() }

    #expect(await second.client.isSignedIn())
    #expect(await transport.requests(to: "/oauth/token").isEmpty)
    #expect(second.ended.current.isEmpty)
  }

  @Test("a refresh answered after sign-out does not bring the session back")
  func refreshAfterSignOut() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.sheet.setAnswer { _ in .failure(CancellationError()) }
    await test.transport.pause("/oauth/token")
    await test.transport.script(
      "/oauth/token",
      Fixture.tokenResponse(access: Fixture.accessToken("a2"), refresh: "refresh-2", idToken: nil)
    )

    let client = test.client
    let refresh = Task { try await client.refresh() }

    while await !test.transport.isWaiting("/oauth/token") {
      await Task.yield()
    }

    try await test.client.signOut()
    await test.transport.resume("/oauth/token")

    let error = await #expect(throws: CanopyError.self) { try await refresh.value }

    #expect(error?.code == "session_changed")
    #expect(await !test.client.isSignedIn())
    #expect(test.store.box.current == nil)
    #expect(try await test.client.getAccessToken() == nil)
    #expect(test.ended.current.isEmpty)
  }

  // MARK: - The store

  @Test("a second client restores the session the first one kept")
  func restoresFromStore() async throws {
    let first = TestClient()

    try await first.signIn()

    let second = TestClient(store: first.store)

    #expect(await second.client.getSnapshot().status == .loading)

    try await second.client.restoreSession()

    #expect(await second.client.getSnapshot().status == .signedIn)
    #expect(await second.client.getClaims()?.subject == "person-1")
    #expect(try await second.client.getAccessToken() == Fixture.accessToken("a1"))
    #expect(await second.transport.requests.isEmpty)
  }

  @Test("a call that needs a token reads the store first")
  func callsRestore() async throws {
    let first = TestClient()

    try await first.signIn()

    let second = TestClient(store: first.store)

    #expect(try await second.client.getAccessToken() == Fixture.accessToken("a1"))
  }

  @Test("a stored value that cannot be read is removed and counts as signed out")
  func corruptStoredValue() async throws {
    let store = SharedTokenStore()

    store.write(Data("not a session".utf8))

    let test = TestClient(store: store)

    try await test.client.restoreSession()

    #expect(await test.client.getSnapshot().status == .signedOut)
    #expect(store.box.current == nil)
    #expect(test.ended.current.isEmpty)
  }

  @Test("changes yields when the session changes")
  func changesYield() async throws {
    let test = TestClient()
    var changes = await test.client.changes().makeAsyncIterator()

    try await test.signIn()

    #expect(await changes.next() != nil)
    #expect(await test.client.isSignedIn())
  }
}

/// The Keychain store needs a signed process with a keychain entitlement: an unsigned
/// `swift test` run is refused with `errSecMissingEntitlement`. Exactly one of these two tests
/// runs, and the other is skipped by name.
@Suite("Keychain store")
struct KeychainTokenStoreTests {
  static let store = KeychainTokenStore(
    service: "com.canopy-io.session.tests",
    account: UUID().uuidString
  )

  static let usable: Bool = {
    do {
      try store.write(Data("probe".utf8))
      try store.delete()

      return true
    } catch {
      return false
    }
  }()

  @Test(
    "writes, reads, replaces and deletes",
    .enabled(if: usable, "The Keychain refuses this unsigned test process.")
  )
  func roundTrip() throws {
    let store = Self.store

    #expect(try store.read() == nil)

    try store.write(Data("one".utf8))
    #expect(try store.read() == Data("one".utf8))

    try store.write(Data("two".utf8))
    #expect(try store.read() == Data("two".utf8))

    try store.delete()
    #expect(try store.read() == nil)

    try store.delete()
  }

  @Test(
    "a Keychain that refuses reports its status",
    .enabled(if: !usable, "The Keychain is usable here, so the round trip runs instead.")
  )
  func refusalIsReported() {
    #expect(throws: KeychainTokenStore.Failure(status: errSecMissingEntitlement)) {
      try Self.store.write(Data("one".utf8))
    }
  }
}

/// Races between a sign-in, a sign-out and a refresh, each held at the request where it is
/// exposed.
@Suite("Session races")
struct SessionRaceTests {
  @Test("a token wanted while a sign-in replaces the session is the new session's")
  func accessTokenAcrossSignIn() async throws {
    let test = TestClient()

    try await test.signIn()
    test.advance(850)
    await test.transport.pause("/oauth/token")
    await test.transport.script(
      "/oauth/token",
      Fixture.tokenResponse(access: Fixture.accessToken("a2"), refresh: "refresh-2", idToken: nil)
    )

    let client = test.client
    let wanted = Task { try await client.getAccessToken() }

    while await !test.transport.isWaiting("/oauth/token") {
      await Task.yield()
    }

    try await test.signIn(access: Fixture.accessToken("a3"), refresh: "refresh-3")
    await test.transport.resume("/oauth/token")

    #expect(try await wanted.value == Fixture.accessToken("a3"))
    #expect(test.store.stored?.refreshToken == "refresh-3")
  }

  @Test("a refresh answered after its session was replaced still throws session_changed")
  func refreshAcrossSignIn() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.transport.pause("/oauth/token")
    await test.transport.script(
      "/oauth/token",
      Fixture.tokenResponse(access: Fixture.accessToken("a2"), refresh: "refresh-2", idToken: nil)
    )

    let client = test.client
    let refresh = Task { try await client.refresh() }

    while await !test.transport.isWaiting("/oauth/token") {
      await Task.yield()
    }

    try await test.signIn(access: Fixture.accessToken("a3"), refresh: "refresh-3")
    await test.transport.resume("/oauth/token")

    let error = await #expect(throws: CanopyError.self) { try await refresh.value }

    #expect(error == CanopyError.sessionChanged)
    #expect(CanopyError.sessionChanged.code == "session_changed")
    #expect(try await test.client.getAccessToken() == Fixture.accessToken("a3"))
  }

  @Test("a refresh answer with an empty access token is unreadable and keeps the session")
  func emptyAccessTokenOnRefresh() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.transport.script(
      "/oauth/token",
      Fixture.tokenResponse(access: "", refresh: "refresh-2", idToken: nil)
    )

    let error = await #expect(throws: CanopyError.self) { try await test.client.refresh() }

    #expect(error?.code == nil)
    #expect(error.map { if case .unreachable = $0 { true } else { false } } == true)
    #expect(test.store.stored?.accessToken == Fixture.accessToken("a1"))
    #expect(test.store.stored?.refreshToken == "refresh-1")
    #expect(test.ended.current.isEmpty)
  }

  @Test("a refresh answer with no access token is unreadable and keeps the session")
  func missingAccessTokenOnRefresh() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.transport.script(
      "/oauth/token",
      Fixture.json(200, .object(["token_type": .string("Bearer"), "expires_in": .number(900)]))
    )

    let error = await #expect(throws: CanopyError.self) { try await test.client.refresh() }

    #expect(error.map { if case .unreachable = $0 { true } else { false } } == true)
    #expect(test.store.stored?.accessToken == Fixture.accessToken("a1"))
    #expect(test.ended.current.isEmpty)
  }

  @Test("a code exchange answered with an empty access token signs nobody in")
  func emptyAccessTokenOnSignIn() async throws {
    let test = TestClient()

    await #expect(throws: CanopyError.self) {
      try await test.signIn(access: "")
    }

    #expect(await !test.client.isSignedIn())
    #expect(test.store.box.current == nil)
  }

  @Test("a sign-out during the code exchange is not undone by the exchange's answer")
  func signOutDuringExchange() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.transport.pause("/oauth/token")

    let signingIn = Task {
      try await test.signIn(access: Fixture.accessToken("a2"), refresh: "refresh-2")
    }

    while await !test.transport.isWaiting("/oauth/token") {
      await Task.yield()
    }

    await test.sheet.setAnswer { url in
      .success(URL(string: "\(Fixture.postLogout)?state=\(queryOf(url)["state"] ?? "")") ?? url)
    }
    try await test.client.signOut()
    await test.transport.resume("/oauth/token")

    let error = await #expect(throws: CanopyError.self) { try await signingIn.value }
    let snapshot = await test.client.getSnapshot()

    #expect(error == CanopyError.sessionChanged)
    #expect(snapshot.status == .signedOut)
    #expect(snapshot.error == nil)
    #expect(test.store.box.current == nil)
    #expect(try await test.client.getAccessToken() == nil)

    // The sign-out revoked the session it forgot; the late answer's grant is revoked after.
    let revoked = await test.transport.requests(to: "/oauth/revoke").map {
      formOf($0.body)["token"]
    }

    #expect(revoked == ["refresh-1", "refresh-2"])
  }

  @Test("a held session that ends on its own during the code exchange does not stop the sign-in")
  func sessionEndsDuringExchange() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.transport.pause("/oauth/token")

    let signingIn = Task {
      try await test.signIn(
        SignInOptions(organization: "org-2"),
        access: Fixture.accessToken("a2"),
        refresh: "refresh-2"
      )
    }

    while await !test.transport.isWaiting("/oauth/token") {
      await Task.yield()
    }

    await test.transport.script(
      "/oauth/token",
      Fixture.json(400, .object(["error": .string("invalid_grant")]))
    )
    await #expect(throws: CanopyError.self) { try await test.client.refresh() }
    await test.transport.resume("/oauth/token")

    try await signingIn.value

    #expect(await test.client.getSnapshot().status == .signedIn)
    #expect(try await test.client.getAccessToken() == Fixture.accessToken("a2"))
    #expect(test.store.stored?.refreshToken == "refresh-2")
    #expect(test.ended.current.map(\.code) == ["invalid_grant"])
  }

  @Test("a refresh of the held session during the code exchange does not stop the sign-in")
  func refreshDuringExchange() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.transport.pause("/oauth/token")

    let signingIn = Task {
      try await test.signIn(access: Fixture.accessToken("a3"), refresh: "refresh-3")
    }

    while await !test.transport.isWaiting("/oauth/token") {
      await Task.yield()
    }

    await test.transport.script(
      "/oauth/token",
      Fixture.tokenResponse(access: Fixture.accessToken("a2"), refresh: "refresh-2", idToken: nil)
    )
    try await test.client.refresh()
    await test.transport.resume("/oauth/token")

    try await signingIn.value

    #expect(try await test.client.getAccessToken() == Fixture.accessToken("a3"))
    #expect(test.store.stored?.refreshToken == "refresh-3")
  }

  @Test("sign-out revokes and hints with the tokens held when it forgets the session")
  func signOutUsesTokensHeldAtTheEnd() async throws {
    // Sign-out's discovery read is held on a cache of its own, so a refresh can finish while
    // sign-out waits on it; everything else is the client's own wiring.
    let configuration = HostedConfiguration(
      issuer: URL(string: Fixture.issuer) ?? URL(fileURLWithPath: "/"),
      clientID: Fixture.clientID,
      redirectURI: URL(string: Fixture.redirectURI) ?? URL(fileURLWithPath: "/"),
      scopes: CanopyClient.defaultScopes,
      postLogoutRedirectURI: nil
    )
    let clock = SessionClock(now: { Fixture.start }, batchWindow: { await Task.yield() })
    let transport = ScriptedTransport()
    let signOutTransport = ScriptedTransport()
    let sheet = ScriptedSheet()
    let discovery = DiscoveryCache(issuer: configuration.issuer, transport: transport)
    let endpoint = TokenEndpoint(clientID: Fixture.clientID, transport: transport)
    let session = Session(
      apiOrigin: configuration.apiOrigin,
      store: InMemoryTokenStore(),
      refresher: HostedRefresher(
        configuration: configuration,
        discovery: discovery,
        endpoint: endpoint,
        clock: clock
      ),
      transport: transport,
      clock: clock,
      onSessionEnd: nil
    )
    let signingOut = HostedLogin(
      configuration: configuration,
      session: session,
      discovery: DiscoveryCache(issuer: configuration.issuer, transport: signOutTransport),
      endpoint: TokenEndpoint(clientID: Fixture.clientID, transport: signOutTransport),
      authenticator: sheet,
      random: .system,
      clock: clock
    )
    let refreshedID = Fixture.idToken(nonce: nil)

    try await session.begin(
      with: IssuedTokens(
        accessToken: Fixture.accessToken("a1"),
        refreshToken: "refresh-1",
        idToken: Fixture.idToken(nonce: "n-1"),
        expiresIn: 900
      ),
      ifSignOuts: session.signOuts
    )
    await transport.script(
      "/oauth/token",
      Fixture.tokenResponse(
        access: Fixture.accessToken("a2"),
        refresh: "refresh-2",
        idToken: refreshedID
      )
    )
    await signOutTransport.pause("/environments/env-1/.well-known/openid-configuration")

    let signOut = Task { try await signingOut.signOut() }

    while await !signOutTransport.isWaiting("/environments/env-1/.well-known/openid-configuration")
    {
      await Task.yield()
    }

    try await session.refresh()
    await signOutTransport.resume("/environments/env-1/.well-known/openid-configuration")
    try await signOut.value

    let revoke = try #require(await signOutTransport.requests(to: "/oauth/revoke").first)
    let endSession = try #require(await sheet.opened.last)

    #expect(formOf(revoke.body)["token"] == "refresh-2")
    #expect(queryOf(endSession)["id_token_hint"] == refreshedID)
    #expect(await !session.isSignedIn)
  }
}
