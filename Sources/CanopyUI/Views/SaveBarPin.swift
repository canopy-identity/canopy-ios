import SwiftUI

/// The save bar while it has changes to save (Discard and Save, or a save that is out), and where
/// its place in the form stands on the screen.
struct SaveBarPlace: Equatable {
  var block: SaveBarBlock
  var frame: CGRect
}

/// The save bar's place, said by the bar while it has changes to save, and by nothing else.
struct SaveBarPlaceKey: PreferenceKey {
  static let defaultValue: SaveBarPlace? = nil

  static func reduce(value: inout SaveBarPlace?, nextValue: () -> SaveBarPlace?) {
    value = nextValue() ?? value
  }
}

/// While the form has changes to save, the save bar stays in reach: where its place in the form
/// is below the room the screen shows (above the keyboard while it is up), the screen draws it at
/// the foot of that room, as a sticky footer is, and keeps the focused field above it. It stays
/// in its place where it would take more than `maxShare` of the room, which then belongs to the
/// field being typed in.
enum SaveBarPin {
  /// How far above the foot of the room the pinned bar stands.
  static let gap: CGFloat = 8
  /// The most of the room the pinned bar takes.
  static let maxShare: CGFloat = 0.5

  /// The bar as the screen draws it: its place, the height kept for it at the foot of the room,
  /// and whether it is drawn there now.
  struct State: Equatable {
    var place: SaveBarPlace
    var kept: CGFloat
    var pinned: Bool
  }

  /// The bar at `place` in `room`, whose foot is `foot` on the screen; `nil` where it stays in its
  /// place.
  static func state(_ place: SaveBarPlace?, room: CGFloat, foot: CGFloat) -> State? {
    guard let place, place.frame.height > .zero, place.frame.height + gap <= room * maxShare
    else {
      return nil
    }

    return State(
      place: place, kept: place.frame.height + gap, pinned: place.frame.maxY > foot - gap)
  }
}

/// Whether the screen draws the save bar pinned, so its place in the form stands empty.
private struct SaveBarPinnedKey: EnvironmentKey {
  static let defaultValue = false
}

extension EnvironmentValues {
  var saveBarPinned: Bool {
    get { self[SaveBarPinnedKey.self] }
    set { self[SaveBarPinnedKey.self] = newValue }
  }
}

/// The latest place the bar said, held by reference so that reading it never redraws.
final class SaveBarPlaceStore {
  var place: SaveBarPlace?
}
