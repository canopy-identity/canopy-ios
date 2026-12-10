import SwiftUI

#if canImport(UIKit)
  import UIKit
#endif

/// The parts of the form that differ by OS version, each with what an older OS draws instead.

/// Scrolling lowers the keyboard, from iOS 16; earlier the keyboard stays up.
struct DismissesKeyboardOnScroll: ViewModifier {
  func body(content: Content) -> some View {
    if #available(iOS 16, macOS 13, *) {
      content.scrollDismissesKeyboard(.interactively)
    } else {
      content
    }
  }
}

/// A text editor on the field's own ground, from iOS 16; earlier it keeps the system's.
struct ClearTextEditorBackground: ViewModifier {
  func body(content: Content) -> some View {
    if #available(iOS 16, macOS 13, *) {
      content.scrollContentBackground(.hidden)
    } else {
      content
    }
  }
}

/// Letter spacing on a control, from iOS 16; earlier the control keeps the font's own.
struct ControlTracking: ViewModifier {
  let tracking: CGFloat

  func body(content: Content) -> some View {
    if #available(iOS 16, macOS 13, *) {
      content.tracking(tracking)
    } else {
      content
    }
  }
}

/// A screen reader hears a box to tick as a toggle, on or off, from iOS 17; earlier as a button
/// that is selected when ticked.
struct ToggleTraits: ViewModifier {
  let on: Bool

  func body(content: Content) -> some View {
    if #available(iOS 17, macOS 14, *) {
      content.accessibilityAddTraits(on ? [.isToggle, .isSelected] : .isToggle)
    } else {
      content.accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
  }
}

/// Says a message to a screen reader.
enum FormAnnouncer {
  static func announce(_ text: String) {
    #if canImport(UIKit)
      UIAccessibility.post(notification: .announcement, argument: text)
    #endif
  }
}
