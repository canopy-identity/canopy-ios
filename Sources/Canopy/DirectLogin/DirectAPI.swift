import Foundation

/// A Direct API client's configuration, as the app gives it.
struct DirectConfiguration: Sendable {
  /// Where the Direct API is, as an origin without trailing slashes: every route is
  /// `/v1/identity/auth/<route>` on it.
  let baseURL: String
  let publishableKey: String

  init(baseURL: URL, publishableKey: String) {
    var value = baseURL.absoluteString

    while value.hasSuffix("/") {
      value.removeLast()
    }

    self.baseURL = value
    self.publishableKey = publishableKey
  }

  /// The address of a Direct API route, with `query` in its order.
  func url(_ route: String, query: [(String, String)] = []) -> URL {
    let address = "\(baseURL)/v1/identity/auth/\(route)"

    guard let url = URL(string: address) else {
      return URL(fileURLWithPath: "/")
    }

    return query.isEmpty ? url : HostedLogin.address(url, query)
  }
}

/// Requests to the Direct API that carry no session: the public reads and the sign-in steps.
/// A refusal throws `CanopyError.refused` with the API's code; no answer, or an answer that
/// cannot be read, throws `CanopyError.unreachable`.
struct DirectAPI: Sendable {
  let configuration: DirectConfiguration
  let transport: any HTTPTransport

  /// A request to `route`. A body is sent as JSON.
  func request(
    _ method: String,
    _ route: String,
    query: [(String, String)] = [],
    body: (any Encodable & Sendable)? = nil
  ) throws -> HTTPRequest {
    var request = HTTPRequest(method: method, url: configuration.url(route, query: query))

    if let body {
      request.headers["Content-Type"] = "application/json"
      request.body = try JSONEncoder().encode(body)
    }

    return request
  }

  /// Send `request`, returning a successful answer; a failure throws the API's refusal.
  func send(_ request: HTTPRequest) async throws -> HTTPResponse {
    let response = try await HTTPReading.send(request, over: transport)

    guard response.isSuccess || response.status == 304 else {
      throw HTTPReading.apiRefusal(
        response, body: try HTTPReading.json(of: response, from: request.url))
    }

    return response
  }

  /// The `data` of a successful answer.
  static func data<T: Decodable & Sendable>(_ type: T.Type, of response: HTTPResponse, url: URL)
    throws -> T
  {
    try HTTPReading.decode(DataEnvelope<T>.self, from: response, url: url).data
  }

  /// POST a JSON body to `route` and return the answer's `data`.
  func post<T: Decodable & Sendable>(
    _ route: String, _ body: any Encodable & Sendable, answer: T.Type
  ) async throws -> T {
    let request = try request("POST", route, body: body)
    let response = try await send(request)

    return try Self.data(answer, of: response, url: request.url)
  }

  /// POST a JSON body to `route`, for its success alone.
  func post(_ route: String, _ body: any Encodable & Sendable) async throws {
    _ = try await send(try request("POST", route, body: body))
  }
}

/// How a Direct API session refreshes: `POST refresh` with the refresh token in the body, which
/// answers a rotated refresh token and the person.
struct DirectRefresher: SessionRefresher {
  let api: DirectAPI

  func refresh(using refreshToken: String) async throws -> IssuedTokens {
    let answer: IdentityRefreshResponse

    do {
      answer = try await api.post(
        "refresh", RefreshToken(refreshToken: refreshToken), answer: IdentityRefreshResponse.self)
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      throw RefreshFailure.answered(canopyError(error))
    }

    guard !answer.accessToken.isEmpty else {
      throw RefreshFailure.answered(
        .unreachable(
          url: api.configuration.url("refresh"),
          reason: "The response could not be read: its access_token is empty."
        )
      )
    }

    return IssuedTokens(
      accessToken: answer.accessToken,
      refreshToken: answer.refreshToken,
      idToken: nil,
      expiresIn: Double(answer.expiresIn),
      identity: answer.identity
    )
  }

  /// End, with its own tokens, the session a refresh was answered in after that session ended
  /// here, as a sign-in's late answer is.
  func discard(_ issued: IssuedTokens) async {
    guard
      var request = try? api.request(
        "POST", "logout", body: IdentityLogout(refreshToken: issued.refreshToken))
    else {
      return
    }

    request.headers["Authorization"] = "Bearer \(issued.accessToken)"
    _ = try? await api.send(request)
  }
}

extension SignupAnswer {
  /// The answer as the loosely read JSON the request types carry.
  var json: JSONValue {
    switch self {
    case .text(let text):
      return .string(text)
    case .number(let number):
      return .number(number)
    case .flag(let flag):
      return .bool(flag)
    }
  }
}

extension Dictionary where Key == String, Value == SignupAnswer {
  var json: [String: JSONValue] {
    mapValues(\.json)
  }
}
