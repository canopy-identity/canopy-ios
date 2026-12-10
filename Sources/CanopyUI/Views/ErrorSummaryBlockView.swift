import SwiftUI

/// The list of a form's refused fields above it, as the web form's `errorSummary` draws it: an
/// error message titled with the count, each refusal a link that moves to its field.
struct ErrorSummaryBlockView: View {
  let theme: ResolvedTheme
  let block: ErrorSummaryBlock
  let perform: (FormAction) -> Void

  private var scale = FormScale()

  init(theme: ResolvedTheme, block: ErrorSummaryBlock, perform: @escaping (FormAction) -> Void) {
    self.theme = theme
    self.block = block
    self.perform = perform
  }

  var body: some View {
    let alerts = theme.metrics.alerts
    let size = scale(alerts.fontSize)

    AlertPanel(theme: theme, tone: .error) {
      VStack(alignment: .leading, spacing: .zero) {
        AlertWords(
          theme: theme, text: block.title, weight: alerts.titleFontWeight, wholeWords: true
        )
        .accessibilityAddTraits(.isHeader)

        VStack(alignment: .leading, spacing: ResolvedTheme.Alert.itemGap) {
          ForEach(Array(block.items.enumerated()), id: \.offset) { _, item in
            HStack(alignment: .firstTextBaseline, spacing: .zero) {
              // The list's marker, in the indent (`.hp-errors ul`).
              Text(ErrorSummaryBlockView.marker)
                .font(theme.body(size))
                .frame(width: ResolvedTheme.Alert.listIndent, alignment: .leading)
                .accessibilityHidden(true)

              link(item, size: size)
            }
          }
        }
        .padding(.top, ResolvedTheme.Alert.listGap)
      }
    }
  }

  /// The marker a list item stands after.
  static let marker = "\u{2022}"

  private func link(_ item: ErrorSummaryBlock.Item, size: CGFloat) -> some View {
    let alerts = theme.metrics.alerts

    return Button {
      perform(.focus(item.field))
    } label: {
      Text(item.text)
        .font(theme.body(size, ResolvedTheme.Weight.semibold))
        .underline()
        .lineSpacing(
          ResolvedTheme.lineSpacing(size: size, lineHeight: alerts.lineHeight)
        )
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
    .buttonStyle(.plain)
  }
}
