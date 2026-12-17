import CryptoKit
import Foundation

/// Where a session notes, outside its `TokenStore`, that the store owes a deletion: a sign-out
/// whose deletion failed. The store itself is what failed, so the note cannot live in it; while
/// it stands, the stored session is never restored, and the deletion is tried again before the
/// store is next read or written.
protocol PendingWipe: Sendable {
  /// Whether a deletion is owed.
  var isOwed: Bool { get }
  /// Note that a deletion is owed.
  func owe()
  /// The deletion was made, or a newer session replaced what was stored: nothing is owed.
  func settle()
}

/// The note as an empty file in the app's Application Support folder, named by a digest of the
/// client's store, so each client has its own. It carries no data protection, so it is read and
/// written before the device's first unlock too, when the Keychain is not.
struct FilePendingWipe: PendingWipe {
  let url: URL

  /// The note for the store named by `name`, the Keychain account the client's default store
  /// uses.
  init(name: String) {
    let folder =
      FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? FileManager.default.temporaryDirectory
    let digest = SHA256.hash(data: Data(name.utf8)).map { String(format: "%02x", $0) }.joined()

    url = folder.appendingPathComponent("com.canopy-io", isDirectory: true)
      .appendingPathComponent("\(digest).wipe")
  }

  var isOwed: Bool {
    FileManager.default.fileExists(atPath: url.path)
  }

  func owe() {
    try? FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? Data().write(to: url, options: [.atomic, .noFileProtection])
  }

  func settle() {
    try? FileManager.default.removeItem(at: url)
  }
}

/// The note held in memory, for a client made without a file of its own.
///
/// `@unchecked Sendable` because the compiler cannot see that `NSLock` guards `owed`: every
/// access takes the lock.
final class MemoryPendingWipe: PendingWipe, @unchecked Sendable {
  private let lock = NSLock()
  private var owed = false

  init() {}

  var isOwed: Bool {
    lock.lock()
    defer { lock.unlock() }

    return owed
  }

  func owe() {
    lock.lock()
    owed = true
    lock.unlock()
  }

  func settle() {
    lock.lock()
    owed = false
    lock.unlock()
  }
}
