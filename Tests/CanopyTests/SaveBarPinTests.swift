import CoreGraphics
import Testing

@testable import CanopyUI

/// While the form has changes to save, the save bar is drawn at the foot of the room when its
/// place is below it, and stays in its place where it would take more than half the room.
@Suite("Save bar pin")
struct SaveBarPinTests {
  private static func place(y: CGFloat, height: CGFloat = 80) -> SaveBarPlace {
    SaveBarPlace(
      block: SaveBarBlock(state: .unsaved, saving: false, note: "1 unsaved change"),
      frame: CGRect(x: 0, y: y, width: 300, height: height))
  }

  @Test("A bar below the room is pinned, keeping its height and the gap")
  func pinsBelowTheRoom() {
    let state = SaveBarPin.state(Self.place(y: 600), room: 400, foot: 500)

    #expect(state?.pinned == true)
    #expect(state?.kept == 80 + SaveBarPin.gap)
  }

  @Test("A bar whose place shows in the room keeps the room but is not pinned")
  func staysInPlaceInsideTheRoom() {
    let state = SaveBarPin.state(Self.place(y: 300), room: 400, foot: 500)

    #expect(state?.pinned == false)
    #expect(state?.kept == 80 + SaveBarPin.gap)
  }

  @Test("A bar taking more than half the room stays in its place")
  func tooTallStaysInPlace() {
    #expect(SaveBarPin.state(Self.place(y: 600, height: 120), room: 200, foot: 300) == nil)
  }

  @Test("No changes to save, no pin")
  func nothingToSave() {
    #expect(SaveBarPin.state(nil, room: 400, foot: 500) == nil)
  }
}
