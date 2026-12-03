import Foundation

/// A value read and written from any thread under a lock.
///
/// `@unchecked Sendable` because the compiler cannot see that `NSLock` guards `value`: every
/// access goes through `withLock`, so no two threads touch it at once. The package's floor (iOS
/// 15, macOS 12) predates `Mutex` and `OSAllocatedUnfairLock`, the checked alternatives. Used only
/// by the tests, for the clock the SDK reads synchronously and for what its synchronous
/// callbacks report.
final class Locked<Value: Sendable>: @unchecked Sendable {
  private let lock = NSLock()
  private var value: Value

  init(_ value: Value) {
    self.value = value
  }

  func withLock<Result>(_ body: (inout Value) -> Result) -> Result {
    lock.lock()
    defer { lock.unlock() }

    return body(&value)
  }

  var current: Value { withLock { $0 } }
}
