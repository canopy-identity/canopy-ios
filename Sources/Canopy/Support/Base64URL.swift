import Foundation

/// URL-safe base64 without padding, as RFC 7636 and JWTs use it.
enum Base64URL {
  static func encode(_ data: Data) -> String {
    data.base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }

  /// The bytes a URL-safe base64 value encodes, padded or not; `nil` when it is not base64.
  static func decode(_ value: String) -> Data? {
    var base64 =
      value
      .replacingOccurrences(of: "-", with: "+")
      .replacingOccurrences(of: "_", with: "/")

    base64 += String(repeating: "=", count: (4 - base64.count % 4) % 4)

    return Data(base64Encoded: base64)
  }
}

/// Reading a JWT's claims, without checking its signature. The SDK reads claims only from tokens
/// it received straight from Canopy over TLS, or that it stored itself.
enum JWT {
  /// The claims of `token`, or an `invalid_token` refusal when it is not a JWT with an object of
  /// claims.
  static func claims(of token: String) throws -> [String: JSONValue] {
    let segments = token.split(separator: ".", omittingEmptySubsequences: false)

    guard segments.count >= 2, !segments[1].isEmpty,
      let data = Base64URL.decode(String(segments[1]))
    else {
      throw CanopyError.clientRefusal("invalid_token", "The token is not a JWT.")
    }

    guard case .object(let claims)? = JSONValue.parse(data) else {
      throw CanopyError.clientRefusal("invalid_token", "The token has no claims.")
    }

    return claims
  }
}
