import Foundation

/// One request the SDK makes. A plain value rather than `URLRequest`, so a test transport can
/// read exactly what was sent.
struct HTTPRequest: Sendable {
  var method: String
  var url: URL
  var headers: [String: String] = [:]
  var body: Data?
}

/// One answer, whatever its status.
struct HTTPResponse: Sendable {
  var status: Int
  var headers: [String: String] = [:]
  var body = Data()

  var isSuccess: Bool { (200..<300).contains(status) }

  /// A header's value, its name matched without regard to case.
  func header(_ name: String) -> String? {
    headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
  }
}

/// Where the SDK's requests go. The default is `URLSessionTransport`; tests answer from a script.
protocol HTTPTransport: Sendable {
  /// Send `request` and return the answer, whatever its status. Throws only when no answer
  /// arrived at all.
  func send(_ request: HTTPRequest) async throws -> HTTPResponse
}

/// The transport an app gets: an ephemeral `URLSession`, so nothing the token endpoint or the API
/// answers is kept in a shared cookie store or cache.
struct URLSessionTransport: HTTPTransport {
  private let session = URLSession(configuration: .ephemeral)

  func send(_ request: HTTPRequest) async throws -> HTTPResponse {
    var urlRequest = URLRequest(url: request.url)

    urlRequest.httpMethod = request.method
    urlRequest.httpBody = request.body

    for (name, value) in request.headers {
      urlRequest.setValue(value, forHTTPHeaderField: name)
    }

    let (data, response) = try await session.data(for: urlRequest)

    guard let http = response as? HTTPURLResponse else {
      throw URLError(.badServerResponse)
    }

    var headers: [String: String] = [:]

    for (name, value) in http.allHeaderFields {
      if let name = name as? String, let value = value as? String {
        headers[name] = value
      }
    }

    return HTTPResponse(status: http.statusCode, headers: headers, body: data)
  }
}

/// How the SDK reads answers: every failure becomes a `CanopyError`, never a decoding error.
enum HTTPReading {
  /// Send `request`, named by the SDK's `User-Agent` unless it names its own; no answer at all
  /// is `unreachable`.
  static func send(_ request: HTTPRequest, over transport: any HTTPTransport) async throws
    -> HTTPResponse
  {
    do {
      return try await transport.send(ClientAgent.applied(to: request))
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      throw CanopyError.unreachable(url: request.url, reason: String(describing: error))
    }
  }

  /// A response's JSON body, an empty object when it has none. A body that is not JSON (a
  /// proxy's error page) is no answer from Canopy: a failure is still a failure, `server_error`
  /// with its status, and a success is an answer that could not be read.
  static func json(of response: HTTPResponse, from url: URL) throws -> JSONValue {
    if response.body.isEmpty {
      return .object([:])
    }

    if let value = JSONValue.parse(response.body) {
      return value
    }

    if !response.isSuccess {
      throw CanopyError.refused(
        code: "server_error",
        description: nil,
        status: response.status,
        retryAfterSeconds: retryAfter(of: response),
        details: nil
      )
    }

    throw CanopyError.unreachable(url: url, reason: "The response is not JSON.")
  }

  /// A successful answer decoded as `type`; one that does not decode is an answer that could not
  /// be read.
  static func decode<T: Decodable>(_ type: T.Type, from response: HTTPResponse, url: URL) throws
    -> T
  {
    do {
      return try JSONDecoder().decode(type, from: response.body)
    } catch {
      throw CanopyError.unreachable(url: url, reason: "The response could not be read: \(error)")
    }
  }

  /// The API's refusal, from its `{ "error": { "code", "message" } }` envelope, with the status
  /// and any `Retry-After`. A body naming no code is `server_error`.
  static func apiRefusal(_ response: HTTPResponse, body: JSONValue) -> CanopyError {
    let failure = body["error"]

    return .refused(
      code: failure?["code"]?.stringValue ?? "server_error",
      description: failure?["message"]?.stringValue,
      status: response.status,
      retryAfterSeconds: retryAfter(of: response),
      details: details(of: failure?["data"])
    )
  }

  /// What a refusal's `error.data` names that a caller acts on: the sign-up fields refused, or
  /// when an invitation's access ended. A `data` of another shape names nothing.
  static func details(of data: JSONValue?) -> RefusalDetails? {
    guard let data else {
      return nil
    }

    let effectiveTo = data["effective_to"]?.stringValue
    let fields = (try? JSONEncoder().encode(data)).flatMap {
      try? JSONDecoder().decode(SignupFieldsRefusalData.self, from: $0)
    }

    guard fields != nil || effectiveTo != nil else {
      return nil
    }

    return RefusalDetails(signupFields: fields?.fields ?? [], effectiveTo: effectiveTo)
  }

  /// A failed answer from the token or revocation endpoint: the OAuth shape (`error` a string)
  /// when the endpoint refused, Canopy's envelope (`error` an object) when the request never
  /// reached it, such as a server fault or the per-address rate limit.
  static func tokenRefusal(_ response: HTTPResponse, body: JSONValue) -> CanopyError {
    if let code = body["error"]?.stringValue {
      return .refused(
        code: code,
        description: body["error_description"]?.stringValue,
        status: response.status,
        retryAfterSeconds: retryAfter(of: response),
        details: nil
      )
    }

    return apiRefusal(response, body: body)
  }

  /// A response's `Retry-After`, in seconds, when it gives a positive number of them.
  static func retryAfter(of response: HTTPResponse) -> Double? {
    guard let raw = response.header("Retry-After"),
      let seconds = Double(raw.trimmingCharacters(in: .whitespaces)),
      seconds.isFinite, seconds > 0
    else {
      return nil
    }

    return seconds
  }
}

/// `application/x-www-form-urlencoded`, also used for query strings. Everything but the
/// unreserved characters is percent-encoded, so a `+` in a value is never read as a space.
enum FormEncoding {
  private static let unreserved = CharacterSet(
    charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
  )

  static func encode(_ pairs: [(String, String)]) -> String {
    pairs.map { "\(escape($0.0))=\(escape($0.1))" }.joined(separator: "&")
  }

  private static func escape(_ value: String) -> String {
    value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? value
  }
}
