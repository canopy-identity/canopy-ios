import CryptoKit
import Foundation
import Testing

@testable import Canopy

/// Hosted Login behaviour the conformance cases leave out, or state through calls an app on iOS
/// does not make: the sheet's answers, the sign-in options as sent, and sign-out's state.
@Suite("Hosted Login")
struct HostedLoginTests {
  @Test("sign-in sends its options, encoded, and exchanges the code without a secret")
  func signInSendsOptions() async throws {
    let test = TestClient()

    try await test.signIn(
      SignInOptions(
        prompt: .login,
        organization: "org-1",
        loginHint: "a+b@example.test",
        uiLocales: "fr en"
      )
    )

    let opened = try #require(await test.sheet.opened.first)
    let raw = URLComponents(url: opened, resolvingAgainstBaseURL: false)?.percentEncodedQuery ?? ""
    let query = queryOf(opened)

    #expect(originAndPath(opened) == "https://auth.example.test/oauth/authorize")
    #expect(raw.contains("login_hint=a%2Bb%40example.test"))
    #expect(raw.contains("ui_locales=fr%20en"))
    #expect(query["prompt"] == "login")
    #expect(query["organization"] == "org-1")
    #expect(query["response_type"] == "code")
    #expect(query["client_id"] == Fixture.clientID)
    #expect(query["redirect_uri"] == Fixture.redirectURI)
    #expect(query["scope"] == "openid profile email")
    #expect(query["code_challenge_method"] == "S256")

    let exchange = try #require(await test.transport.requests(to: "/oauth/token").first)
    let form = formOf(exchange.body)
    let verifier = try #require(form["code_verifier"])
    let challenge = Base64URL.encode(Data(SHA256.hash(data: Data(verifier.utf8))))

    #expect(exchange.method == "POST")
    #expect(form["grant_type"] == "authorization_code")
    #expect(form["code"] == "code-1")
    #expect(form["client_id"] == Fixture.clientID)
    #expect(form["client_secret"] == nil)
    #expect(challenge == query["code_challenge"])
    #expect(await test.client.isSignedIn())
  }

  @Test("a silent sign-in sends prompt=none")
  func silentSignInSendsPromptNone() async throws {
    let test = TestClient()

    try await test.signIn(SignInOptions(prompt: .silent))

    let opened = try #require(await test.sheet.opened.first)

    #expect(queryOf(opened)["prompt"] == "none")
  }

  @Test("each sign-in sends its own state, nonce and verifier")
  func signInValuesAreFresh() async throws {
    let test = TestClient()

    try await test.signIn()
    try await test.signIn(access: Fixture.accessToken("a2"))

    let opened = await test.sheet.opened.map(queryOf)
    let verifiers = await test.transport.requests(to: "/oauth/token").map {
      formOf($0.body)["code_verifier"]
    }

    #expect(opened.count == 2)
    #expect(opened[0]["state"] != opened[1]["state"])
    #expect(opened[0]["nonce"] != opened[1]["nonce"])
    #expect(verifiers.count == 2 && verifiers[0] != verifiers[1])
    #expect(try await test.client.getAccessToken() == Fixture.accessToken("a2"))
  }

  @Test("an error answering this sign-in is thrown and shown, and no code is exchanged")
  func errorAnswer() async throws {
    let test = TestClient()

    await test.sheet.setAnswer { url in
      let state = queryOf(url)["state"] ?? ""

      return .success(
        URL(
          string: "\(Fixture.redirectURI)?error=access_denied&error_description=No%20thanks"
            + "&state=\(state)"
        ) ?? url
      )
    }

    let error = await #expect(throws: CanopyError.self) { try await test.client.signIn() }
    let snapshot = await test.client.getSnapshot()

    #expect(error?.code == "access_denied")
    #expect(snapshot.status == .signedOut)
    #expect(snapshot.error?.code == "access_denied")
    #expect(snapshot.error == error)
    #expect(await test.transport.requests(to: "/oauth/token").isEmpty)
  }

  @Test("an error's description is read as the form encoding it arrives in")
  func errorDescriptionFormEncoded() async throws {
    let test = TestClient()

    await test.sheet.setAnswer { url in
      let state = queryOf(url)["state"] ?? ""

      return .success(
        URL(
          string: "\(Fixture.redirectURI)?error=invalid_scope"
            + "&error_description=Scope+%22org%22+not+allowed%2C+1%2B1."
            + "&state=\(state)"
        ) ?? url
      )
    }

    let error = await #expect(throws: CanopyError.self) { try await test.client.signIn() }

    guard case .refused(_, let description, _, _, _) = error else {
      Issue.record("expected a refusal")

      return
    }

    #expect(description == "Scope \"org\" not allowed, 1+1.")
  }

  @Test("an answer to another sign-in is refused before any exchange")
  func stateMismatch() async throws {
    let test = TestClient()

    await test.sheet.setAnswer { url in
      .success(URL(string: "\(Fixture.redirectURI)?code=code-1&state=other") ?? url)
    }

    let error = await #expect(throws: CanopyError.self) { try await test.client.signIn() }

    #expect(error?.code == "state_mismatch")
    #expect(await test.client.getSnapshot().error?.code == "state_mismatch")
    #expect(await test.transport.requests(to: "/oauth/token").isEmpty)
  }

  @Test("a callback with no answer is treated as the sheet closing")
  func callbackWithoutAnswer() async throws {
    let test = TestClient()

    await test.sheet.setAnswer { url in
      .success(URL(string: Fixture.redirectURI) ?? url)
    }

    await #expect(throws: CancellationError.self) { try await test.client.signIn() }

    let snapshot = await test.client.getSnapshot()

    #expect(snapshot.status == .signedOut)
    #expect(snapshot.error == nil)
    #expect(await test.transport.requests(to: "/oauth/token").isEmpty)
  }

  @Test("the status stays as it was while the sheet is open, then follows the store")
  func statusWhileSheetIsOpen() async throws {
    let first = TestClient()

    try await first.signIn()

    let sheet = ScriptedSheet()
    let test = TestClient(sheet: sheet, store: first.store)
    let seen = Locked<[SessionSnapshot.Status]>([])
    let client = test.client

    await sheet.setAnswer { _ in .failure(CancellationError()) }
    await sheet.setOnOpen {
      let status = await client.getSnapshot().status

      seen.withLock { $0.append(status) }
    }

    await #expect(throws: CancellationError.self) { try await test.client.signIn() }

    #expect(seen.current == [.loading])
    #expect(await test.client.getSnapshot().status == .signedIn)
  }

  @Test("a sign-in cancelled before anything read the store reports the stored session")
  func cancelledSignInRestores() async throws {
    let first = TestClient()

    try await first.signIn()

    let test = TestClient(store: first.store)

    await #expect(throws: CancellationError.self) { try await test.client.signIn() }

    let snapshot = await test.client.getSnapshot()

    #expect(snapshot.status == .signedIn)
    #expect(snapshot.error == nil)
    #expect(await test.client.getClaims()?.subject == "person-1")
  }

  @Test("a refused sign-in before anything read the store keeps the stored session signed in")
  func refusedSignInRestores() async throws {
    let first = TestClient()

    try await first.signIn()

    let test = TestClient(store: first.store)

    await test.sheet.setAnswer { url in
      .success(
        URL(
          string: "\(Fixture.redirectURI)?error=access_denied&state=\(queryOf(url)["state"] ?? "")"
        ) ?? url
      )
    }

    await #expect(throws: CanopyError.self) { try await test.client.signIn() }

    let snapshot = await test.client.getSnapshot()

    #expect(snapshot.status == .signedIn)
    #expect(snapshot.error?.code == "access_denied")
    #expect(try await test.client.getAccessToken() == Fixture.accessToken("a1"))
  }

  @Test("a sign-in whose discovery fails reports the stored session")
  func discoveryFailureRestores() async throws {
    let first = TestClient()

    try await first.signIn()

    let transport = ScriptedTransport()

    await transport.setDiscoveryStatus(404)

    let test = TestClient(transport: transport, store: first.store)
    let error = await #expect(throws: CanopyError.self) { try await test.client.signIn() }

    #expect(error?.code == "invalid_issuer")
    #expect(await test.client.getSnapshot().status == .signedIn)
    #expect(await test.sheet.opened.isEmpty)
  }

  @Test("a refused sign-in with a store that cannot be read reports neither in nor out")
  func refusedSignInUnreadableStore() async throws {
    let store = SharedTokenStore()

    store.readFails.withLock { $0 = true }

    let test = TestClient(store: store)

    await test.sheet.setAnswer { url in
      .success(
        URL(
          string: "\(Fixture.redirectURI)?error=access_denied&state=\(queryOf(url)["state"] ?? "")"
        ) ?? url
      )
    }

    await #expect(throws: CanopyError.self) { try await test.client.signIn() }

    let snapshot = await test.client.getSnapshot()

    #expect(snapshot.status == .loading)
    #expect(snapshot.error?.code == "access_denied")
  }

  @Test("closing the sheet throws CancellationError and leaves the session as it was")
  func sheetClosed() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.sheet.setAnswer { _ in .failure(CancellationError()) }

    await #expect(throws: CancellationError.self) { try await test.client.signIn() }

    let snapshot = await test.client.getSnapshot()

    #expect(snapshot.status == .signedIn)
    #expect(snapshot.error == nil)
    #expect(try await test.client.getAccessToken() == Fixture.accessToken("a1"))
  }

  @Test("a discovery document for another issuer is refused before the sheet opens")
  func discoveryIssuerMismatch() async throws {
    let transport = ScriptedTransport()
    let members = (Fixture.discovery.members ?? []).map { member in
      member.key == "issuer"
        ? JSON.Member(key: "issuer", value: .string("https://elsewhere.example.test")) : member
    }

    await transport.setDiscovery(.object(members))

    let test = TestClient(transport: transport)
    let error = await #expect(throws: CanopyError.self) { try await test.client.signIn() }

    #expect(error?.code == "invalid_issuer")
    #expect(await test.sheet.opened.isEmpty)
  }

  @Test("a redirect address the sheet cannot receive is named")
  func callbackTargets() throws {
    let scheme = try CallbackTarget(#require(URL(string: "com.Example.App:/callback")))
    let https = try CallbackTarget(#require(URL(string: "https://app.example.test/callback")))
    let bare = try CallbackTarget(#require(URL(string: "https://app.example.test")))

    #expect(scheme == .scheme("com.example.app"))
    #expect(https == .https(host: "app.example.test", path: "/callback"))
    #expect(bare == .https(host: "app.example.test", path: "/"))

    let universal = try #require(URL(string: "https://app.example.test/callback"))

    #expect(throws: CanopyError.unsupportedRedirectURI(universal)) {
      try CallbackTarget(universal, httpsSupported: false)
    }

    for refused in ["http://app.example.test/callback", "https:/callback"] {
      let url = try #require(URL(string: refused))

      #expect(throws: CanopyError.unsupportedRedirectURI(url)) { try CallbackTarget(url) }
    }
  }

  // MARK: - Signing out

  @Test("sign-out revokes, ends the Canopy session with a state, and checks it on return")
  func signOut() async throws {
    let test = TestClient()

    try await test.signIn()

    let idToken = try #require(await test.client.session.tokens?.idToken)

    await test.transport.script("/oauth/revoke", HTTPResponse(status: 200))
    await test.sheet.setAnswer { url in
      .success(
        URL(string: "\(Fixture.postLogout)?state=\(queryOf(url)["state"] ?? "")") ?? url
      )
    }

    try await test.client.signOut()

    let revoke = try #require(await test.transport.requests(to: "/oauth/revoke").first)
    let endSession = try #require(await test.sheet.opened.last)
    let query = queryOf(endSession)

    #expect(formOf(revoke.body)["token"] == "refresh-1")
    #expect(formOf(revoke.body)["token_type_hint"] == "refresh_token")
    #expect(formOf(revoke.body)["client_id"] == Fixture.clientID)
    #expect(originAndPath(endSession) == "https://auth.example.test/auth/logout")
    #expect(query["client_id"] == Fixture.clientID)
    #expect(query["id_token_hint"] == idToken)
    #expect(query["post_logout_redirect_uri"] == Fixture.postLogout)
    #expect(query["state"]?.isEmpty == false)
    #expect(await !test.client.isSignedIn())
    #expect(test.store.box.current == nil)
    #expect(test.ended.current.isEmpty)
  }

  @Test("an end-session answer with another state is refused, the session already forgotten")
  func signOutStateMismatch() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.sheet.setAnswer { url in
      .success(URL(string: "\(Fixture.postLogout)?state=other") ?? url)
    }

    let error = await #expect(throws: CanopyError.self) { try await test.client.signOut() }

    #expect(error?.code == "state_mismatch")
    #expect(await !test.client.isSignedIn())
    #expect(test.store.box.current == nil)
  }

  @Test("with no post-logout address, sign-out sends no state and closing the sheet is success")
  func signOutWithoutPostLogout() async throws {
    let test = TestClient(postLogout: nil)

    try await test.signIn()
    await test.sheet.setAnswer { _ in .failure(CancellationError()) }

    try await test.client.signOut()

    let query = try queryOf(#require(await test.sheet.opened.last))

    #expect(query["post_logout_redirect_uri"] == nil)
    #expect(query["state"] == nil)
    #expect(query["id_token_hint"] != nil)
    #expect(await !test.client.isSignedIn())
  }
}
