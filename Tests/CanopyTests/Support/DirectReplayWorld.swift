import CryptoKit
import Foundation

@testable import Canopy

/// Everything a Direct API conformance case fakes: the transport that checks each request the
/// client makes against the step's next exchange and answers it with the recorded response, and
/// what the case has captured and encoded along the way. The format is specified in Canopy's
/// repository (`apps/canopy-api/src/auth/conformance/types.ts`).
///
/// It stands in for the platform's authenticator too: a ceremony takes the step's next exchange,
/// which must be an `authenticator` entry, checks the options the client handed over against the
/// entry's, and gives back the entry's credential, or refuses as it says.
///
/// A `body_refresh_token` client keeps no cookie jar, so `credentials` and `cookies` are not
/// checked and an answer's cookies are ignored, as the format says such a client does.
actor DirectReplayWorld: HTTPTransport, WebAuthenticator, PasskeyAuthenticator {
  private let testCase: JSON
  private let baseURL: String
  private let clock: Locked<Double>

  private var captured: [String: String] = [:]
  private var encoded: [String: (token: String, claims: JSON)] = [:]
  private var pending: [JSON] = []

  private(set) var problems: [String] = []

  init(testCase: JSON, clock: Locked<Double>) {
    self.testCase = testCase
    self.clock = clock

    var base = testCase["client"]?["base_url"]?.string ?? ""

    while base.hasSuffix("/") {
      base.removeLast()
    }

    baseURL = base
  }

  // MARK: - The step's exchanges

  func expect(_ exchanges: [JSON]) {
    pending = exchanges
  }

  /// Every exchange the step listed and the client never made.
  func unmadeExchanges() -> [String] {
    let left = pending.map { exchange in
      if exchange["authenticator"] != nil {
        return "not run: an authenticator ceremony"
      }

      return "not requested: \(exchange["request"]?["method"]?.string ?? "") "
        + (exchange["request"]?["path"]?.string ?? "")
    }

    pending = []

    return left
  }

  func takeProblems() -> [String] {
    let taken = problems

    problems = []

    return taken
  }

  func note(_ problem: String) {
    problems.append(problem)
  }

  // MARK: - HTTPTransport

  func send(_ request: HTTPRequest) async throws -> HTTPResponse {
    let place = "\(request.method) \(originAndPath(request.url))"

    guard !pending.isEmpty else {
      problems.append("\(place): requested, but the case lists no request here")

      throw URLError(.cannotConnectToHost)
    }

    let exchange = pending.removeFirst()

    guard let expected = exchange["request"] else {
      problems.append("\(place): requested, but the case runs an authenticator ceremony here")

      throw URLError(.cannotConnectToHost)
    }

    check(request, against: expected, place)

    let answer = exchange["response"] ?? .null

    if answer["network_error"] == .bool(true) {
      throw URLError(.notConnectedToInternet)
    }

    var response = HTTPResponse(status: Int(answer["status"].flatMap(number) ?? 200))

    if let body = answer["body"] {
      response.body = Data(resolve(body).description.utf8)
      response.headers["content-type"] = "application/json"
    }

    for member in answer["headers"]?.members ?? [] {
      response.headers[member.key] = member.value.string
    }

    return response
  }

  private func check(_ request: HTTPRequest, against expected: JSON, _ place: String) {
    let method = expected["method"]?.string ?? ""
    let path = baseURL + (expected["path"]?.string ?? "")

    if request.method != method || originAndPath(request.url) != path {
      problems.append("\(place): requested, but the case expects \(method) \(path)")
    }

    // The query as a whole: no parameter it does not name.
    let query = queryOf(request.url)

    matchQuery(query, expected["query"], "\(place) query")

    for name in query.keys.sorted() where expected["query"]?[name] == nil {
      problems.append("\(place) query.\(name): sent, but the case names no such parameter")
    }

    // The headers as a subset, and none of the three credentials it does not name.
    let named = Set((expected["headers"]?.keys ?? []).map { $0.lowercased() })

    for member in expected["headers"]?.members ?? [] {
      var value = request.headers.first {
        $0.key.caseInsensitiveCompare(member.key) == .orderedSame
      }?.value

      if member.key.lowercased() == "content-type" {
        value = value?.split(separator: ";").first.map {
          $0.trimmingCharacters(in: .whitespaces).lowercased()
        }
      }

      match(value.map(JSON.string), member.value, "\(place) header \(member.key)")
    }

    for header in ["authorization", "cookie", "x-api-key"] where !named.contains(header) {
      if request.headers.keys.contains(where: { $0.lowercased() == header }) {
        problems.append("\(place) header \(header): sent, but the case does not name it")
      }
    }

    // The body as a whole.
    let sent = request.body.flatMap { $0.isEmpty ? nil : try? JSONReader.parse($0) }

    if let json = expected["json"] {
      match(sent, json, "\(place) json", whole: true)
    } else if let sent {
      problems.append("\(place): sent the body \(sent), but the case sends none")
    }
  }

  // MARK: - WebAuthenticator

  /// No case opens a browser sheet: single sign-on is replayed through the address the client
  /// returns.
  func authenticate(at url: URL, callback: URL) async throws -> URL {
    problems.append("a browser sheet opened at \(url)")

    throw CancellationError()
  }

  // MARK: - PasskeyAuthenticator

  func assert(_ request: PasskeyAssertionRequest) async throws -> PasskeyAssertion {
    var options: [JSON.Member] = [
      JSON.Member(key: "rpId", value: .string(request.relyingPartyID)),
      JSON.Member(key: "challenge", value: .string(Base64URL.encode(request.challenge))),
      JSON.Member(key: "allowCredentials", value: .array(request.allowCredentials.map(json))),
      JSON.Member(key: "timeout", value: .number(Double(request.timeout))),
      JSON.Member(key: "userVerification", value: .string(request.userVerification)),
    ]

    if let extensions = request.extensions {
      options.append(JSON.Member(key: "extensions", value: Self.json(extensions)))
    }

    let credential = try ceremony("get", handed: .object(options))
    let response = credential["response"] ?? .null

    readable(
      credential, ["clientDataJSON", "authenticatorData", "signature", "userHandle"], "get")

    return PasskeyAssertion(
      credentialID: bytes(credential["rawId"]),
      clientDataJSON: bytes(response["clientDataJSON"]),
      authenticatorData: bytes(response["authenticatorData"]),
      signature: bytes(response["signature"]),
      userHandle: response["userHandle"].map { bytes($0) },
      attachment: credential["authenticatorAttachment"]?.string
    )
  }

  func register(_ request: PasskeyRegistrationRequest) async throws -> PasskeyRegistration {
    let options: JSON = .object([
      "challenge": .string(Base64URL.encode(request.challenge)),
      "rp": .object([
        "name": .string(request.relyingPartyName), "id": .string(request.relyingPartyID),
      ]),
      "user": .object([
        "id": .string(Base64URL.encode(request.userID)),
        "name": .string(request.userName),
        "displayName": .string(request.userDisplayName),
      ]),
      "pubKeyCredParams": .array(
        request.parameters.map {
          .object(["alg": .number(Double($0.algorithm)), "type": .string($0.type)])
        }),
      "timeout": .number(Double(request.timeout)),
      "attestation": .string(request.attestation),
      "excludeCredentials": .array(request.excludeCredentials.map(json)),
      "authenticatorSelection": .object([
        "userVerification": .string(request.userVerification),
        "residentKey": .string(request.residentKey),
        "requireResidentKey": .bool(request.requireResidentKey),
      ]),
      "extensions": .object(["credProps": .bool(request.credProps)]),
    ])
    let credential = try ceremony("create", handed: options)
    let response = credential["response"] ?? .null

    readable(credential, ["clientDataJSON", "attestationObject", "transports"], "create")

    return PasskeyRegistration(
      credentialID: bytes(credential["rawId"]),
      clientDataJSON: bytes(response["clientDataJSON"]),
      attestationObject: bytes(response["attestationObject"]),
      transports: response["transports"]?.array?.compactMap(\.string),
      attachment: credential["authenticatorAttachment"]?.string
    )
  }

  /// Take the step's next exchange as a `ceremony`, check what the client `handed` the
  /// authenticator, and give back the entry's credential, or throw its refusal.
  private func ceremony(_ ceremony: String, handed: JSON) throws -> JSON {
    let place = "authenticator \(ceremony)"

    guard !pending.isEmpty, let entry = pending.first?["authenticator"] else {
      problems.append("\(place): run, but the case runs no ceremony here")

      throw PasskeyRefusal.notSupported
    }

    pending.removeFirst()

    if entry["ceremony"]?.string != ceremony {
      problems.append("\(place): run, but the case runs \(entry["ceremony"] ?? .null)")
    }

    match(handed, resolve(entry["options"] ?? .null), "\(place) options", whole: true)

    let result = entry["result"] ?? .null

    switch result["refused"]?.string {
    case "cancelled":
      throw PasskeyRefusal.cancelled
    case "no_credential":
      throw PasskeyRefusal.noCredential
    case "not_supported":
      throw PasskeyRefusal.notSupported
    case nil:
      return resolve(result["credential"] ?? .null)
    case let other?:
      problems.append("\(place): the replay does not know the refusal \(other)")

      throw PasskeyRefusal.notSupported
    }
  }

  /// Note what in a credential the platform's authenticator cannot give back: the client builds
  /// the credential from the authenticator's values, so anything else would be lost.
  private func readable(_ credential: JSON, _ responseKeys: Set<String>, _ ceremony: String) {
    let place = "authenticator \(ceremony) credential"
    let known: Set<String> = [
      "id", "rawId", "type", "response", "authenticatorAttachment", "clientExtensionResults",
    ]

    for key in credential.keys where !known.contains(key) {
      problems.append("\(place).\(key): the platform's authenticator gives no such value")
    }

    for key in credential["response"]?.keys ?? [] where !responseKeys.contains(key) {
      problems.append("\(place).response.\(key): the platform's authenticator gives no such value")
    }

    if credential["id"] != credential["rawId"] || credential["type"] != .string("public-key") {
      problems.append("\(place): its id is not its rawId, or its type is not public-key")
    }

    if credential["clientExtensionResults"]?.members?.isEmpty == false {
      problems.append("\(place): the platform's authenticator reports no extension results")
    }
  }

  private func bytes(_ value: JSON?) -> Data {
    guard let text = value?.string, let data = Base64URL.decode(text) else {
      problems.append("authenticator: \(value?.description ?? "nothing") is not base64url")

      return Data()
    }

    return data
  }

  private func json(_ descriptor: PasskeyCredentialDescriptor) -> JSON {
    var members = [
      JSON.Member(key: "id", value: .string(Base64URL.encode(descriptor.id))),
      JSON.Member(key: "type", value: .string(descriptor.type)),
    ]

    if let transports = descriptor.transports {
      members.append(JSON.Member(key: "transports", value: .array(transports.map(JSON.string))))
    }

    return .object(members)
  }

  private static func json(_ value: [String: JSONValue]) -> JSON {
    guard let data = try? JSONEncoder().encode(value), let json = try? JSONReader.parse(data)
    else {
      return .null
    }

    return json
  }

  // MARK: - Values that are not literal

  /// A value with every reference resolved.
  func resolve(_ value: JSON, inClaims: Bool = false) -> JSON {
    if let (kind, name) = reference(value) {
      switch kind {
      case "served_seconds" where inClaims:
        return .number(clock.current + (number(name) ?? 0))
      case "served_time":
        return .string(Self.time(clock.current + (number(name) ?? 0)))
      case "captured":
        return name.string.flatMap { captured[$0] }.map(JSON.string) ?? .null
      case "jwt":
        return .string(encode(name.string ?? "").token)
      case "bearer":
        return .string("Bearer \(encode(name.string ?? "").token)")
      default:
        break
      }
    }

    switch value {
    case .array(let values):
      return .array(values.map { resolve($0, inClaims: inClaims) })
    case .object(let members):
      return .object(
        members.map { JSON.Member(key: $0.key, value: resolve($0.value, inClaims: inClaims)) }
      )
    default:
      return value
    }
  }

  /// `{ "served_time": n }`: ISO 8601 with milliseconds, in UTC.
  static func time(_ seconds: Double) -> String {
    let formatter = DateFormatter()

    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(identifier: "UTC")
    formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'"

    return formatter.string(from: Date(timeIntervalSince1970: seconds))
  }

  /// A token is encoded once, the first time the case refers to it, and every later reference
  /// is that same string.
  private func encode(_ name: String) -> (token: String, claims: JSON) {
    if let known = encoded[name] {
      return known
    }

    let claims = resolve(testCase["tokens"]?[name]?["claims"] ?? .object([]), inClaims: true)
    let token = [
      #"{"alg":"RS256","typ":"JWT","kid":"conformance"}"#,
      claims.description,
      "conformance-signature",
    ].map { Base64URL.encode(Data($0.utf8)) }.joined(separator: ".")

    encoded[name] = (token, claims)

    return (token, claims)
  }

  // MARK: - Matching what the client sent

  /// Match one sent value (`nil`: not sent), capturing what a rule asks to. `whole` matches an
  /// object as a whole: a member the matcher does not name is a problem.
  func match(_ actual: JSON?, _ matcher: JSON, _ place: String, whole: Bool = false) {
    if isRule(matcher) {
      if matcher["absent"] == .bool(true) {
        if actual != nil {
          problems.append("\(place): sent, but the case says it is not")
        }

        return
      }

      guard let sent = actual.flatMap(scalarText) else {
        problems.append("\(place): not sent")

        return
      }

      if let pattern = matcher["pattern"]?.string, !matches(sent, pattern) {
        problems.append("\(place): \(sent) does not match \(pattern)")
      }

      if let name = matcher["verifies_challenge"]?.string {
        let challenge = Base64URL.encode(Data(SHA256.hash(data: Data(sent.utf8))))

        if captured[name] == nil {
          problems.append("\(place): verifies \(name), which the case has not captured")
        } else if captured[name] != challenge {
          problems.append("\(place): \(sent) is not the verifier of the challenge \(name)")
        }
      }

      if let name = matcher["capture"]?.string {
        if sent.isEmpty {
          problems.append("\(place): empty, but the case captures it")
        }

        captured[name] = sent
      }

      return
    }

    if case .object(let members) = matcher, reference(matcher) == nil {
      guard case .object(let sentMembers) = actual else {
        problems.append("\(place): sent \(actual?.description ?? "nothing"), expected an object")

        return
      }

      for member in members {
        match(actual?[member.key], member.value, "\(place).\(member.key)", whole: whole)
      }

      if whole {
        for member in sentMembers where matcher[member.key] == nil {
          problems.append("\(place).\(member.key): sent, but the case names no such field")
        }
      }

      return
    }

    if case .array(let matchers) = matcher {
      guard let values = actual?.array, values.count == matchers.count else {
        problems.append("\(place): sent \(actual?.description ?? "nothing"), expected \(matcher)")

        return
      }

      for (index, inner) in matchers.enumerated() {
        match(values[index], inner, "\(place)[\(index)]", whole: whole)
      }

      return
    }

    let expected = resolve(matcher)

    if actual != expected {
      problems.append("\(place): sent \(actual?.description ?? "nothing"), expected \(expected)")
    }
  }

  /// Match a query, a parameter at a time: one not sent is `nil`.
  func matchQuery(_ parameters: [String: String], _ matcher: JSON?, _ place: String) {
    for member in matcher?.members ?? [] {
      match(parameters[member.key].map(JSON.string), member.value, "\(place).\(member.key)")
    }
  }

  private func scalarText(_ value: JSON) -> String? {
    switch value {
    case .string(let text):
      return text
    case .number, .bool:
      return value.description
    default:
      return nil
    }
  }

  private func reference(_ value: JSON) -> (String, JSON)? {
    guard case .object(let members) = value, members.count == 1,
      ["jwt", "bearer", "captured", "served_seconds", "served_time"].contains(members[0].key)
    else {
      return nil
    }

    return (members[0].key, members[0].value)
  }

  private func isRule(_ value: JSON) -> Bool {
    guard case .object(let members) = value, !members.isEmpty else {
      return false
    }

    return members.allSatisfy {
      ["absent", "capture", "pattern", "verifies_challenge"].contains($0.key)
    }
  }

  /// The pattern anchored, as the format says the case anchors it.
  private func matches(_ value: String, _ pattern: String) -> Bool {
    guard let regex = try? NSRegularExpression(pattern: pattern) else {
      return false
    }

    let range = NSRange(value.startIndex..., in: value)

    return regex.firstMatch(in: value, range: range) != nil
  }
}
