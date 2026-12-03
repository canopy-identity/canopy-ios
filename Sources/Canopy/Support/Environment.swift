import Foundation
import Security

/// Time, as the SDK reads it. Injected so a test moves it by hand.
struct SessionClock: Sendable {
  /// The current time.
  var now: @Sendable () -> Date
  /// How long the permission checks a screen asks for wait to share one request. It starts when
  /// the first check is queued and does not grow with the checks that follow, so a steady stream
  /// of checks is still sent.
  ///
  /// The system clock waits 8 milliseconds. A screen's views each start their check from their
  /// own task, and the main actor runs those tasks one after another: one yield gathered them
  /// only when no view did any work first, and 20 microseconds of work per view was enough to
  /// send one request per view. A timed window gathers the whole screen as long as starting its
  /// views takes less than the window; 5 milliseconds gathered eight views doing 500
  /// microseconds of work each, and 8 milliseconds leaves margin on a busy main actor while
  /// staying under one frame at 120 Hz. A cancelled wait ends early rather than stranding the
  /// queued checks.
  var batchWindow: @Sendable () async -> Void

  /// The batching window the system clock waits, in nanoseconds.
  static let systemBatchWindow: UInt64 = 8_000_000

  static let system = SessionClock(
    now: { Date() },
    batchWindow: { try? await Task.sleep(nanoseconds: systemBatchWindow) }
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
