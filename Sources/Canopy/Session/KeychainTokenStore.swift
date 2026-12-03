import Foundation
import Security

/// A store that keeps the session in the Keychain, as one generic password item.
///
/// The item is readable after the device's first unlock since it started, so the session can
/// be refreshed while the app runs in the background, and it is never migrated to another device
/// by a backup (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`). It is written to the
/// data protection keychain, the one iOS has, on macOS too.
public struct KeychainTokenStore: TokenStore, Sendable {
  /// A Keychain call that did not succeed, with the `OSStatus` it returned.
  public struct Failure: Error, Sendable, Equatable {
    /// The status the Security framework returned, for example `errSecInteractionNotAllowed`
    /// when the device has not been unlocked since it started.
    public let status: OSStatus
  }

  /// The item's `kSecAttrService`.
  public let service: String
  /// The item's `kSecAttrAccount`.
  public let account: String

  /// A store for the item named by `service` and `account`. Two clients that share both share
  /// one session.
  public init(service: String, account: String) {
    self.service = service
    self.account = account
  }

  /// The stored value, or `nil` when there is no item.
  public func read() throws -> Data? {
    var query = baseQuery

    query[kSecReturnData as String] = true
    query[kSecMatchLimit as String] = kSecMatchLimitOne

    var result: CFTypeRef?
    let status = SecItemCopyMatching(query as CFDictionary, &result)

    if status == errSecItemNotFound {
      return nil
    }

    guard status == errSecSuccess else {
      throw Failure(status: status)
    }

    return result as? Data
  }

  /// Replace the stored value, adding the item when there is none.
  public func write(_ data: Data) throws {
    let attributes: [String: Any] = [
      kSecValueData as String: data,
      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
    ]
    let status = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)

    if status == errSecSuccess {
      return
    }

    guard status == errSecItemNotFound else {
      throw Failure(status: status)
    }

    let added = SecItemAdd(baseQuery.merging(attributes) { $1 } as CFDictionary, nil)

    guard added == errSecSuccess else {
      throw Failure(status: added)
    }
  }

  /// Remove the item. Removing one that is not there is not an error.
  public func delete() throws {
    let status = SecItemDelete(baseQuery as CFDictionary)

    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw Failure(status: status)
    }
  }

  private var baseQuery: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: account,
      kSecUseDataProtectionKeychain as String: true,
    ]
  }
}
