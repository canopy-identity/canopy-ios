import CryptoKit
import Foundation
import Testing

@testable import Canopy

/// A single sign-on or social sign-in leaves the app and comes back to an address another app
/// on the device may claim too, so each start is bound to the client with PKCE: it carries a
/// challenge, and only the verifier kept with its `state` redeems the return.
@Suite("Direct API single sign-on PKCE")
struct DirectSsoPkceTests {
  private static let returnURL = URL(string: "com.example.app:/sso") ?? URL(fileURLWithPath: "/")

  @Test("a single sign-on start carries a 43-character S256 challenge, and its return the verifier")
  func ssoStartAndReturn() async throws {
    let world = PkceWorld()
    let start = try await world.client.ssoSignInURL(
      connectionID: "connection-1", type: .oidc, returnURL: Self.returnURL)
    let query = queryOf(start)
    let challenge = try #require(query["code_challenge"])

    #expect(challenge.count == 43)
    #expect(challenge.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" })
    #expect(query["code_challenge_method"] == nil)

    let verifier = try await world.finish(state: query["state"] ?? "")

    #expect(PkceWorld.challenge(of: verifier) == challenge)
    #expect((43...128).contains(verifier.count))
  }

  @Test("a social sign-in start carries a challenge too")
  func socialStartAndReturn() async throws {
    let world = PkceWorld()
    let start = try await world.client.socialSignInURL(
      provider: "google", returnURL: Self.returnURL)
    let query = queryOf(start)
    let challenge = try #require(query["code_challenge"])
    let verifier = try await world.finish(state: query["state"] ?? "")

    #expect(PkceWorld.challenge(of: verifier) == challenge)
  }

  @Test("two starts waiting together each keep their own verifier")
  func twoStartsKeepTheirOwn() async throws {
    let world = PkceWorld()
    let first = queryOf(
      try await world.client.ssoSignInURL(
        connectionID: "connection-1", type: .saml, returnURL: Self.returnURL))
    let second = queryOf(
      try await world.client.socialSignInURL(provider: "github", returnURL: Self.returnURL))

    #expect(first["code_challenge"] != second["code_challenge"])

    let secondVerifier = try await world.finish(state: second["state"] ?? "")
    let firstVerifier = try await world.finish(state: first["state"] ?? "")

    #expect(PkceWorld.challenge(of: firstVerifier) == first["code_challenge"])
    #expect(PkceWorld.challenge(of: secondVerifier) == second["code_challenge"])
  }

  @Test("a return kept with no verifier is a state the client does not know, and sends nothing")
  func returnKeptWithoutVerifier() async throws {
    let world = PkceWorld()
    let created = Fixture.start.timeIntervalSinceReferenceDate

    try world.pendingStore.write(
      Data(
        """
        {"state-old":{"kind":"sign_in","createdAt":\(created)},
         "state-link":{"kind":"link","provider":"google","createdAt":\(created)}}
        """.utf8))

    let result = try await world.client.start(
      url: URL(string: "com.example.app:/sso?state=state-old&sso_token=sso-1"))

    guard case .error(let error) = result else {
      Issue.record("an old return gave \(result)")

      return
    }

    #expect(error.code == "state_mismatch")
    #expect(await world.transport.requests(to: PkceWorld.path("sso/authenticate")).isEmpty)

    // The other return kept beside it still stands, and a new start is kept with it.
    let start = queryOf(
      try await world.client.ssoSignInURL(
        connectionID: "connection-1", type: .oidc, returnURL: Self.returnURL))
    let kept = try #require(world.pendingStore.box.current)
    let entries = try #require(try JSONSerialization.jsonObject(with: kept) as? [String: Any])

    #expect(Set(entries.keys) == ["state-link", start["state"] ?? ""])

    let verifier = try await world.finish(state: start["state"] ?? "")

    #expect(PkceWorld.challenge(of: verifier) == start["code_challenge"])
  }

  @Test("an account link start carries no challenge, and its return sends no verifier")
  func linkCarriesNoChallenge() async throws {
    let world = PkceWorld()

    await world.signIn()
    await world.transport.script(
      PkceWorld.path("social-links/google/start"),
      Fixture.json(
        200,
        .object([
          "data": .object([
            "authorization_url": .string("https://accounts.example.test/authorize?x=1")
          ])
        ])))

    let address = try await world.client.socialLinkURL(
      provider: "google", returnURL: Self.returnURL, currentPassword: "pw")
    let request = try #require(
      await world.transport.requests(to: PkceWorld.path("social-links/google/start")).first)
    let body = try #require(
      try JSONSerialization.jsonObject(with: request.body ?? Data()) as? [String: Any])
    let kept = try #require(world.pendingStore.box.current)
    let stored = String(decoding: kept, as: UTF8.self)

    #expect(queryOf(address)["code_challenge"] == nil)
    #expect(body["code_challenge"] == nil)
    #expect(!stored.contains("codeVerifier"))
  }
}

/// A Direct API client over the stand-ins, with its pending returns in view.
private struct PkceWorld {
  let transport = ScriptedTransport()
  let pendingStore = SharedTokenStore()
  let client: CanopyDirectClient

  init() {
    client = CanopyDirectClient(
      configuration: DirectConfiguration(
        baseURL: URL(string: "https://auth.example.test") ?? URL(fileURLWithPath: "/"),
        publishableKey: "pk_test"
      ),
      store: InMemoryTokenStore(),
      pendingStore: pendingStore,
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

  static func challenge(of verifier: String) -> String {
    Base64URL.encode(Data(SHA256.hash(data: Data(verifier.utf8))))
  }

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

  func signIn() async {
    await transport.script(Self.path("login"), Self.signedIn())
    _ = try? await client.signInWithPassword(email: "ada@example.test", password: "pw")
  }

  /// Come back from a start with `state`, and return the verifier `sso/authenticate` was sent.
  func finish(state: String) async throws -> String {
    let before = await transport.requests(to: Self.path("sso/authenticate")).count

    await transport.script(Self.path("sso/authenticate"), Self.signedIn())

    let result = try await client.start(
      url: URL(string: "com.example.app:/sso?state=\(state)&sso_token=sso-1"))

    guard case .step(.signedIn) = result else {
      Issue.record("the return gave \(result)")

      return ""
    }

    let requests = await transport.requests(to: Self.path("sso/authenticate"))
    let request = try #require(requests.count == before + 1 ? requests.last : nil)
    let body = try #require(
      try JSONSerialization.jsonObject(with: request.body ?? Data()) as? [String: Any])

    return try #require(body["code_verifier"] as? String)
  }
}
