import Foundation

/// The part of an issuer's OpenID Connect discovery document the client uses. Read loosely
/// rather than as the published `OpenIdConfigurationResponse`, which requires every one of its
/// eighteen fields: only these five are needed, and an issuer that does not offer revocation or
/// an end-session endpoint can still sign a person in.
struct Discovery: Decodable, Sendable {
  let issuer: String
  let authorizationEndpoint: URL
  let tokenEndpoint: URL
  let revocationEndpoint: URL?
  let endSessionEndpoint: URL?

  enum CodingKeys: String, CodingKey {
    case issuer
    case authorizationEndpoint = "authorization_endpoint"
    case tokenEndpoint = "token_endpoint"
    case revocationEndpoint = "revocation_endpoint"
    case endSessionEndpoint = "end_session_endpoint"
  }
}

/// The issuer's discovery document, read once and held for the client's life. A read that fails
/// is not held, so the next call tries again.
actor DiscoveryCache {
  private let issuer: String
  private let transport: any HTTPTransport
  private var reading: Task<Discovery, any Error>?

  init(issuer: String, transport: any HTTPTransport) {
    self.issuer = issuer
    self.transport = transport
  }

  func document() async throws -> Discovery {
    if let reading {
      return try await reading.value
    }

    let task = Task { try await read() }

    reading = task

    do {
      return try await task.value
    } catch {
      if reading == task {
        reading = nil
      }

      throw error
    }
  }

  private func read() async throws -> Discovery {
    guard let url = URL(string: "\(issuer)/.well-known/openid-configuration") else {
      throw CanopyError.clientRefusal("invalid_issuer", "\(issuer) is not a URL.")
    }

    let response = try await HTTPReading.send(
      HTTPRequest(method: "GET", url: url),
      over: transport
    )

    guard response.isSuccess else {
      throw CanopyError.refused(
        code: "invalid_issuer",
        description: "\(url.absoluteString) answered \(response.status). Check the issuer.",
        status: response.status,
        retryAfterSeconds: nil,
        details: nil
      )
    }

    let discovery = try HTTPReading.decode(Discovery.self, from: response, url: url)

    // OpenID Connect Discovery 4.3: the document must name the issuer it was fetched for, or its
    // endpoints belong to someone else.
    guard discovery.issuer == issuer else {
      throw CanopyError.clientRefusal(
        "invalid_issuer",
        "The discovery document names \(discovery.issuer), not \(issuer)."
      )
    }

    return discovery
  }
}
