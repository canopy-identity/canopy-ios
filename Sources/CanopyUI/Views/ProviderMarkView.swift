import SwiftUI

/// The mark on a passkey or provider button (`.hp-button__mark`): the provider's own mark from the
/// web form's path data, the passkey symbol, or the sign-in arrow for a custom provider. A
/// provider's mark never mirrors in a right-to-left language.
struct ProviderMarkView: View {
  let mark: ProviderMark
  let size: CGFloat
  /// The color a mark drawn in the text's color takes (`currentColor`).
  let color: ThemeColor

  var body: some View {
    Group {
      if let data = ProviderMarkData.of(mark) {
        ZStack {
          ForEach(Array(data.layers.enumerated()), id: \.offset) { _, layer in
            SVGPath(data: layer.data, viewBox: CGFloat(data.viewBox))
              .fill((layer.fill.map(ThemeColor.init) ?? color).color)
          }
        }
        .frame(width: size, height: size)
        .modifier(GlyphDirection(pointsAlongLine: false))
        .accessibilityHidden(true)
      } else {
        // The sign-in arrow points along the line, as the web form's `oidc` mark does.
        FormSymbol.image(
          mark == .passkey ? FormSymbol.passkey : FormSymbol.signIn, size: size,
          pointsAlongLine: mark != .passkey
        )
        .foregroundStyle(color.color)
      }
    }
  }
}
