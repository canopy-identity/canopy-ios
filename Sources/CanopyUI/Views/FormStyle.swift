import SwiftUI

/// The reader's text size as a factor on the theme's sizes, so every size the form draws, and
/// every minimum height, grows with Dynamic Type as the body text does.
struct FormScale: DynamicProperty {
  @ScaledMetric(relativeTo: .body) private var factor: CGFloat = ResolvedTheme.unscaled

  /// `size` at the reader's text size.
  func callAsFunction(_ size: CGFloat) -> CGFloat {
    size * factor
  }

  /// `size`, as the theme sends it, at the reader's text size.
  func callAsFunction(_ size: Double) -> CGFloat {
    CGFloat(size) * factor
  }
}

extension ResolvedTheme {
  /// Space to add between lines of `size`-point text for the CSS `lineHeight`.
  static func lineSpacing(size: CGFloat, lineHeight: Double) -> CGFloat {
    max(.zero, size * CGFloat(lineHeight - naturalLineHeight))
  }

  /// Space between a text of `above` points and the one of `below` points under it, for the CSS
  /// `lineHeight` both have: half of each one's line spacing, which `lineSpacing` adds only
  /// between the lines of one text.
  static func lineSpacing(between above: CGFloat, and below: CGFloat, lineHeight: Double)
    -> CGFloat
  {
    (lineSpacing(size: above, lineHeight: lineHeight)
      + lineSpacing(size: below, lineHeight: lineHeight)) / 2
  }

  /// The body font at `size` (already scaled) and the CSS `weight`.
  func body(_ size: CGFloat, _ weight: Int = Weight.regular) -> Font {
    bodyFont.font(size: size, weight: weight)
  }

  /// The heading font at `size` (already scaled) and the CSS `weight`.
  func heading(_ size: CGFloat, _ weight: Int) -> Font {
    headingFont.font(size: size, weight: weight)
  }

  /// A monospaced font at `size` (already scaled), as the stylesheet sets codes
  /// (`--_hp-mono:ui-monospace`).
  func mono(_ size: CGFloat, _ weight: Int = Weight.regular) -> Font {
    Font.system(size: size, weight: ResolvedFont.weight(weight), design: .monospaced)
  }
}

extension Text {
  /// `text`'s words wrapping only between words: where a word is wider than the space, all of
  /// them are drawn smaller, down to `ResolvedTheme.Button.leastScale`, so that word stays whole,
  /// never broken as "Contin" over "ue". Words that fit are drawn as they would be without it.
  ///
  /// SwiftUI shrinks text only when its lines are limited, and then shrinks it rather than break
  /// a word; a limit of one line for each character is one no wrapping between words reaches.
  func wholeWords(_ text: String) -> some View {
    minimumScaleFactor(ResolvedTheme.Button.leastScale)
      .lineLimit(max(1, text.count))
  }

  /// Words that stay whole on one line, as a tab's label: where they are wider than the space,
  /// all of them are drawn as much smaller as they must be to fit, so they are never cut short
  /// with an ellipsis. Words that fit are drawn as they would be without it.
  func wholeLine() -> some View {
    minimumScaleFactor(ResolvedTheme.Tabs.leastScale)
      .lineLimit(1)
  }
}

extension View {
  /// Text in `font` and `color`, its lines `lineHeight` apart as CSS measures it.
  func formText(
    _ font: Font, size: CGFloat, color: ThemeColor, lineHeight: Double
  ) -> some View {
    self
      .font(font)
      .foregroundStyle(color.color)
      .lineSpacing(ResolvedTheme.lineSpacing(size: size, lineHeight: lineHeight))
  }

  /// Takes `edges`' space as a rule of `width` in `color`, as a CSS border on those sides alone.
  func formRule(_ edge: Edge, width: CGFloat, color: ThemeColor) -> some View {
    overlay(alignment: edge.alignment) {
      Rectangle()
        .fill(color.color)
        .frame(
          width: edge == .leading || edge == .trailing ? width : nil,
          height: edge == .top || edge == .bottom ? width : nil
        )
    }
  }

  /// A panel: `fill` inside a rounded edge of one hairline in `line`, as the stylesheet draws
  /// alerts, method rows, the summary and the codes.
  func formPanel(fill: ThemeColor, line: ThemeColor, radius: CGFloat) -> some View {
    background(
      RoundedRectangle(cornerRadius: radius, style: .continuous)
        .fill(fill.color)
    )
    .overlay(
      RoundedRectangle(cornerRadius: radius, style: .continuous)
        .strokeBorder(line.color, lineWidth: ResolvedTheme.hairline)
    )
  }
}

extension Edge {
  /// Where a rule on this edge stands.
  fileprivate var alignment: Alignment {
    switch self {
    case .top:
      return .top
    case .bottom:
      return .bottom
    case .leading:
      return .leading
    case .trailing:
      return .trailing
    }
  }
}
