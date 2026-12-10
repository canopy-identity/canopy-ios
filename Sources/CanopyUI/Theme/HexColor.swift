import Foundation
import SwiftUI

/// A color in sRGB, read from the hex the theme sends: `#rrggbb`, and `#rgb` and `#rrggbbaa`
/// where a value is written short or with its opacity. Each component is from 0 to 1.
struct HexColor: Equatable, Hashable, Sendable {
  let red: Double
  let green: Double
  let blue: Double
  let opacity: Double

  init(red: Double, green: Double, blue: Double, opacity: Double = 1) {
    self.red = red
    self.green = green
    self.blue = blue
    self.opacity = opacity
  }

  /// The color `hex` names, or `nil` when it is not `#` and then three, six or eight hex digits.
  init?(_ hex: String) {
    let trimmed = hex.trimmingCharacters(in: .whitespaces)

    guard trimmed.hasPrefix("#") else {
      return nil
    }

    var digits = String(trimmed.dropFirst())

    guard digits.allSatisfy(\.isHexDigit), [3, 6, 8].contains(digits.count) else {
      return nil
    }

    if digits.count == 3 {
      digits = digits.map { "\($0)\($0)" }.joined()
    }

    guard let value = UInt64(digits, radix: 16) else {
      return nil
    }

    let hasOpacity = digits.count == 8
    let rgb = hasOpacity ? value >> 8 : value

    self.red = Double((rgb >> 16) & 0xFF) / 255
    self.green = Double((rgb >> 8) & 0xFF) / 255
    self.blue = Double(rgb & 0xFF) / 255
    self.opacity = hasOpacity ? Double(value & 0xFF) / 255 : 1
  }

  /// The same color at `opacity`, as a shadow layer draws its color.
  func with(opacity: Double) -> HexColor {
    HexColor(red: red, green: green, blue: blue, opacity: opacity)
  }
}

extension HexColor {
  /// The color as SwiftUI draws it, in sRGB.
  var color: Color {
    Color(.sRGB, red: red, green: green, blue: blue, opacity: opacity)
  }
}
