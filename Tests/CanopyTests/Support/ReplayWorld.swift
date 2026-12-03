import CryptoKit
import Foundation

@testable import Canopy

/// The replay clock's start: a whole second, as the format asks.
let replayStart: Double = 1_800_000_000

/// Everything a conformance case fakes, in one actor: the transport that checks each request
/// against the case and answers it with the case's canned response, the browser sheet that
/// records where the client sends the person, and what the case has captured and encoded along
/// the way.
///
/// During a step whose calls are made together, the world holds every answer, and the batching
/// window permission checks wait on, until the replay has seen each call arrive: "each is
/// started, in order, before any response is delivered".
actor ReplayWorld: HTTPTransport, WebAuthenticator {
  private let testCase: JSON
  private let discoveryURL: String

  private var captured: [String: String] = [:]
  private var encoded: [String: (token: String, claims: JSON)] = [:]
  private var pending: [JSON] = []
  private var holding = false
  private var held: [CheckedContinuation<Void, Never>] = []
  private var sheet: CheckedContinuation<URL, any Error>?

  private(set) var problems: [String] = []
  private(set) var navigations: [URL] = []
  /// While set, every request but discovery is answered with it, unchecked: the sign-in that
  /// reaches a case's starting session is not one of its steps.
  var setupAnswer: JSON?

  init(testCase: JSON) {
    self.testCase = testCase

    var issuer = testCase["client"]?["issuer"]?.string ?? ""

    while issuer.hasSuffix("/") {
      issuer.removeLast()
    }

    discoveryURL = "\(issuer)/.well-known/openid-configuration"
  }

  // MARK: - The step's requests

  func expect(_ exchanges: [JSON]) {
    pending = exchanges
  }

  /// Any exchange the step listed and the client never asked for.
  func unmadeExchanges() -> [String] {
    let left = pending.map { exchange in
      "not requested: \(exchange["request"]?["method"]?.string ?? "") "
        + (exchange["request"]?["url"]?.string ?? "")
    }

    pending = []

    return left
  }

  func takeProblems() -> [String] {
    let taken = problems

    problems = []

    return taken
  }

  func setSetupAnswer(_ answer: JSON?) {
    setupAnswer = answer
  }

  func hold() {
    holding = true
  }

  func release() {
    holding = false

    for waiter in held {
      waiter.resume()
    }

    held = []
  }

  /// The permission checks' batching window: immediate, except while calls made together are
  /// still arriving.
  func batchGate() async {
    if holding {
      await withCheckedContinuation { held.append($0) }
    }
  }

  // MARK: - HTTPTransport

  func send(_ request: HTTPRequest) async throws -> HTTPResponse {
    let outcome = answer(to: request)

    if holding {
      await withCheckedContinuation { held.append($0) }
    }

    return try outcome.get()
  }

  private func answer(to request: HTTPRequest) -> Result<HTTPResponse, any Error> {
    if request.method == "GET", request.url.absoluteString == discoveryURL {
      return canned(testCase["discovery"] ?? .null)
    }

    if let setupAnswer {
      return canned(setupAnswer)
    }

    let place = "\(request.method) \(originAndPath(request.url))"

    guard !pending.isEmpty else {
      problems.append("\(place): requested, but the case lists no request here")

      return .failure(URLError(.cannotConnectToHost))
    }

    let exchange = pending.removeFirst()
    let expected = exchange["request"] ?? .null
    let method = expected["method"]?.string ?? ""
    let url = expected["url"]?.string ?? ""

    if request.method != method || originAndPath(request.url) != url {
      problems.append("\(place): requested, but the case expects \(method) \(url)")
    }

    matchQuery(queryOf(request.url), expected["query"], "\(place) query")

    if let form = expected["form"] {
      matchQuery(formOf(request.body), form, "\(place) form")
    }

    if let json = expected["json"] {
      let sent = request.body.flatMap { try? JSONReader.parse($0) }

      match(sent, json, "\(place) json")
    }

    for member in expected["headers"]?.members ?? [] {
      let value = request.headers.first {
        $0.key.caseInsensitiveCompare(member.key) == .orderedSame
      }?.value

      match(value.map(JSON.string), member.value, "\(place) header \(member.key)")
    }

    return canned(exchange["response"] ?? .null)
  }

  private func canned(_ canned: JSON) -> Result<HTTPResponse, any Error> {
    if canned["network_error"] == .bool(true) {
      return .failure(URLError(.notConnectedToInternet))
    }

    var response = HTTPResponse(status: Int(canned["status"].flatMap(number) ?? 200))

    if let text = canned["text"]?.string {
      response.body = Data(text.utf8)
    } else if let body = canned["body"] {
      response.body = Data(resolve(body).description.utf8)
      response.headers["content-type"] = "application/json"
    }

    for member in canned["headers"]?.members ?? [] {
      response.headers[member.key] = member.value.string
    }

    return .success(response)
  }

  // MARK: - WebAuthenticator

  var sheetIsOpen: Bool { sheet != nil }

  func authenticate(at url: URL, callback: URL) async throws -> URL {
    navigations.append(url)

    guard sheet == nil else {
      problems.append("a second browser sheet opened while one was open")

      throw CancellationError()
    }

    return try await withCheckedThrowingContinuation { sheet = $0 }
  }

  /// The sheet ends: sent to `result`'s address, or closed.
  func resolveSheet(_ result: Result<URL, any Error>) {
    let open = sheet

    sheet = nil
    open?.resume(with: result)
  }

  func popNavigation() -> URL? {
    navigations.popLast()
  }

  // MARK: - Values that are not literal

  func capture(_ name: String, _ value: String) {
    captured[name] = value
  }

  /// A value with every reference resolved.
  func resolve(_ value: JSON, inClaims: Bool = false) -> JSON {
    if let (kind, name) = reference(value) {
      switch kind {
      case "clock_seconds" where inClaims:
        return .number(replayStart + (number(name) ?? 0))
      case "captured":
        return name.string.flatMap { captured[$0] }.map(JSON.string) ?? .null
      case "token":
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

  /// The claims a named token was served with.
  func claimsOf(_ name: String) -> JSON {
    encode(name).claims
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

  /// Match one sent value (`nil`: not sent), capturing what the matcher asks to.
  func match(_ actual: JSON?, _ matcher: JSON, _ place: String) {
    if isRule(matcher) {
      if matcher["absent"] == .bool(true) {
        if actual != nil {
          problems.append("\(place): sent, but the case says it is not")
        }

        return
      }

      guard let sent = actual?.string else {
        problems.append("\(place): not sent")

        return
      }

      if let pattern = matcher["pattern"]?.string, !matches(sent, pattern) {
        problems.append("\(place): \(sent) does not match \(pattern)")
      }

      if let challenge = matcher["verifies_challenge"]?.string,
        s256(sent) != captured[challenge]
      {
        problems.append("\(place): not the verifier of \(challenge)")
      }

      if let name = matcher["capture"]?.string {
        captured[name] = sent
      }

      return
    }

    if case .object(let members) = matcher, reference(matcher) == nil {
      guard case .object = actual else {
        problems.append("\(place): expected an object")

        return
      }

      for member in members {
        match(actual?[member.key], member.value, "\(place).\(member.key)")
      }

      return
    }

    if case .array(let matchers) = matcher {
      guard let values = actual?.array, values.count == matchers.count else {
        problems.append("\(place): expected \(matchers.count) entries")

        return
      }

      for (index, inner) in matchers.enumerated() {
        match(values[index], inner, "\(place)[\(index)]")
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

  private func reference(_ value: JSON) -> (String, JSON)? {
    guard case .object(let members) = value, members.count == 1,
      ["token", "bearer", "captured", "clock_seconds"].contains(members[0].key)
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

  private func matches(_ value: String, _ pattern: String) -> Bool {
    guard let regex = try? NSRegularExpression(pattern: pattern) else {
      return false
    }

    let range = NSRange(value.startIndex..., in: value)

    return regex.firstMatch(in: value, range: range) != nil
  }

  private func s256(_ value: String) -> String {
    Base64URL.encode(Data(SHA256.hash(data: Data(value.utf8))))
  }
}

func number(_ value: JSON) -> Double? {
  if case .number(let number) = value {
    return number
  }

  return nil
}

/// Scheme, host and path, as the cases name an address.
func originAndPath(_ url: URL) -> String {
  guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
    return url.absoluteString
  }

  let port = components.port.map { ":\($0)" } ?? ""

  return "\(components.scheme ?? ""):\(components.host.map { "//\($0)" } ?? "")\(port)"
    + components.percentEncodedPath
}

/// An address's query parameters, decoded; the first of a repeated name.
func queryOf(_ url: URL) -> [String: String] {
  var parameters: [String: String] = [:]

  for item in URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? [] {
    if parameters[item.name] == nil {
      parameters[item.name] = item.value ?? ""
    }
  }

  return parameters
}

/// An `application/x-www-form-urlencoded` body's fields, decoded.
func formOf(_ body: Data?) -> [String: String] {
  var fields: [String: String] = [:]
  let text = body.flatMap { String(data: $0, encoding: .utf8) } ?? ""

  for pair in text.split(separator: "&") {
    let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
    let decode = { (raw: Substring) in
      raw.replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? String(raw)
    }
    let name = decode(parts[0])

    if fields[name] == nil {
      fields[name] = parts.count > 1 ? decode(parts[1]) : ""
    }
  }

  return fields
}

/// `value` as a query component, everything but the unreserved characters percent-encoded.
func queryEscape(_ value: String) -> String {
  let unreserved = CharacterSet(
    charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
  )

  return value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? value
}
