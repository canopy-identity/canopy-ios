import SwiftUI

/// The icons the form draws, as the platform's own symbols: each stands where the web form draws
/// its icon of the same name. Each is named for one fixed way round, and only the icons that
/// point along the line turn around in a right-to-left language, as the web form's
/// `DIRECTIONAL` icons do (`.hp-mirror:dir(rtl){transform:scaleX(-1)}`); the rest, marks
/// included, never mirror.
enum FormSymbol {
  /// The symbol for `icon`.
  static func name(_ icon: FormIcon) -> String {
    switch icon {
    case .mail:
      return "envelope"
    case .lock:
      return "lock"
    case .clock:
      return "clock"
    case .key:
      return "key"
    case .phone:
      return "iphone"
    case .success:
      return "checkmark.circle"
    case .user:
      return "person"
    case .copy:
      return "doc.on.doc"
    case .back:
      return "arrow.left"
    case .sso:
      return "building.2"
    case .signOut:
      return "rectangle.portrait.and.arrow.right"
    case .share:
      return "square.and.arrow.up"
    }
  }

  /// The symbol a message of `tone` opens with.
  static func name(_ tone: FormMessage.Tone) -> String {
    switch tone {
    case .error:
      return "exclamationmark.circle"
    case .success:
      return "checkmark.circle"
    case .warning:
      return "exclamationmark.triangle"
    }
  }

  /// A refused field's mark, as `.hp-field-error` draws it.
  static let fieldError = "exclamationmark.circle"
  /// A finished step's tick.
  static let tick = "checkmark"
  /// A dropdown's chevron.
  static let chevronDown = "chevron.down"
  /// The passkey button's mark.
  static let passkey = "person.badge.key"
  /// The mark of a custom provider: the sign-in arrow.
  static let signIn = "rectangle.portrait.and.arrow.right"
  /// A ticked and an empty checkbox.
  static let checked = "checkmark.square.fill"
  static let unchecked = "square"

  /// The icons that point along the line of text: the web form's `DIRECTIONAL`, less the
  /// chevron, which the phone form draws only pointing down.
  static let directional: Set<FormIcon> = [.back, .signOut]

  /// `icon` drawn `size` points square, turned around in a right-to-left language when it points
  /// along the line.
  static func image(_ icon: FormIcon, size: CGFloat) -> some View {
    image(name(icon), size: size, pointsAlongLine: directional.contains(icon))
  }

  /// The symbol `name` drawn `size` points square, turned around in a right-to-left language only
  /// when it points along the line.
  static func image(_ name: String, size: CGFloat, pointsAlongLine: Bool = false) -> some View {
    Image(systemName: name)
      .resizable()
      .scaledToFit()
      .frame(width: size, height: size)
      .modifier(GlyphDirection(pointsAlongLine: pointsAlongLine))
      .accessibilityHidden(true)
  }
}

/// Draws a glyph (an icon, a provider's mark, a logo) one fixed way round, whatever the form's
/// direction, and turns it around in a right-to-left language only when it points along the line.
struct GlyphDirection: ViewModifier {
  let pointsAlongLine: Bool

  @Environment(\.layoutDirection) private var direction

  /// Whether a glyph is drawn turned around: only one that points along the line, in a
  /// right-to-left language.
  static func turned(pointsAlongLine: Bool, in direction: LayoutDirection) -> Bool {
    pointsAlongLine && direction == .rightToLeft
  }

  func body(content: Content) -> some View {
    let turned = GlyphDirection.turned(pointsAlongLine: pointsAlongLine, in: direction)

    content
      .scaleEffect(
        x: turned ? ResolvedTheme.mirrored : ResolvedTheme.unscaled, y: ResolvedTheme.unscaled
      )
      .environment(\.layoutDirection, .leftToRight)
  }
}
