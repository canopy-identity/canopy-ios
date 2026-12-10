import SwiftUI

/// The links and the mark under the card, as `.hp-footer` lays them out: one row, centred, that
/// wraps onto more rows when it does not fit, in the footer's size and color. A link opens outside
/// the form, in the browser or in Mail, and the form is as it was when the person comes back.
struct FormFooterView: View {
  let theme: ResolvedTheme
  let footer: FormFooter

  private var scale = FormScale()
  /// Each item's own width, read from a copy laid out at its natural size.
  @State private var widths: [Int: CGFloat] = [:]
  /// The width the row has to fill.
  @State private var available: CGFloat?

  init(theme: ResolvedTheme, footer: FormFooter) {
    self.theme = theme
    self.footer = footer
  }

  var body: some View {
    let metrics = theme.metrics.footer
    let items = Array(footer.items.enumerated())
    let rows = FooterRows.rows(
      widths: items.map { widths[$0.offset] }, available: available,
      gap: CGFloat(metrics.columnGap))

    VStack(spacing: CGFloat(metrics.rowGap)) {
      ForEach(rows, id: \.lowerBound) { row in
        HStack(spacing: CGFloat(metrics.columnGap)) {
          ForEach(items[row], id: \.offset) { _, item in
            itemView(item)
          }
        }
      }
    }
    .frame(maxWidth: .infinity)
    .background(
      GeometryReader { proxy in
        Color.clear.preference(key: FooterSpace.self, value: proxy.size.width)
      }
    )
    // Each item measured at its natural width, unseen, so the rows are worked out as the web's
    // wrapping row works them out.
    .background(
      HStack(spacing: .zero) {
        ForEach(items, id: \.offset) { index, item in
          itemView(item)
            .fixedSize()
            .background(
              GeometryReader { proxy in
                Color.clear.preference(
                  key: FooterWidths.self, value: [index: proxy.size.width])
              })
        }
      }
      .fixedSize()
      .opacity(.zero)
      .allowsHitTesting(false)
      .accessibilityHidden(true)
    )
    .onPreferenceChange(FooterSpace.self) { available = $0 }
    .onPreferenceChange(FooterWidths.self) { widths = $0 }
  }

  @ViewBuilder private func itemView(_ item: FormFooter.Item) -> some View {
    let metrics = theme.metrics.footer

    switch item {
    case .link(let link):
      FooterLinkView(theme: theme, link: link, size: scale(metrics.fontSize))
    case .attribution(let label):
      AttributionMarkView(
        size: scale(metrics.attributionSize), color: theme.colors.footer, label: label)
    }
  }
}

/// How the footer's items fall into rows, as a centred `flex-wrap:wrap` row places them: each row
/// takes items in order while they fit with the gap between them, and an item wider than the row
/// stands on a row of its own.
enum FooterRows {
  /// The rows, as ranges of the items' positions. Before the widths are known, one row.
  static func rows(widths: [CGFloat?], available: CGFloat?, gap: CGFloat) -> [Range<Int>] {
    guard !widths.isEmpty else {
      return []
    }

    let known = widths.compactMap { $0 }

    guard let available, known.count == widths.count else {
      return [widths.indices]
    }

    var rows: [Range<Int>] = []
    var start = known.startIndex
    var used: CGFloat = .zero

    for (index, width) in known.enumerated() {
      if index > start && used + gap + width > available {
        rows.append(start..<index)
        start = index
        used = width
      } else {
        used = index > start ? used + gap + width : width
      }
    }

    rows.append(start..<known.endIndex)

    return rows
  }
}

/// A link under the card (`.hp-footer a`): underlined words in the footer color, a line as tall as
/// the body's.
private struct FooterLinkView: View {
  let theme: ResolvedTheme
  let link: FormFooter.Link
  let size: CGFloat

  var body: some View {
    let lineHeight = theme.metrics.text.lineHeight

    Link(destination: link.url) {
      Text(link.label)
        .underline()
        .formText(theme.body(size), size: size, color: theme.colors.footer, lineHeight: lineHeight)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        // The rest of the CSS line box, half above the words and half under them.
        .padding(.vertical, ResolvedTheme.lineSpacing(size: size, lineHeight: lineHeight) / 2)
    }
    .accessibilityLabel(link.label)
  }
}

/// The attribution mark (`.hp-attribution`), drawn from the web form's `canopy` icon in the footer
/// color: one image to a screen reader, named by `authHosted.shell.attribution`.
struct AttributionMarkView: View {
  let size: CGFloat
  let color: ThemeColor
  let label: String

  /// The icon's circles: `cx`, `cy`, `r` and whether it is a leaf (`opacity=".85"`).
  static let circles: [(x: CGFloat, y: CGFloat, radius: CGFloat, leaf: Bool)] = [
    (14, 8.5, 2.6, false),
    (8.5, 19, 2.2, true),
    (19.5, 19, 2.2, true),
  ]
  /// The icon's branches, its path's `d`.
  static let branches = "M14 11v3M14 14H8.5v2.6M14 14h5.5v2.6"

  var body: some View {
    let attribution = ResolvedTheme.Attribution.self
    let width = size / attribution.viewBox * attribution.branchWidth

    ZStack {
      ForEach(Array(AttributionMarkView.circles.enumerated()), id: \.offset) { _, circle in
        MarkCircle(x: circle.x, y: circle.y, radius: circle.radius, viewBox: attribution.viewBox)
          .fill(color.color)
          .opacity(circle.leaf ? attribution.leafOpacity : ResolvedTheme.opaque)
      }

      SVGPath(data: AttributionMarkView.branches, viewBox: attribution.viewBox)
        .stroke(
          color.color, style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
        )
        .opacity(attribution.branchOpacity)
    }
    .frame(width: size, height: size)
    .modifier(GlyphDirection(pointsAlongLine: false))
    .accessibilityElement()
    .accessibilityLabel(label)
    .accessibilityAddTraits(.isImage)
  }
}

/// A circle of an icon, in the icon's own coordinates.
private struct MarkCircle: Shape {
  let x: CGFloat
  let y: CGFloat
  let radius: CGFloat
  let viewBox: CGFloat

  func path(in rect: CGRect) -> Path {
    let scale = min(rect.width, rect.height) / viewBox

    return Path(
      ellipseIn: CGRect(
        x: rect.minX + (x - radius) * scale, y: rect.minY + (y - radius) * scale,
        width: radius * 2 * scale, height: radius * 2 * scale))
  }
}

/// The width the footer's row has to fill.
private struct FooterSpace: PreferenceKey {
  static let defaultValue: CGFloat? = nil

  static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
    value = nextValue() ?? value
  }
}

/// Each footer item's natural width, by its position.
private struct FooterWidths: PreferenceKey {
  static let defaultValue: [Int: CGFloat] = [:]

  static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) {
    value.merge(nextValue()) { _, next in next }
  }
}
