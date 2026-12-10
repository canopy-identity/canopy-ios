import Foundation
import SwiftUI

#if canImport(UIKit)
  import UIKit
#elseif canImport(AppKit)
  import AppKit
#endif

/// The shades the hosted pages' palette derives from a button color, as Canopy derives the
/// Environment's own (`brandPalette`), for an accent the app sets: each channel mixed in sRGB and
/// rounded to a whole step, as the palette's hex mixing does.
struct AccentShades: Equatable {
  /// The pressed fill (the theme's hover): a dark color lightened 16% toward white, any other
  /// darkened 12% toward black.
  let pressed: ThemeColor
  /// Hover and selected backgrounds: the accent 93% of the way to the card.
  let tint: ThemeColor
  /// Tinted borders: the accent 80% of the way to the card.
  let tintStrong: ThemeColor

  private static let darkLuminance = 0.18
  private static let lighten = 0.16
  private static let darken = 0.12
  private static let tintAmount = 0.93
  private static let tintStrongAmount = 0.8

  private static let white = HexColor(red: 1, green: 1, blue: 1)
  private static let black = HexColor(red: 0, green: 0, blue: 0)

  init(accent: Color, card: ThemeColor) {
    guard let color = HexColor(resolving: accent), let surface = card.srgb else {
      // A color whose channels cannot be read: pressed as itself, and the tints drawn as the
      // accent at the opacity that, over the card, gives the same mix.
      pressed = .app(accent)
      tint = .app(accent.opacity(1 - Self.tintAmount))
      tintStrong = .app(accent.opacity(1 - Self.tintStrongAmount))
      return
    }

    pressed = .hex(
      color.luminance < Self.darkLuminance
        ? color.mixed(toward: Self.white, Self.lighten)
        : color.mixed(toward: Self.black, Self.darken))
    tint = .hex(color.mixed(toward: surface, Self.tintAmount))
    tintStrong = .hex(color.mixed(toward: surface, Self.tintStrongAmount))
  }
}

extension ThemeColor {
  /// The color's sRGB channels, where they can be read.
  var srgb: HexColor? {
    switch self {
    case .hex(let hex):
      return hex
    case .app(let color):
      return HexColor(resolving: color)
    case .unreadable:
      return nil
    }
  }
}

extension HexColor {
  /// The sRGB channels of a color the app set, as the platform resolves it now.
  init?(resolving color: Color) {
    #if canImport(UIKit)
      var red: CGFloat = 0
      var green: CGFloat = 0
      var blue: CGFloat = 0
      var opacity: CGFloat = 0

      guard UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &opacity) else {
        return nil
      }

      self.init(
        red: Double(red), green: Double(green), blue: Double(blue), opacity: Double(opacity))
    #elseif canImport(AppKit)
      guard let srgb = NSColor(color).usingColorSpace(.sRGB) else {
        return nil
      }

      self.init(
        red: Double(srgb.redComponent), green: Double(srgb.greenComponent),
        blue: Double(srgb.blueComponent), opacity: Double(srgb.alphaComponent))
    #else
      return nil
    #endif
  }

  /// This color moved `amount` (0 to 1) of the way toward `other`, opaque, each channel rounded
  /// to a whole step of 255.
  func mixed(toward other: HexColor, _ amount: Double) -> HexColor {
    let channel = { (from: Double, to: Double) -> Double in
      let step = (from * 255 + (to * 255 - from * 255) * amount).rounded()

      return min(max(step, 0), 255) / 255
    }

    return HexColor(
      red: channel(red, other.red), green: channel(green, other.green),
      blue: channel(blue, other.blue))
  }

  /// WCAG relative luminance, from 0 to 1.
  var luminance: Double {
    let linear = { (channel: Double) -> Double in
      let value = (min(max(channel, 0), 1) * 255).rounded() / 255

      return value <= 0.039_28 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
  }
}
