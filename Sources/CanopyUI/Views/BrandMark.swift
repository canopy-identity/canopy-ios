import SwiftUI

/// The logo or product name above the heading, as `.hp-brand` draws it: the app's own logo when it
/// set one; else the theme's full logo alone, or its icon logo with the name beside it; else the
/// name alone as a wordmark. Nothing when there is neither.
struct BrandMark: View {
  let theme: ResolvedTheme

  private var scale = FormScale()

  init(theme: ResolvedTheme) {
    self.theme = theme
  }

  /// Whether there is anything to draw, so the space under it is kept only then.
  static func shows(_ theme: ResolvedTheme) -> Bool {
    theme.appLogo != nil || theme.brand?.logo != nil || theme.brand?.name != nil
  }

  var body: some View {
    let metrics = theme.metrics.brand

    if let logo = theme.appLogo {
      logo
        .resizable()
        .scaledToFit()
        .modifier(GlyphDirection(pointsAlongLine: false))
        .frame(maxWidth: metrics.logoMaxWidth, maxHeight: scale(metrics.logoMaxHeight))
    } else if let brand = theme.brand {
      if let logo = brand.logo, logo.kind == .full {
        remote(logo)
          .frame(maxWidth: metrics.logoMaxWidth, maxHeight: scale(metrics.logoMaxHeight))
      } else if let logo = brand.logo {
        HStack(spacing: metrics.iconGap) {
          remote(logo)
            .frame(width: scale(metrics.iconSize), height: scale(metrics.iconSize))
            .clipShape(RoundedRectangle(cornerRadius: theme.radius.icon, style: .continuous))

          if let name = brand.name {
            wordmark(name)
          }
        }
      } else if let name = brand.name {
        wordmark(name)
      }
    }
  }

  private func remote(_ logo: ResolvedBrand.Logo) -> some View {
    AsyncImage(url: logo.url) { image in
      image
        .resizable()
        .scaledToFit()
    } placeholder: {
      Color.clear
    }
    .modifier(GlyphDirection(pointsAlongLine: false))
    .accessibilityLabel(logo.alt)
    .accessibilityHidden(logo.alt.isEmpty)
  }

  private func wordmark(_ name: String) -> some View {
    let metrics = theme.metrics.brand
    let size = scale(metrics.wordmarkFontSize)

    return Text(name)
      .font(theme.heading(size, metrics.wordmarkFontWeight))
      .tracking(size * CGFloat(metrics.wordmarkLetterSpacing))
      .foregroundStyle(theme.colors.text.color)
      .multilineTextAlignment(.center)
      .accessibilityAddTraits(.isHeader)
  }
}
