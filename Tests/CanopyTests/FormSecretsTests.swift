import Foundation
import Testing

@testable import CanopyUI

#if canImport(UIKit)
  import UIKit
  import UniformTypeIdentifiers
#endif

/// How the form keeps the secrets it shows (recovery codes, an authenticator app's key) to the
/// person in front of it: hidden from the app switcher's picture, and copied to this device only,
/// for a while.
@MainActor
@Suite("Form secrets")
struct FormSecretsTests {
  @Test("a secret is hidden from when the app resigns active until it is active again")
  func coverFollowsTheApp() {
    let center = NotificationCenter()
    let cover = SecretCover(center: center)

    #expect(!cover.hidden)

    center.post(name: SecretCover.resigns, object: nil)

    #expect(cover.hidden)

    center.post(name: SecretCover.returns, object: nil)

    #expect(!cover.hidden)
  }

  #if canImport(UIKit)
    @Test("a copied value stays on this device, as plain text, for ten minutes")
    func pasteboardEntry() throws {
      let now = Date(timeIntervalSince1970: 1_800_000_000)
      let (items, options) = FormPasteboard.entry("ABCD EFGH", now: now)

      #expect(items.count == 1)
      #expect(items.first?[UTType.utf8PlainText.identifier] as? String == "ABCD EFGH")
      #expect(options[.localOnly] as? Bool == true)
      #expect(options[.expirationDate] as? Date == now.addingTimeInterval(600))
    }
  #endif
}
