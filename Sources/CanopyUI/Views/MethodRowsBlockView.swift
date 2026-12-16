import SwiftUI

/// The ways to answer a challenge, one row each, as `.hp-methods` lists them: an icon tile, the
/// way's name and a line about it, the chosen one ringed in the link color. A screen reader hears
/// the list's name, then each row as a button that is selected when chosen.
struct MethodRowsBlockView: View {
  let theme: ResolvedTheme
  let block: MethodRowsBlock
  let perform: (FormAction) -> Void

  var body: some View {
    VStack(spacing: CGFloat(theme.metrics.methodRows.gap)) {
      ForEach(Array(block.rows.enumerated()), id: \.offset) { _, row in
        MethodRowView(theme: theme, row: row, perform: perform)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(block.accessibilityLabel)
  }
}

/// One way to answer a challenge (`.hp-method`).
private struct MethodRowView: View {
  let theme: ResolvedTheme
  let row: MethodRow
  let perform: (FormAction) -> Void

  private var scale = FormScale()

  init(theme: ResolvedTheme, row: MethodRow, perform: @escaping (FormAction) -> Void) {
    self.theme = theme
    self.row = row
    self.perform = perform
  }

  var body: some View {
    let rows = theme.metrics.methodRows
    let title = scale(rows.titleFontSize)
    let detail = scale(rows.detailFontSize)
    let lineHeight = theme.metrics.text.lineHeight

    Button {
      perform(row.action)
    } label: {
      HStack(spacing: CGFloat(rows.contentGap)) {
        tile

        VStack(
          alignment: .leading,
          spacing: ResolvedTheme.Method.detailGap
            + ResolvedTheme.lineSpacing(between: title, and: detail, lineHeight: lineHeight)
        ) {
          Text(row.title)
            .wholeWords(row.title)
            .formText(
              theme.body(title, rows.titleFontWeight), size: title, color: theme.colors.text,
              lineHeight: lineHeight)
          Text(row.detail)
            .wholeWords(row.detail)
            .formText(
              theme.body(detail), size: detail, color: theme.colors.textMuted,
              lineHeight: lineHeight)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .padding(.vertical, CGFloat(rows.paddingBlock))
      .padding(.horizontal, CGFloat(rows.paddingInline))
      .frame(minHeight: scale(rows.minHeight))
      .contentShape(Rectangle())
    }
    .buttonStyle(MethodRowStyle(theme: theme, selected: row.selected))
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(row.selected ? .isSelected : [])
  }

  /// The way's icon in its tile, on the card's ground when the row is chosen.
  private var tile: some View {
    let rows = theme.metrics.methodRows
    let side = scale(rows.iconSize)

    return FormSymbol.image(row.icon, size: scale(rows.iconGlyphSize))
      .foregroundStyle(theme.colors.link.color)
      .frame(width: side, height: side)
      .formPanel(
        fill: row.selected ? theme.colors.surface : theme.colors.tint,
        line: theme.colors.tintStrong, radius: theme.radius.icon)
  }
}

/// A method row's ground and edge: the link color's tint and edge while pressed or chosen, with
/// the chosen row's inner ring.
private struct MethodRowStyle: SwiftUI.ButtonStyle {
  let theme: ResolvedTheme
  let selected: Bool

  func makeBody(configuration: Configuration) -> some View {
    let colors = theme.colors
    let lit = selected || configuration.isPressed

    configuration.label
      .formPanel(
        fill: lit ? colors.tint : colors.surface, line: lit ? colors.link : colors.fieldBorder,
        radius: theme.radius.panel
      )
      .overlay {
        if selected {
          RoundedRectangle(cornerRadius: theme.radius.panel, style: .continuous)
            .strokeBorder(
              colors.link.color,
              lineWidth: ResolvedTheme.hairline + ResolvedTheme.Method.selectedRing)
        }
      }
  }
}
