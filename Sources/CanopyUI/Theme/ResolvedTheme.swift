import Canopy
import Foundation
import SwiftUI

#if canImport(UIKit)
  import UIKit
#endif

/// A color the form draws: one the theme sent, or one the app laid over it.
enum ThemeColor: Equatable, Sendable {
  /// A color the theme sent, as parsed.
  case hex(HexColor)
  /// A color the app set in `CanopyFormAppearance`.
  case app(Color)
  /// A value the theme sent that is not a color; drawn as the platform's primary color, so
  /// nothing the form says goes unseen.
  case unreadable(String)

  /// The theme's hex as a color.
  init(_ hex: String) {
    if let parsed = HexColor(hex) {
      self = .hex(parsed)
    } else {
      self = .unreadable(hex)
    }
  }

  /// The color as SwiftUI draws it.
  var color: Color {
    switch self {
    case .hex(let hex):
      return hex.color
    case .app(let color):
      return color
    case .unreadable:
      return .primary
    }
  }
}

/// A status color's four parts, for a message drawn in it.
struct ResolvedStatus: Equatable, Sendable {
  let accent: ThemeColor
  let tint: ThemeColor
  let line: ThemeColor
  let ink: ThemeColor

  init(_ status: DirectAuthThemeStatus) {
    accent = ThemeColor(status.accent)
    tint = ThemeColor(status.tint)
    line = ThemeColor(status.line)
    ink = ThemeColor(status.ink)
  }
}

/// Every color of the look in effect, with the app's colors laid over the theme's.
struct ResolvedColors: Equatable, Sendable {
  var background: ThemeColor
  var footer: ThemeColor
  var surface: ThemeColor
  var surface2: ThemeColor
  var surface3: ThemeColor
  var fieldBackground: ThemeColor
  var text: ThemeColor
  var textSecondary: ThemeColor
  var textMuted: ThemeColor
  var line: ThemeColor
  var fieldBorder: ThemeColor
  var button: ThemeColor
  var buttonText: ThemeColor
  var buttonPressed: ThemeColor
  var link: ThemeColor
  var focus: ThemeColor
  var tint: ThemeColor
  var tintStrong: ThemeColor
  var error: ThemeColor
  var dangerButton: ThemeColor
  var dangerButtonText: ThemeColor
  var red: ResolvedStatus
  var green: ResolvedStatus
  var amber: ResolvedStatus

  init(_ colors: DirectAuthThemeColors) {
    background = ThemeColor(colors.background)
    footer = ThemeColor(colors.footer)
    surface = ThemeColor(colors.surface)
    surface2 = ThemeColor(colors.surface2)
    surface3 = ThemeColor(colors.surface3)
    fieldBackground = ThemeColor(colors.fieldBackground)
    text = ThemeColor(colors.text)
    textSecondary = ThemeColor(colors.textSecondary)
    textMuted = ThemeColor(colors.textMuted)
    line = ThemeColor(colors.line)
    fieldBorder = ThemeColor(colors.fieldBorder)
    button = ThemeColor(colors.button)
    buttonText = ThemeColor(colors.buttonText)
    buttonPressed = ThemeColor(colors.buttonHover)
    link = ThemeColor(colors.link)
    focus = ThemeColor(colors.focus)
    tint = ThemeColor(colors.tint)
    tintStrong = ThemeColor(colors.tintStrong)
    error = ThemeColor(colors.error)
    dangerButton = ThemeColor(colors.dangerButton)
    dangerButtonText = ThemeColor(colors.dangerButtonText)
    red = ResolvedStatus(colors.status.red)
    green = ResolvedStatus(colors.status.green)
    amber = ResolvedStatus(colors.status.amber)
  }
}

/// The corner radii, in points.
struct ResolvedRadius: Equatable, Sendable {
  /// Fields, buttons, messages, tabs and the setup key's box.
  var control: CGFloat
  /// The card.
  var card: CGFloat
  /// Panels on the card: method rows, the recovery codes.
  var panel: CGFloat
  /// The icon tile above an outcome's heading.
  var mark: CGFloat
  /// An icon logo and the icon tiles in method rows.
  var icon: CGFloat
}

/// One layer of the card's shadow, as SwiftUI takes it.
struct ResolvedShadow: Equatable, Sendable {
  /// The layer's color at its opacity.
  let color: ThemeColor
  /// The blur radius: half the CSS blur the theme sends.
  let radius: CGFloat
  let x: CGFloat
  let y: CGFloat
  /// How far the layer grows (or, negative, shrinks) before it blurs.
  let spread: CGFloat

  init(_ layer: DirectAuthThemeShadowLayer) {
    color =
      HexColor(layer.color).map { .hex($0.with(opacity: layer.opacity)) }
      ?? .unreadable(layer.color)
    radius = CGFloat(layer.blur / 2)
    x = CGFloat(layer.x)
    y = CGFloat(layer.y)
    spread = CGFloat(layer.spread)
  }
}

/// The card and the page around it, for the width in effect.
struct ResolvedCard: Equatable, Sendable {
  /// Whether the border is drawn, in the look's `line` color. A card with none keeps the clear
  /// edge's width, so it keeps its size.
  var bordered: Bool
  /// The border on the top and sides.
  var borderWidth: CGFloat
  /// The border on the bottom edge.
  var borderBottomWidth: CGFloat
  /// The shadow's layers from the top; none for no shadow.
  var shadow: [ResolvedShadow]
  var paddingTop: CGFloat
  var paddingInline: CGFloat
  var paddingBottom: CGFloat
  /// The widest the card is drawn.
  var maxWidth: CGFloat
  /// The widest a list screen's wider card is drawn.
  var wideMaxWidth: CGFloat
  /// Space between the card and what stands above and under it.
  var columnGap: CGFloat
  /// Space above the column.
  var pagePaddingTop: CGFloat
  /// Space under the column.
  var pagePaddingBottom: CGFloat
  /// Space at each side of the column.
  var pagePaddingInline: CGFloat
}

/// A font the form sets text in: a family the app bundles, or the system font of a kind.
struct ResolvedFont: Equatable, Sendable {
  /// The family's name, or `nil` for the system font.
  let family: String?
  /// Which system font stands in where the device has no such family.
  let kind: DirectAuthThemeFont.Kind

  /// The system font's design for `kind`.
  var design: Font.Design {
    switch kind {
    case .serif:
      return .serif
    case .monospace:
      return .monospaced
    default:
      return .default
    }
  }

  /// The font at `size` points and the CSS `weight` the theme names, in the family where the
  /// device has it, else in the system font of the same kind.
  func font(size: CGFloat, weight: Int) -> Font {
    let fontWeight = ResolvedFont.weight(weight)

    if let family, ResolvedFont.isInstalled(family) {
      return Font.custom(family, size: size).weight(fontWeight)
    }

    return Font.system(size: size, weight: fontWeight, design: design)
  }

  /// A CSS weight (100 to 900, or between) as the nearest weight SwiftUI names.
  static func weight(_ css: Int) -> Font.Weight {
    let steps: [Font.Weight] = [
      .ultraLight, .thin, .light, .regular, .medium, .semibold, .bold, .heavy, .black,
    ]
    let index = Int((Double(css) / 100).rounded()) - 1

    return steps[min(max(index, 0), steps.count - 1)]
  }

  /// Whether the device can draw `family`: the app bundles it, or the system carries it.
  private static func isInstalled(_ family: String) -> Bool {
    #if canImport(UIKit)
      return UIFont.familyNames.contains(family) || UIFont(name: family, size: 12) != nil
    #else
      return false
    #endif
  }
}

/// The logo and product name above the heading.
struct ResolvedBrand: Equatable, Sendable {
  /// The theme's logo for the look in effect, or `nil` when it shows none.
  struct Logo: Equatable, Sendable {
    /// `full`: drawn alone. `icon`: a square mark with the name beside it.
    let kind: DirectAuthThemeLogo.Kind
    /// The logo's address for the look in effect.
    let url: URL?
    /// Its accessibility label, empty where the name is drawn beside it.
    let alt: String
  }

  let logo: Logo?
  /// The product name drawn beside an icon logo, or alone as a wordmark.
  let name: String?
}

/// The Environment's look turned into the values the form's views draw with: the colors of the
/// look in effect, the radii, the card for the width it is drawn at, the fonts and the measures,
/// with the app's appearance laid over them.
///
/// The compact values replace the full ones below the theme's breakpoint first, and the app's
/// values are laid on top after, so a radius the app sets holds on every width.
struct ResolvedTheme {
  /// The look in effect, which the form sets on its own views.
  let colorScheme: ColorScheme
  /// The width the form is drawn at, which the stylesheet's media queries read as the page's.
  let width: CGFloat
  /// Whether the width is under the theme's breakpoint, which draws the compact card.
  let isCompact: Bool
  let colors: ResolvedColors
  let radius: ResolvedRadius
  let card: ResolvedCard
  let headingFont: ResolvedFont
  let bodyFont: ResolvedFont
  /// The theme's brand, or `nil` when it shows neither a logo nor a name.
  let brand: ResolvedBrand?
  /// The app's logo, drawn in place of the theme's.
  let appLogo: Image?
  /// The heading's size, which the compact card draws smaller.
  let headingFontSize: CGFloat
  /// How many columns fields drawn side by side take: one where they stack.
  let fieldPairColumns: Int
  /// How many columns the recovery codes are listed in.
  let codesColumns: Int
  /// A recovery code's size.
  let codesFontSize: CGFloat
  /// A recovery code's letter spacing, in em.
  let codesLetterSpacing: CGFloat
  /// Space around the recovery codes in their panel, above and below.
  let codesPaddingBlock: CGFloat
  /// Space around the recovery codes in their panel, at each side.
  let codesPaddingInline: CGFloat
  /// Every other measure as the theme sends it: the same for every width.
  let metrics: DirectAuthThemeMetrics

  /// The look `theme` gives a form `width` points wide, shown where the system's appearance is
  /// `environmentScheme`, with `appearance` laid over it.
  init(
    theme: DirectAuthTheme,
    environmentScheme: ColorScheme,
    width: CGFloat,
    appearance: CanopyFormAppearance = CanopyFormAppearance()
  ) {
    let scheme =
      appearance.colorScheme ?? ResolvedTheme.scheme(theme.colorScheme, environmentScheme)
    let compact = ResolvedTheme.isCompact(width: width, theme: theme)
    let metrics = theme.metrics

    self.width = width
    let small = metrics.compact

    colorScheme = scheme
    isCompact = compact
    self.metrics = metrics

    var colors = ResolvedColors(scheme == .dark ? theme.dark : theme.light)

    if let buttonText = appearance.buttonText?.color(for: scheme) {
      colors.buttonText = .app(buttonText)
    }

    if let background = appearance.background?.color(for: scheme) {
      colors.background = .app(background)
    }

    if let surface = appearance.surface?.color(for: scheme) {
      colors.surface = .app(surface)
    }

    if let text = appearance.text?.color(for: scheme) {
      colors.text = .app(text)
    }

    // The shades the theme derives from its own button color are derived again from the app's,
    // on the card in use, so no state keeps the Environment's color.
    if let accent = appearance.accent?.color(for: scheme) {
      let shades = AccentShades(accent: accent, card: colors.surface)

      colors.button = .app(accent)
      colors.buttonPressed = shades.pressed
      colors.focus = .app(accent)
      colors.link = .app(accent)
      colors.tint = shades.tint
      colors.tintStrong = shades.tintStrong
    }

    self.colors = colors

    let full = metrics.card

    radius = ResolvedRadius(
      control: appearance.controlRadius ?? CGFloat(theme.radius.control),
      card: appearance.cardRadius ?? CGFloat(compact ? small.cardRadius : theme.radius.card),
      panel: CGFloat(theme.radius.panel),
      mark: CGFloat(theme.radius.mark),
      icon: CGFloat(theme.radius.icon)
    )

    card = ResolvedCard(
      bordered: compact ? true : theme.card.bordered,
      borderWidth: CGFloat(compact ? small.cardBorderWidth : theme.card.borderWidth),
      borderBottomWidth: CGFloat(compact ? small.cardBorderBottomWidth : theme.card.borderWidth),
      shadow: (compact ? small.cardShadow : theme.card.shadow).map(ResolvedShadow.init),
      paddingTop: CGFloat(compact ? small.cardPaddingTop : full.paddingTop),
      paddingInline: CGFloat(compact ? small.cardPaddingInline : full.paddingInline),
      paddingBottom: CGFloat(compact ? small.cardPaddingBottom : full.paddingBottom),
      maxWidth: CGFloat(full.maxWidth),
      wideMaxWidth: CGFloat(full.wideMaxWidth),
      columnGap: CGFloat(compact ? small.columnGap : full.columnGap),
      // The compact card runs from edge to edge with nothing above it, as the hosted pages draw
      // it: the theme names only the space under it.
      pagePaddingTop: compact ? 0 : CGFloat(full.pagePaddingBlock),
      pagePaddingBottom: CGFloat(compact ? small.pagePaddingBottom : full.pagePaddingBlock),
      pagePaddingInline: compact ? 0 : CGFloat(full.pagePaddingInline)
    )

    headingFont = ResolvedFont(
      family: appearance.headingFontFamily ?? theme.fonts.heading?.family,
      kind: theme.fonts.heading?.kind ?? .sansSerif
    )
    bodyFont = ResolvedFont(
      family: appearance.bodyFontFamily ?? theme.fonts.body?.family,
      kind: theme.fonts.body?.kind ?? .sansSerif
    )

    brand = theme.brand.map { brand in
      ResolvedBrand(
        logo: brand.logo.map { logo in
          ResolvedBrand.Logo(
            kind: logo.kind,
            url: URL(string: scheme == .dark ? logo.darkURL : logo.url),
            alt: logo.alt
          )
        },
        name: brand.name
      )
    }
    appLogo = appearance.logo

    headingFontSize = CGFloat(compact ? small.headingFontSize : metrics.heading.fontSize)
    fieldPairColumns = compact ? small.fieldPairColumns : metrics.fields.pairColumns
    codesColumns = compact ? small.codesColumns : metrics.codes.columns
    codesFontSize = CGFloat(compact ? small.codesFontSize : metrics.codes.fontSize)
    // The theme names a recovery code's letter spacing only for the compact card; the full card
    // sets none.
    codesLetterSpacing = CGFloat(compact ? small.codesLetterSpacing : 0)
    codesPaddingBlock = CGFloat(compact ? small.codesPadding : metrics.codes.paddingBlock)
    codesPaddingInline = CGFloat(compact ? small.codesPadding : metrics.codes.paddingInline)
  }

  /// Whether a form `width` points wide draws the compact card: under the theme's breakpoint.
  static func isCompact(width: CGFloat, theme: DirectAuthTheme) -> Bool {
    width < CGFloat(theme.metrics.compact.breakpoint)
  }

  /// The look the theme's color scheme wears where the system's is `environment`: its own for
  /// `light` and `dark`, the system's for `system`. A scheme this version does not know wears
  /// the light look.
  static func scheme(
    _ themeScheme: DirectAuthTheme.ColorScheme,
    _ environment: ColorScheme
  ) -> ColorScheme {
    switch themeScheme {
    case .dark:
      return .dark
    case .system:
      return environment
    default:
      return .light
    }
  }
}
