import Canopy
import SwiftUI
import Testing

@testable import CanopyUI

/// The form reads the theme's colors as hex.
@Suite("Hex colors")
struct HexColorTests {
  @Test("#rrggbb reads each component from 0 to 1, fully opaque")
  func sixDigits() throws {
    let color = try #require(HexColor("#0066cc"))

    #expect(color == HexColor(red: 0, green: 0x66 / 255.0, blue: 0xCC / 255.0, opacity: 1))
    #expect(HexColor("#FFFFFF") == HexColor(red: 1, green: 1, blue: 1))
  }

  @Test("#rgb doubles each digit")
  func threeDigits() {
    #expect(HexColor("#f0a") == HexColor("#ff00aa"))
  }

  @Test("#rrggbbaa reads its last pair as the opacity")
  func eightDigits() {
    #expect(HexColor("#00000080") == HexColor(red: 0, green: 0, blue: 0, opacity: 0x80 / 255.0))
  }

  @Test("anything else is not a color")
  func invalid() {
    for value in [
      "", "#", "0066cc", "#06c0", "#0066c", "#0066ccf", "#00gg00", "red", "#0066cc00ff",
    ] {
      #expect(HexColor(value) == nil, "\(value)")
    }
  }
}

/// The theme the API answers, turned into the values the views draw with, for the look and the
/// width in effect and with the app's appearance laid over it.
@Suite("Resolved theme")
struct ResolvedThemeTests {
  private static let wide: CGFloat = 768
  private static let phone: CGFloat = 390

  private static func theme(scheme: String) throws -> DirectAuthTheme {
    try FormFixtures.theme { $0["color_scheme"] = scheme }
  }

  @Test("a light theme wears the light look, whatever the device's appearance")
  func light() throws {
    let resolved = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .dark, width: Self.wide)

    #expect(resolved.colorScheme == .light)
    #expect(resolved.colors.background == ThemeColor("#f4f4f5"))
    #expect(resolved.colors.surface == ThemeColor("#ffffff"))
    #expect(resolved.colors.text == ThemeColor("#18181b"))
    #expect(resolved.colors.button == ThemeColor("#0066cc"))
    #expect(resolved.colors.buttonPressed == ThemeColor("#297ed4"))
    #expect(resolved.colors.red.tint == ThemeColor("#fef3f2"))
  }

  @Test("a dark theme wears the dark look, whatever the device's appearance")
  func dark() throws {
    let resolved = ResolvedTheme(
      theme: try Self.theme(scheme: "dark"), environmentScheme: .light, width: Self.wide)

    #expect(resolved.colorScheme == .dark)
    #expect(resolved.colors.background == ThemeColor("#09090b"))
    #expect(resolved.colors.link == ThemeColor("#3385d6"))
    #expect(resolved.colors.green.accent == ThemeColor("#4fc48f"))
  }

  @Test("a system theme follows the device's appearance")
  func system() throws {
    let theme = try Self.theme(scheme: "system")
    let light = ResolvedTheme(theme: theme, environmentScheme: .light, width: Self.wide)
    let dark = ResolvedTheme(theme: theme, environmentScheme: .dark, width: Self.wide)

    #expect(light.colorScheme == .light)
    #expect(light.colors.surface == ThemeColor("#ffffff"))
    #expect(dark.colorScheme == .dark)
    #expect(dark.colors.surface == ThemeColor("#18181b"))
  }

  @Test("a color scheme this version does not know wears the light look")
  func unknownScheme() throws {
    let resolved = ResolvedTheme(
      theme: try Self.theme(scheme: "sepia"), environmentScheme: .dark, width: Self.wide)

    #expect(resolved.colorScheme == .light)
  }

  @Test("at and above the breakpoint the card is the theme's own")
  func fullCard() throws {
    let resolved = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .light, width: 480)

    #expect(!resolved.isCompact)
    #expect(resolved.radius.card == 14)
    #expect(resolved.card.bordered)
    #expect(resolved.card.borderWidth == 1)
    #expect(resolved.card.borderBottomWidth == 1)
    #expect(resolved.card.shadow.map(\.radius) == [1, 14])
    #expect(resolved.card.shadow.map(\.spread) == [0, -14])
    #expect(
      resolved.card.shadow.first?.color == .hex(HexColor(red: 0, green: 0, blue: 0, opacity: 0.04)))
    #expect(resolved.card.paddingTop == 36)
    #expect(resolved.card.paddingInline == 32)
    #expect(resolved.card.maxWidth == 400)
    #expect(resolved.headingFontSize == 24)
    #expect(resolved.fieldPairColumns == 2)
    #expect(resolved.codesColumns == 2)
    #expect(resolved.codesFontSize == 13)
  }

  @Test("below the breakpoint the compact values replace the ones they name")
  func compactCard() throws {
    let resolved = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .light, width: Self.phone)

    #expect(resolved.isCompact)
    #expect(resolved.radius.card == 0)
    #expect(resolved.radius.control == 8)
    #expect(resolved.card.shadow.isEmpty)
    #expect(resolved.card.borderWidth == 0)
    #expect(resolved.card.borderBottomWidth == 1)
    #expect(resolved.card.paddingTop == 32)
    #expect(resolved.card.paddingInline == 20)
    #expect(resolved.card.paddingBottom == 28)
    #expect(resolved.card.columnGap == 24)
    #expect(resolved.card.pagePaddingBottom == 28)
    #expect(resolved.headingFontSize == 22)
    #expect(resolved.fieldPairColumns == 1)
    #expect(resolved.codesColumns == 1)
    #expect(resolved.codesFontSize == 14.5)
    #expect(resolved.codesPaddingBlock == 16)
  }

  @Test("each color the app sets replaces the theme's, the accent for button, focus and link")
  func colorOverrides() throws {
    let appearance = CanopyFormAppearance(
      accent: CanopyColorPair(.purple),
      buttonText: CanopyColorPair(.black),
      background: CanopyColorPair(.gray),
      surface: CanopyColorPair(.white),
      text: CanopyColorPair(.brown)
    )
    let resolved = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .light, width: Self.wide,
      appearance: appearance)

    #expect(resolved.colors.button == .app(.purple))
    #expect(resolved.colors.focus == .app(.purple))
    #expect(resolved.colors.link == .app(.purple))
    #expect(resolved.colors.buttonText == .app(.black))
    #expect(resolved.colors.background == .app(.gray))
    #expect(resolved.colors.surface == .app(.white))
    #expect(resolved.colors.text == .app(.brown))
    #expect(resolved.colors.line == ThemeColor("#e4e4e7"))
  }

  @Test("a dark accent is pressed lightened toward white, as the palette derives the hover")
  func accentPressedDark() throws {
    let teal = try #require(HexColor("#0f766e"))
    let resolved = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .light, width: Self.wide,
      appearance: CanopyFormAppearance(accent: CanopyColorPair(teal.color)))

    // `brandPalette("#0f766e")` gives the hover `#358c85`, where the theme's own is `#297ed4`.
    #expect(resolved.colors.buttonPressed == ThemeColor("#358c85"))
  }

  @Test("a light accent is pressed darkened toward black")
  func accentPressedLight() throws {
    let mint = try #require(HexColor("#5eead4"))
    let resolved = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .light, width: Self.wide,
      appearance: CanopyFormAppearance(accent: CanopyColorPair(mint.color)))

    #expect(resolved.colors.buttonPressed == ThemeColor("#53cebb"))
  }

  @Test("the selected tints follow the accent on the card in use")
  func accentTints() throws {
    let teal = try #require(HexColor("#0f766e"))
    let cream = try #require(HexColor("#fef3c7"))
    let onTheme = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .light, width: Self.wide,
      appearance: CanopyFormAppearance(accent: CanopyColorPair(teal.color)))
    let onApp = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .light, width: Self.wide,
      appearance: CanopyFormAppearance(
        accent: CanopyColorPair(teal.color), surface: CanopyColorPair(cream.color)))

    // The palette's tints of `#0f766e` on the theme's white card, and on the app's cream one.
    #expect(onTheme.colors.tint == ThemeColor("#eef5f5"))
    #expect(onTheme.colors.tintStrong == ThemeColor("#cfe4e2"))
    #expect(onApp.colors.tint == ThemeColor("#edeac1"))
  }

  @Test("with no accent every state is the theme's")
  func noAccentShades() throws {
    let resolved = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .light, width: Self.wide)
    let light = try FormFixtures.theme().light

    #expect(resolved.colors.buttonPressed == ThemeColor(light.buttonHover))
    #expect(resolved.colors.tint == ThemeColor(light.tint))
    #expect(resolved.colors.tintStrong == ThemeColor(light.tintStrong))
  }

  @Test("a color pair draws its own color in each look")
  func colorPair() throws {
    let appearance = CanopyFormAppearance(accent: CanopyColorPair(light: .blue, dark: .orange))
    let theme = try Self.theme(scheme: "system")
    let light = ResolvedTheme(
      theme: theme, environmentScheme: .light, width: Self.wide, appearance: appearance)
    let dark = ResolvedTheme(
      theme: theme, environmentScheme: .dark, width: Self.wide, appearance: appearance)

    #expect(light.colors.button == .app(.blue))
    #expect(dark.colors.button == .app(.orange))
  }

  @Test("the app's color scheme replaces the theme's")
  func schemeOverride() throws {
    let resolved = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .light, width: Self.wide,
      appearance: CanopyFormAppearance(colorScheme: .dark))

    #expect(resolved.colorScheme == .dark)
    #expect(resolved.colors.background == ThemeColor("#09090b"))
  }

  @Test("the app's radii, fonts and logo replace the theme's")
  func otherOverrides() throws {
    let appearance = CanopyFormAppearance(
      controlRadius: 4, cardRadius: 20, headingFontFamily: "Brand Serif",
      bodyFontFamily: "Brand Sans", logo: Image(systemName: "leaf"))
    let resolved = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .light, width: Self.wide,
      appearance: appearance)

    #expect(resolved.radius.control == 4)
    #expect(resolved.radius.card == 20)
    #expect(resolved.radius.panel == 10)
    #expect(resolved.headingFont.family == "Brand Serif")
    #expect(resolved.bodyFont.family == "Brand Sans")
    #expect(resolved.appLogo != nil)
  }

  @Test("the app's values hold on the compact card")
  func overridesHoldOnCompact() throws {
    let appearance = CanopyFormAppearance(
      accent: CanopyColorPair(.purple), controlRadius: 4, cardRadius: 20)
    let resolved = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .light, width: Self.phone,
      appearance: appearance)

    #expect(resolved.isCompact)
    #expect(resolved.radius.card == 20)
    #expect(resolved.radius.control == 4)
    #expect(resolved.colors.button == .app(.purple))
    #expect(resolved.card.shadow.isEmpty)
  }

  @Test("the theme's fonts, and its logo for the look in effect")
  func brandAndFonts() throws {
    let theme = try FormFixtures.theme {
      $0["color_scheme"] = "system"
      $0["fonts"] = [
        "heading": ["family": "Fraunces", "kind": "serif"],
        "body": ["family": "Inter", "kind": "sans-serif"],
      ]
      $0["brand"] = [
        "logo": [
          "kind": "icon", "url": "https://cdn.example.test/light.png",
          "dark_url": "https://cdn.example.test/dark.png", "alt": "",
        ],
        "name": "Acme",
      ]
    }
    let light = ResolvedTheme(theme: theme, environmentScheme: .light, width: Self.wide)
    let dark = ResolvedTheme(theme: theme, environmentScheme: .dark, width: Self.wide)

    #expect(light.headingFont == ResolvedFont(family: "Fraunces", kind: .serif))
    #expect(light.headingFont.design == .serif)
    #expect(light.bodyFont == ResolvedFont(family: "Inter", kind: .sansSerif))
    #expect(light.brand?.name == "Acme")
    #expect(light.brand?.logo?.kind == .icon)
    #expect(light.brand?.logo?.url == URL(string: "https://cdn.example.test/light.png"))
    #expect(dark.brand?.logo?.url == URL(string: "https://cdn.example.test/dark.png"))
  }

  @Test("with no fonts set, the system font stands in")
  func systemFonts() throws {
    let resolved = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .light, width: Self.wide)

    #expect(resolved.headingFont == ResolvedFont(family: nil, kind: .sansSerif))
    #expect(resolved.bodyFont.design == .default)
    #expect(resolved.brand == nil)
    #expect(ResolvedFont.weight(650) == .bold)
    #expect(ResolvedFont.weight(600) == .semibold)
    #expect(ResolvedFont.weight(400) == .regular)
  }
}
