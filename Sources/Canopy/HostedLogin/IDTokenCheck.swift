import Foundation

/// Checking an ID token received straight from the token endpoint.
///
/// The signature is not checked: OpenID Connect Core 3.1.3.7 lets a client skip it for a token
/// it received directly from the token endpoint over TLS, which is the only way this SDK receives
/// one. Everything that ties the token to this sign-in is checked: the issuer, the audience, the
/// nonce this sign-in sent, and that it has not expired. A backend verifying a token it was handed
/// verifies the signature too.
enum IDTokenCheck {
  /// The token's claims, or an `invalid_token` refusal naming the check it failed. `nonce` is
  /// `nil` for an ID token a refresh returned, which answers no sign-in of its own.
  static func check(
    _ token: String,
    issuer: String,
    clientID: String,
    nonce: String?,
    now: Date
  ) throws -> [String: JSONValue] {
    let claims = try JWT.claims(of: token)
    let audiences: [String]

    switch claims["aud"] {
    case .string(let audience):
      audiences = [audience]
    case .array(let values):
      audiences = values.compactMap(\.stringValue)
    default:
      audiences = []
    }

    guard claims["iss"]?.stringValue == issuer else {
      let named = claims["iss"]?.stringValue ?? "missing"

      throw CanopyError.clientRefusal(
        "invalid_token",
        "The ID token's issuer is \(named), not \(issuer)."
      )
    }

    guard audiences.contains(clientID) else {
      throw CanopyError.clientRefusal(
        "invalid_token", "The ID token was not issued to this client.")
    }

    if let nonce, claims["nonce"]?.stringValue != nonce {
      throw CanopyError.clientRefusal(
        "invalid_token",
        "The ID token answers another sign-in: its nonce does not match."
      )
    }

    // In whole seconds, as a JWT's times are: an expiry equal to the clock has passed.
    guard let expiry = claims["exp"]?.numberValue, expiry > now.timeIntervalSince1970.rounded(.down)
    else {
      throw CanopyError.clientRefusal("invalid_token", "The ID token has expired.")
    }

    return claims
  }
}
