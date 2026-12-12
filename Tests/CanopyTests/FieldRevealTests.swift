import CoreGraphics
import Testing

@testable import CanopyUI

/// What the screen scrolls to show when a field takes focus: as much of the field, its error, the
/// error banner and its button as fits above the keyboard, the field first.
@Suite("Field reveal")
struct FieldRevealTests {
  private static let margin = FieldReveal.margin
  private static let banner = CGRect(x: 0, y: 100, width: 300, height: 60)
  private static let field = CGRect(x: 0, y: 260, width: 300, height: 130)
  private static let box = CGRect(x: 0, y: 330, width: 300, height: 44)
  private static let error = CGRect(x: 0, y: 380, width: 300, height: 30)
  private static let button = CGRect(x: 0, y: 500, width: 300, height: 50)

  private static func frames(
    banner: Bool = false, error: Bool = false, button: Bool = true
  ) -> [RevealPart: CGRect] {
    var frames: [RevealPart: CGRect] = [
      .field(.password): Self.field,
      .box(.password): Self.box,
    ]

    if banner {
      frames[.banner] = Self.banner
    }

    if error {
      frames[.error(.password)] = Self.error
      frames[.field(.password)] = Self.field.union(Self.error)
    }

    if button {
      frames[.button(.signInWithPassword)] = Self.button
    }

    return frames
  }

  private static func plan(_ frames: [RevealPart: CGRect], room: CGFloat) -> FieldReveal.Plan? {
    FieldReveal.plan(
      focused: .password, frames: frames, submit: .signInWithPassword, room: room)
  }

  @Test("where all fit, the banner, the field and its button are shown, with a margin")
  func allFit() {
    let plan = Self.plan(Self.frames(banner: true), room: 600)

    #expect(plan == FieldReveal.Plan(rect: CGRect(x: 0, y: 84, width: 300, height: 482)))
  }

  @Test("the banner before the button: where not all fit, the banner stays with the field")
  func bannerBeforeButton() {
    let plan = Self.plan(Self.frames(banner: true), room: 340)

    #expect(plan?.rect == Self.banner.union(Self.field).insetBy(dx: 0, dy: -Self.margin))
  }

  @Test("a field with an error of its own shows that error, not the banner")
  func ownErrorOverBanner() {
    let plan = Self.plan(Self.frames(banner: true, error: true), room: 330)

    #expect(
      plan?.rect
        == Self.field.union(Self.error).union(Self.button).insetBy(dx: 0, dy: -Self.margin))
  }

  @Test("where the whole field and its button do not fit, its box and the button are shown")
  func boxAndButton() {
    let plan = Self.plan(Self.frames(), room: 260)

    #expect(plan?.rect == Self.box.union(Self.button).insetBy(dx: 0, dy: -Self.margin))
  }

  @Test("where the field and its button do not fit, the field alone is shown")
  func fieldAlone() {
    let plan = Self.plan(Self.frames(), room: 200)

    #expect(plan?.rect == Self.field.insetBy(dx: 0, dy: -Self.margin))
  }

  @Test("the margin goes before the choice does")
  func marginDropped() {
    let plan = Self.plan(Self.frames(button: false), room: Self.field.height + 4)

    #expect(plan == FieldReveal.Plan(rect: Self.field))
  }

  @Test("where the whole field does not fit, its box and its error are shown")
  func boxAndError() {
    let whole = Self.field.union(Self.error)
    let room = Self.error.maxY - Self.box.minY + Self.margin * 2

    #expect(room < whole.height)
    #expect(
      Self.plan(Self.frames(error: true), room: room)?.rect
        == Self.box.union(Self.error).insetBy(dx: 0, dy: -Self.margin))
  }

  @Test("where the box and its error do not fit, the box is brought to the top")
  func boxFromTop() {
    let room = Self.box.height + 4

    #expect(room < Self.box.union(Self.error).height)
    #expect(
      Self.plan(Self.frames(error: true), room: room)
        == FieldReveal.Plan(rect: Self.box, fromTop: true))
    #expect(
      Self.plan(Self.frames(error: true), room: 30)
        == FieldReveal.Plan(rect: Self.box, fromTop: true))
  }

  @Test("with no room measured or no frame for the field, there is no plan")
  func nothingToGoOn() {
    #expect(Self.plan(Self.frames(), room: 0) == nil)
    #expect(
      FieldReveal.plan(focused: .email, frames: Self.frames(), submit: nil, room: 600) == nil)
  }
}
