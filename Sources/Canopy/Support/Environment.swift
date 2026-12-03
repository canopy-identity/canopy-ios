import Foundation
import Security

/// Time, as the SDK reads it. Injected so a test moves it by hand.
struct SessionClock: Sendable {
  /// The current time.
  var now: @Sendable () -> Date
  /// How long permission checks asked one after another wait to share a request. The system
  /// clock yields once, so the checks a caller asks for together, before awaiting any of them,
  /// go in one request.
  var batchWindow: @Sendable () async -> Void

  static let system = SessionClock(
    now: { Date() },
    batchWindow: { await Task.yield() }
  )
}

/// The random bytes a sign-in needs: the PKCE verifier, `state` and `nonce`.
struct RandomSource: Sendable {
  var bytes: @Sendable (Int) -> [UInt8]

  /// `SecRandomCopyBytes`, falling back to the system generator, which is also cryptographically
  /// secure on Apple platforms, in the unlikely case the first reports a failure.
  static let system = RandomSource { count in
    var bytes = [UInt8](repeating: 0, count: count)
    let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)

    if status != errSecSuccess {
      var generator = SystemRandomNumberGenerator()

      bytes = (0..<count).map { _ in UInt8.random(in: .min ... .max, using: &generator) }
    }

    return bytes
  }

  /// A high-entropy random string: 32 bytes, 43 characters once encoded.
  func randomString() -> String {
    Base64URL.encode(Data(bytes(32)))
  }
}
