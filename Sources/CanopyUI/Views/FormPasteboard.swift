import SwiftUI

#if canImport(UIKit)
  import UIKit
  import UniformTypeIdentifiers
#endif

/// Where Copy puts a value: the device's pasteboard, on this device only and for ten minutes.
/// Every value the form copies is a secret (recovery codes, an authenticator app's key), so it
/// never reaches the person's other devices through Universal Clipboard, and does not stay once
/// it has been pasted where it belongs: ten minutes leaves time to paste the codes into a
/// password manager, or to switch to an authenticator app and type the key.
enum FormPasteboard {
  /// How long a copied value stays on the pasteboard, in seconds.
  static let lifetime: TimeInterval = 600

  #if canImport(UIKit)
    static func copy(_ value: String) {
      let (items, options) = entry(value, now: Date())

      UIPasteboard.general.setItems(items, options: options)
    }

    /// What `copy` puts on the pasteboard at `now`: the value as plain text, kept on this
    /// device, until `lifetime` has passed.
    static func entry(_ value: String, now: Date) -> (
      items: [[String: Any]], options: [UIPasteboard.OptionsKey: Any]
    ) {
      (
        [[UTType.utf8PlainText.identifier: value]],
        [.localOnly: true, .expirationDate: now.addingTimeInterval(lifetime)]
      )
    }
  #else
    static func copy(_ value: String) {}
  #endif
}
