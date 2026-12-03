import CryptoKit
import Foundation

/// A PKCE pair (RFC 7636), S256 only: Canopy refuses `plain`.
struct PKCE: Sendable {
  let verifier: String
  let challenge: String

  init(random: RandomSource) {
    verifier = random.randomString()
    challenge = Base64URL.encode(Data(SHA256.hash(data: Data(verifier.utf8))))
  }
}
