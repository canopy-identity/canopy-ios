import SwiftUI

/// What the app may lay over the Environment's look, which the form reads from Canopy. Every value
/// is optional: one left `nil` keeps the Environment's. A color set replaces the Environment's in
/// both the light and the dark look, unless it is a pair naming one for each. The values hold on
/// every width, including the compact card a narrow screen draws.
public struct CanopySignInAppearance: Sendable {
  /// Forces the light or the dark look. `nil` follows the Environment's color scheme, and the
  /// device's appearance where the Environment follows the device.
  public var colorScheme: ColorScheme?
  /// The primary button's fill, a focused field's border and the links.
  public var accent: CanopyColorPair?
  /// The primary button's label.
  public var buttonText: CanopyColorPair?
  /// The page behind the card.
  public var background: CanopyColorPair?
  /// The card.
  public var surface: CanopyColorPair?
  /// Text on the card: headings, labels and what the person types.
  public var text: CanopyColorPair?
  /// The corner radius of fields, buttons and messages, in points.
  public var controlRadius: CGFloat?
  /// The corner radius of the card, in points.
  public var cardRadius: CGFloat?
  /// The font family headings and the product name are set in. Name a family the app bundles;
  /// one the device does not have is drawn in the system font.
  public var headingFontFamily: String?
  /// The font family everything but headings is set in. Name a family the app bundles; one the
  /// device does not have is drawn in the system font.
  public var bodyFontFamily: String?
  /// The logo above the heading, in place of the Environment's.
  public var logo: Image?

  /// An appearance laying the given values over the Environment's look. With no arguments, the
  /// form wears the Environment's look unchanged.
  public init(
    colorScheme: ColorScheme? = nil,
    accent: CanopyColorPair? = nil,
    buttonText: CanopyColorPair? = nil,
    background: CanopyColorPair? = nil,
    surface: CanopyColorPair? = nil,
    text: CanopyColorPair? = nil,
    controlRadius: CGFloat? = nil,
    cardRadius: CGFloat? = nil,
    headingFontFamily: String? = nil,
    bodyFontFamily: String? = nil,
    logo: Image? = nil
  ) {
    self.colorScheme = colorScheme
    self.accent = accent
    self.buttonText = buttonText
    self.background = background
    self.surface = surface
    self.text = text
    self.controlRadius = controlRadius
    self.cardRadius = cardRadius
    self.headingFontFamily = headingFontFamily
    self.bodyFontFamily = bodyFontFamily
    self.logo = logo
  }
}

/// A color for each look: one drawn in the light look and one in the dark.
public struct CanopyColorPair: Sendable, Equatable {
  /// The color the light look draws.
  public var light: Color
  /// The color the dark look draws.
  public var dark: Color

  /// A pair with a color of its own for each look.
  public init(light: Color, dark: Color) {
    self.light = light
    self.dark = dark
  }

  /// A pair drawing the same color in both looks.
  public init(_ both: Color) {
    self.init(light: both, dark: both)
  }

  /// The color `scheme` draws.
  func color(for scheme: ColorScheme) -> Color {
    scheme == .dark ? dark : light
  }
}
