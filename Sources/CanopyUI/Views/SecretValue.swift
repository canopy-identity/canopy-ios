import Combine
import SwiftUI

#if canImport(UIKit)
  import UIKit
#elseif canImport(AppKit)
  import AppKit
#endif

/// Whether a secret on the screen (recovery codes, an authenticator app's key) is hidden: from
/// when the app stops being active until it is active again. iOS takes the picture of the screen
/// the app switcher shows after the app resigns active, so the secret is not in it.
///
/// Read from the application's own notifications rather than `scenePhase`, which a form hosted
/// in a UIKit controller does not always receive.
@MainActor
final class SecretCover: ObservableObject {
  #if canImport(UIKit)
    static let resigns = UIApplication.willResignActiveNotification
    static let returns = UIApplication.didBecomeActiveNotification
  #elseif canImport(AppKit)
    static let resigns = NSApplication.willResignActiveNotification
    static let returns = NSApplication.didBecomeActiveNotification
  #endif

  @Published private(set) var hidden = false

  private var watching: Set<AnyCancellable> = []

  init(center: NotificationCenter = .default) {
    center.publisher(for: Self.resigns)
      .sink { [weak self] _ in
        MainActor.assumeIsolated { self?.hidden = true }
      }
      .store(in: &watching)
    center.publisher(for: Self.returns)
      .sink { [weak self] _ in
        MainActor.assumeIsolated { self?.hidden = false }
      }
      .store(in: &watching)
  }
}

/// A secret value: marked privacy sensitive, and drawn clear while the app is not active, in
/// the same place, so nothing around it moves. Screenshots and recording are left alone: a
/// person may keep a picture of their own codes.
struct SecretValue: ViewModifier {
  @StateObject private var cover = SecretCover()

  func body(content: Content) -> some View {
    content
      .privacySensitive()
      .opacity(cover.hidden ? 0 : 1)
  }
}

extension View {
  /// Mark a secret value, hidden while the app is not active (`SecretValue`).
  func secretValue() -> some View {
    modifier(SecretValue())
  }
}
