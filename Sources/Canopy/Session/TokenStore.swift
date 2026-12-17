import Foundation

/// Where a client keeps its session between launches: the tokens, as one opaque value the SDK
/// writes and reads back.
///
/// The client owns its store: it is handed over when the client is made and used only from the
/// client's own isolation, so an implementation needs no locking of its own.
public protocol TokenStore {
  /// The value last written, or `nil` when there is none.
  func read() throws -> Data?

  /// Replace the stored value.
  func write(_ data: Data) throws

  /// Remove the stored value. Removing one that is not there is not an error. When it throws,
  /// the client notes outside the store that the deletion is owed: the value is not read back,
  /// at this launch or a later one, and the deletion is tried again before the store is next
  /// read or written.
  func delete() throws
}

/// A store that keeps the session in memory only, so it is gone when the app quits: the next
/// launch starts signed out.
public final class InMemoryTokenStore: TokenStore {
  private var data: Data?

  /// An empty store.
  public init() {}

  /// The value last written, or `nil`.
  public func read() -> Data? {
    data
  }

  /// Replace the value.
  public func write(_ data: Data) {
    self.data = data
  }

  /// Forget the value.
  public func delete() {
    data = nil
  }
}
