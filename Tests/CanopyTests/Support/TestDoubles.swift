import Foundation
import Security

@testable import Canopy

/// Stand-ins for the unit tests: a transport answering from a script, a browser sheet the test
/// answers, a store two clients can share, and tokens minted on demand.
enum Fixture {
  static let issuer = "https://auth.example.test/environments/env-1"
  static let clientID = "client-1"
  static let redirectURI = "com.example.app:/callback"
  static let postLogout = "com.example.app:/signed-out"
  static let start = Date(timeIntervalSince1970: 1_800_000_000)

  static let discovery = JSON.object([
    "issuer": .string(issuer),
    "authorization_endpoint": .string("https://auth.example.test/oauth/authorize"),
    "token_endpoint": .string("https://auth.example.test/oauth/token"),
    "revocation_endpoint": .string("https://auth.example.test/oauth/revoke"),
    "end_session_endpoint": .string("https://auth.example.test/auth/logout"),
  ])

  /// A JWT whose claims are `claims`, signed with nothing.
  static func token(_ claims: JSON) -> String {
    [#"{"alg":"RS256"}"#, claims.description, "signature"]
      .map { Base64URL.encode(Data($0.utf8)) }
      .joined(separator: ".")
  }

  static func idToken(nonce: String?, issuer: String = issuer, expiresIn: Double = 900) -> String {
    var members: [JSON.Member] = [
      JSON.Member(key: "iss", value: .string(issuer)),
      JSON.Member(key: "sub", value: .string("person-1")),
      JSON.Member(key: "aud", value: .string(clientID)),
      JSON.Member(
        key: "exp",
        value: .number(start.timeIntervalSince1970 + expiresIn)
      ),
    ]

    if let nonce {
      members.append(JSON.Member(key: "nonce", value: .string(nonce)))
    }

    return token(.object(members))
  }

  static func accessToken(_ id: String) -> String {
    token(.object(["sub": .string("person-1"), "jti": .string(id)]))
  }

  static func tokenResponse(access: String, refresh: String?, idToken: String?) -> HTTPResponse {
    var members: [JSON.Member] = [
      JSON.Member(key: "access_token", value: .string(access)),
      JSON.Member(key: "token_type", value: .string("Bearer")),
      JSON.Member(key: "expires_in", value: .number(900)),
      JSON.Member(key: "scope", value: .string("openid profile email")),
    ]

    if let refresh {
      members.append(JSON.Member(key: "refresh_token", value: .string(refresh)))
    }

    if let idToken {
      members.append(JSON.Member(key: "id_token", value: .string(idToken)))
    }

    return json(200, .object(members))
  }

  static func json(_ status: Int, _ body: JSON) -> HTTPResponse {
    HTTPResponse(
      status: status,
      headers: ["Content-Type": "application/json"],
      body: Data(body.description.utf8)
    )
  }
}

/// A transport answering each request with the next scripted answer for its path, recording
/// every request. Discovery is answered from `discovery` without being scripted.
actor ScriptedTransport: HTTPTransport {
  private var answers: [String: [@Sendable (HTTPRequest) -> Result<HTTPResponse, any Error>]] = [:]
  private var gates: [String: CheckedContinuation<Void, Never>] = [:]
  private var paused: Set<String> = []
  private(set) var requests: [HTTPRequest] = []
  var discovery = Fixture.discovery

  func script(_ path: String, _ answer: HTTPResponse) {
    answers[path, default: []].append { _ in .success(answer) }
  }

  /// Answer the next request to `path` with what `build` makes of it when it arrives.
  func script(_ path: String, _ build: @escaping @Sendable (HTTPRequest) -> HTTPResponse) {
    answers[path, default: []].append { .success(build($0)) }
  }

  func scriptFailure(_ path: String, _ error: any Error = URLError(.notConnectedToInternet)) {
    answers[path, default: []].append { _ in .failure(error) }
  }

  /// Hold the next request to `path`, discovery's included, until `resume(_:)`. Only that one
  /// request is held, and it takes its scripted answer as it arrives, so requests to the same
  /// path that arrive while it is held are answered in their turn.
  func pause(_ path: String) {
    paused.insert(path)
  }

  func resume(_ path: String) {
    paused.remove(path)
    gates.removeValue(forKey: path)?.resume()
  }

  func isWaiting(_ path: String) -> Bool {
    gates[path] != nil
  }

  func requests(to path: String) -> [HTTPRequest] {
    requests.filter { $0.url.path == path }
  }

  /// Discovery's status from now on; anything but `200` answers with no document.
  private var discoveryStatus = 200

  func setDiscovery(_ document: JSON) {
    discovery = document
  }

  func setDiscoveryStatus(_ status: Int) {
    discoveryStatus = status
  }

  func send(_ request: HTTPRequest) async throws -> HTTPResponse {
    let path = request.url.path
    let answer: @Sendable (HTTPRequest) -> Result<HTTPResponse, any Error>

    if path.hasSuffix("/.well-known/openid-configuration") {
      let response =
        discoveryStatus == 200
        ? Fixture.json(200, discovery) : HTTPResponse(status: discoveryStatus)

      answer = { _ in .success(response) }
    } else {
      requests.append(request)

      if var queue = answers[path], !queue.isEmpty {
        answer = queue.removeFirst()
        answers[path] = queue
      } else {
        answer = { _ in .failure(URLError(.cannotConnectToHost)) }
      }
    }

    if paused.remove(path) != nil {
      await withCheckedContinuation { gates[path] = $0 }
    }

    return try answer(request).get()
  }
}

/// A browser sheet the test answers: each opening is recorded, and `answer` decides where the
/// sheet is sent back to, given the address it opened.
actor ScriptedSheet: WebAuthenticator {
  private(set) var opened: [URL] = []
  private var answer: @Sendable (URL) -> Result<URL, any Error>

  init(
    answer: @escaping @Sendable (URL) -> Result<URL, any Error> = { _ in
      .failure(CancellationError())
    }
  ) {
    self.answer = answer
  }

  func setAnswer(_ answer: @escaping @Sendable (URL) -> Result<URL, any Error>) {
    self.answer = answer
  }

  /// Run while the sheet is open, before it answers.
  private var onOpen: (@Sendable () async -> Void)?

  func setOnOpen(_ onOpen: @escaping @Sendable () async -> Void) {
    self.onOpen = onOpen
  }

  func authenticate(at url: URL, callback: URL) async throws -> URL {
    opened.append(url)
    await onOpen?()

    return try answer(url).get()
  }
}

/// A store whose value outlives the client it was handed to, so a second client can restore
/// what the first one wrote.
final class SharedTokenStore: TokenStore, Sendable {
  let box = Locked<Data?>(nil)
  /// While set, reading the store fails, as the Keychain does before the device's first unlock.
  let readFails = Locked(false)
  /// While set, writing the store fails and leaves what it held.
  let writeFails = Locked(false)
  /// While set, deleting from the store fails and leaves what it held.
  let deleteFails = Locked(false)

  func read() throws -> Data? {
    if readFails.current {
      throw KeychainTokenStore.Failure(status: errSecInteractionNotAllowed)
    }

    return box.current
  }

  func write(_ data: Data) throws {
    if writeFails.current {
      throw KeychainTokenStore.Failure(status: errSecNotAvailable)
    }

    box.withLock { $0 = data }
  }

  func delete() throws {
    if deleteFails.current {
      throw KeychainTokenStore.Failure(status: errSecNotAvailable)
    }

    box.withLock { $0 = nil }
  }

  var stored: StoredSession? {
    box.current.flatMap { try? JSONDecoder().decode(StoredSession.self, from: $0) }
  }
}

/// A client over the stand-ins, with its clock and what it reported ending.
struct TestClient {
  let client: CanopyClient
  let transport: ScriptedTransport
  let sheet: ScriptedSheet
  let store: SharedTokenStore
  let clock: Locked<Date>
  let ended: Locked<[CanopyError]>

  init(
    transport: ScriptedTransport = ScriptedTransport(),
    sheet: ScriptedSheet = ScriptedSheet(),
    store: SharedTokenStore = SharedTokenStore(),
    pendingWipe: MemoryPendingWipe = MemoryPendingWipe(),
    postLogout: String? = Fixture.postLogout,
    batchWindow: @escaping @Sendable () async -> Void = { await Task.yield() }
  ) {
    let clock = Locked(Fixture.start)
    let ended = Locked<[CanopyError]>([])

    self.transport = transport
    self.sheet = sheet
    self.store = store
    self.clock = clock
    self.ended = ended
    client = CanopyClient(
      configuration: HostedConfiguration(
        issuer: URL(string: Fixture.issuer) ?? URL(fileURLWithPath: "/"),
        clientID: Fixture.clientID,
        redirectURI: URL(string: Fixture.redirectURI) ?? URL(fileURLWithPath: "/"),
        scopes: CanopyClient.defaultScopes,
        postLogoutRedirectURI: postLogout.flatMap(URL.init(string:))
      ),
      store: store,
      pendingWipe: pendingWipe,
      transport: transport,
      authenticator: sheet,
      clock: SessionClock(now: { clock.current }, batchWindow: batchWindow),
      random: .system,
      onSessionEnd: { error in ended.withLock { $0.append(error) } }
    )
  }

  func advance(_ seconds: TimeInterval) {
    clock.withLock { $0 = $0.addingTimeInterval(seconds) }
  }

  /// Sign in through the sheet, its code exchange answered with `response`, or with tokens
  /// whose ID token carries the nonce this sign-in sent when `response` is `nil`.
  func signIn(
    _ options: SignInOptions = SignInOptions(),
    access: String = Fixture.accessToken("a1"),
    refresh: String? = "refresh-1",
    response: HTTPResponse? = nil
  ) async throws {
    let nonce = Locked<String?>(nil)

    await sheet.setAnswer { url in
      let query = queryOf(url)

      nonce.withLock { $0 = query["nonce"] }

      return .success(
        URL(string: "\(Fixture.redirectURI)?code=code-1&state=\(query["state"] ?? "")") ?? url
      )
    }

    await transport.script("/oauth/token") { _ in
      response
        ?? Fixture.tokenResponse(
          access: access,
          refresh: refresh,
          idToken: Fixture.idToken(nonce: nonce.current)
        )
    }

    try await client.signIn(options)
  }
}
