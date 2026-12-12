import SwiftUI

#if canImport(UIKit)
  import UIKit
#endif

/// A part of the screen the focused field is scrolled to show: the whole field, its box, its
/// error, a button, or the banner a refusal is shown in at the top of the form.
enum RevealPart: Hashable {
  case field(FieldKey)
  case box(FieldKey)
  case error(FieldKey)
  case button(FormAction)
  case banner
}

/// Where each part stands in the scrolled column, read from one drawing of the screen.
struct RevealFrames: PreferenceKey {
  static let defaultValue: [RevealPart: CGRect] = [:]

  static func reduce(value: inout [RevealPart: CGRect], nextValue: () -> [RevealPart: CGRect]) {
    value.merge(nextValue()) { _, new in new }
  }
}

/// Where the scrolled column's window onto the screen stands, in global coordinates.
struct RevealWindow: PreferenceKey {
  static let defaultValue: CGRect = .zero

  /// Only the scroll view says where it stands; every other view's silence is not a frame.
  static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
    let next = nextValue()

    if next != .zero {
      value = next
    }
  }
}

/// The top of the keyboard while it is up, in global coordinates: the scroll view keeps its
/// height under the keyboard and only insets what it scrolls, so the room it shows is measured
/// against the keyboard itself.
enum KeyboardEdge {
  #if canImport(UIKit)
    static var changes: NotificationCenter.Publisher {
      NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)
    }

    static var hides: NotificationCenter.Publisher {
      NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)
    }

    /// The keyboard's top from a change, or `nil` where it is off the screen.
    static func top(_ note: Notification) -> CGFloat? {
      guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else {
        return nil
      }

      return end.minY < UIScreen.main.bounds.maxY ? end.minY : nil
    }
  #endif

  /// The height of `window` above `keyboardTop`.
  static func room(window: CGRect, keyboardTop: CGFloat?) -> CGFloat {
    max(min(window.maxY, keyboardTop ?? window.maxY) - window.minY, .zero)
  }
}

/// The field the views under it belong to, so its box and its error can say where they stand.
private struct RevealFieldKey: EnvironmentKey {
  static let defaultValue: FieldKey? = nil
}

extension EnvironmentValues {
  var revealField: FieldKey? {
    get { self[RevealFieldKey.self] }
    set { self[RevealFieldKey.self] = newValue }
  }
}

extension View {
  /// Says where this view stands in the scrolled column, as `part`; `nil` says nothing.
  func revealFrame(_ part: RevealPart?) -> some View {
    background(
      GeometryReader { proxy in
        Color.clear.preference(
          key: RevealFrames.self,
          value: part.map { [$0: proxy.frame(in: .named(FieldReveal.space))] } ?? [:])
      })
  }
}

/// What the screen scrolls to when a field takes focus: the first of these that fits above the
/// keyboard, each tried with a margin and then without one. With the error banner and the
/// button its Return presses, then with the banner, then with the button: the whole field, then
/// its box and its error without the label and hint above them. Then the whole field alone, its
/// box and its error, and its box. Where not even the box fits, its top is brought to the top of
/// the room.
enum FieldReveal {
  /// The coordinate space of the scrolled column.
  static let space = "canopy.form.column"
  /// The room left above and below what is shown, where it fits.
  static let margin: CGFloat = 16
  /// How long the screen waits for the target to be drawn before scrolling to it, in
  /// nanoseconds: two frames.
  static let drawStep: UInt64 = 34_000_000

  /// The stretch of the column to show, and whether it is shown from its top because it does not
  /// fit.
  struct Plan: Equatable {
    var rect: CGRect
    var fromTop = false
  }

  /// The stretch to show for `focused`: `banner` only where the field has no error of its own,
  /// `button` the one its Return presses.
  static func plan(
    focused: FieldKey, frames: [RevealPart: CGRect], submit: FormAction?, room: CGFloat
  ) -> Plan? {
    guard room > .zero, let field = frames[.field(focused)] else {
      return nil
    }

    let box = frames[.box(focused)] ?? field
    let error = frames[.error(focused)]
    let banner = error == nil ? frames[.banner] : nil
    let button = submit.flatMap { frames[.button($0)] }

    let core = union(box, error)
    let choices: [CGRect?] = [
      union(field, banner, button),
      union(core, banner, button),
      banner == nil ? nil : union(field, banner),
      banner == nil ? nil : union(core, banner),
      button == nil ? nil : union(field, button),
      button == nil ? nil : union(core, button),
      field,
      core,
    ]

    for choice in choices.compactMap({ $0 }) {
      for margin in [Self.margin, .zero] where choice.height + margin * 2 <= room {
        return Plan(rect: choice.insetBy(dx: .zero, dy: -margin))
      }
    }

    // The box and its error do not fit: the box at the top shows as much of the error as fits.
    return Plan(rect: box, fromTop: true)
  }

  private static func union(_ first: CGRect, _ rest: CGRect?...) -> CGRect {
    rest.compactMap { $0 }.reduce(first) { $0.union($1) }
  }
}

/// An empty stretch of the column, where a plan says, for the screen to scroll to.
struct RevealTarget: View {
  let plan: FieldReveal.Plan?

  var body: some View {
    let rect = plan?.rect ?? .zero
    let top = max(rect.minY, .zero)

    VStack(spacing: .zero) {
      Color.clear.frame(height: top)
      Color.clear
        .frame(width: 1, height: max(rect.maxY - top, 1))
        .id(ScreenAnchor.reveal)
      Spacer(minLength: .zero)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}
