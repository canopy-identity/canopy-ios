import SwiftUI

/// Controls under a legend in a bordered panel, as `.hp-fieldset` draws "Verify it's you": the
/// legend stands in the top border, which breaks for it, the panel's ground begins at the
/// legend's middle, and what it holds stands `padding` inside, `gap` apart.
struct FieldsetBlockView: View {
  let block: FieldsetBlock
  let context: BlockContext

  @State private var legend = CGSize.zero
  private var scale = FormScale()

  init(block: FieldsetBlock, context: BlockContext) {
    self.block = block
    self.context = context
  }

  var body: some View {
    let theme = context.theme
    let size = scale(ResolvedTheme.Fieldset.legendFontSize)
    let inset = ResolvedTheme.Fieldset.padding

    VStack(alignment: .leading, spacing: .zero) {
      Text(block.legend)
        .formText(
          theme.body(size, ResolvedTheme.Weight.strong), size: size, color: theme.colors.text,
          lineHeight: theme.metrics.text.lineHeight
        )
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, ResolvedTheme.Fieldset.legendPadding)
        .background(
          GeometryReader { proxy in
            Color.clear.preference(key: LegendSize.self, value: proxy.size)
          }
        )
        .padding(.leading, inset - ResolvedTheme.Fieldset.legendPadding)
        .accessibilityAddTraits(.isHeader)

      FieldsetColumn(blocks: block.blocks, context: context)
        .padding(inset)
    }
    .onPreferenceChange(LegendSize.self) { legend = $0 }
    .background(
      FieldsetOutline(
        top: legend.height / 2, gapStart: inset - ResolvedTheme.Fieldset.legendPadding,
        gapWidth: legend.width, radius: theme.radius.panel,
        closed: true
      )
      .fill(theme.colors.surface3.color)
    )
    .overlay(
      FieldsetOutline(
        top: legend.height / 2, gapStart: inset - ResolvedTheme.Fieldset.legendPadding,
        gapWidth: legend.width, radius: theme.radius.panel,
        closed: false
      )
      .stroke(theme.colors.line.color, lineWidth: ResolvedTheme.hairline)
    )
    .accessibilityElement(children: .contain)
  }
}

/// The legend's size, which the fieldset's border breaks for. The views beside the legend give
/// the default, which must not replace the legend's own.
private struct LegendSize: PreferenceKey {
  static let defaultValue = CGSize.zero

  static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
    let next = nextValue()

    if next != .zero {
      value = next
    }
  }
}

/// The fieldset's edge: a rounded rectangle from `top` down. Closed, it is the ground; open, the
/// border, broken along the top edge where the legend stands (`gapStart` from the leading edge,
/// `gapWidth` across).
struct FieldsetOutline: Shape {
  let top: CGFloat
  let gapStart: CGFloat
  let gapWidth: CGFloat
  let radius: CGFloat
  let closed: Bool

  func path(in rect: CGRect) -> Path {
    let box = CGRect(x: rect.minX, y: rect.minY + top, width: rect.width, height: rect.height - top)
    let corner = min(radius, box.width / 2, box.height / 2)

    if closed {
      return Path(roundedRect: box, cornerRadius: corner, style: .continuous)
    }

    // Drawn from the leading end of the gap round to its trailing end, in leading-to-trailing
    // terms: SwiftUI mirrors a shape's drawing in a right-to-left language.
    let start = box.minX + gapStart
    let end = min(start + gapWidth, box.maxX - corner)
    var path = Path()

    path.move(to: CGPoint(x: end, y: box.minY))
    path.addArc(
      tangent1End: CGPoint(x: box.maxX, y: box.minY),
      tangent2End: CGPoint(x: box.maxX, y: box.maxY), radius: corner)
    path.addArc(
      tangent1End: CGPoint(x: box.maxX, y: box.maxY),
      tangent2End: CGPoint(x: box.minX, y: box.maxY), radius: corner)
    path.addArc(
      tangent1End: CGPoint(x: box.minX, y: box.maxY),
      tangent2End: CGPoint(x: box.minX, y: box.minY), radius: corner)
    path.addArc(
      tangent1End: CGPoint(x: box.minX, y: box.minY),
      tangent2End: CGPoint(x: box.maxX, y: box.minY), radius: corner)
    path.addLine(to: CGPoint(x: max(start, box.minX + corner), y: box.minY))

    return path
  }
}

/// What a fieldset holds, `gap` apart, each hint its own margin further (`.hp-hint{margin-top}`).
struct FieldsetColumn: View {
  let blocks: [Block]
  let context: BlockContext

  var body: some View {
    VStack(alignment: .leading, spacing: .zero) {
      ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
        BlockView(block: block, context: context)
          .padding(
            .top,
            (index == blocks.startIndex ? .zero : ResolvedTheme.Fieldset.gap)
              + FieldsetColumn.lead(block, context.theme))
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// The margin a block's kind keeps above it: a hint's.
  static func lead(_ block: Block, _ theme: ResolvedTheme) -> CGFloat {
    if case .hint = block {
      return CGFloat(theme.metrics.fields.hintGap)
    }

    return .zero
  }
}

/// Several choices under one name, one chosen, as `.hp-choices` lists radio buttons: each the
/// button, then its words. A screen reader hears the group's name, then each choice as a button
/// that is selected when chosen.
struct RadioChoicesBlockView: View {
  let theme: ResolvedTheme
  let block: RadioChoicesBlock
  let perform: (FormAction) -> Void

  private var scale = FormScale()

  init(theme: ResolvedTheme, block: RadioChoicesBlock, perform: @escaping (FormAction) -> Void) {
    self.theme = theme
    self.block = block
    self.perform = perform
  }

  var body: some View {
    let size = scale(ResolvedTheme.Radios.fontSize)
    let side = scale(ResolvedTheme.Radios.size)

    VStack(alignment: .leading, spacing: ResolvedTheme.Radios.gap) {
      ForEach(Array(block.items.enumerated()), id: \.offset) { _, item in
        Button {
          if !block.disabled && !item.selected {
            perform(item.action)
          }
        } label: {
          HStack(alignment: .top, spacing: ResolvedTheme.Radios.itemGap) {
            FormSymbol.image(item.selected ? FormSymbol.chosen : FormSymbol.unchosen, size: side)
              .foregroundStyle((item.selected ? theme.colors.link : theme.colors.fieldBorder).color)
              .padding(.top, ResolvedTheme.Radios.lift)

            Text(item.text)
              .formText(
                theme.body(size), size: size, color: theme.colors.text,
                lineHeight: theme.metrics.text.lineHeight
              )
              .multilineTextAlignment(.leading)
              .fixedSize(horizontal: false, vertical: true)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(item.selected ? .isSelected : [])
      }
    }
    .opacity(block.disabled ? ResolvedTheme.Button.disabledOpacity : ResolvedTheme.opaque)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(block.accessibilityLabel)
  }
}

/// A large choice that leads onward, as `.hp-choice` draws it: the icon in its tile, the title
/// and a line about it, and the chevron, on a bordered panel that takes the link color's tint
/// while pressed.
struct ChoiceCardView: View {
  let theme: ResolvedTheme
  let block: ChoiceBlock
  let perform: (FormAction) -> Void

  @Environment(\.dynamicTypeSize) private var typeSize
  private var scale = FormScale()

  init(theme: ResolvedTheme, block: ChoiceBlock, perform: @escaping (FormAction) -> Void) {
    self.theme = theme
    self.block = block
    self.perform = perform
  }

  var body: some View {
    let side = scale(ResolvedTheme.Choice.iconSize)
    let size = scale(theme.metrics.text.fontSize)
    let detail = scale(ResolvedTheme.Choice.detailFontSize)

    let tile = FormSymbol.image(block.icon, size: scale(ResolvedTheme.Choice.iconGlyph))
      .foregroundStyle(theme.colors.link.color)
      .frame(width: side, height: side)
      .formPanel(
        fill: theme.colors.tint, line: theme.colors.tintStrong, radius: theme.radius.panel)

    Button {
      perform(block.action)
    } label: {
      // At the accessibility sizes the tile stands above the words, which then take the card's
      // whole width.
      VStack(alignment: .leading, spacing: ResolvedTheme.Choice.gap) {
        if typeSize.isAccessibilitySize {
          tile
        }

        HStack(alignment: .top, spacing: ResolvedTheme.Choice.gap) {
          if !typeSize.isAccessibilitySize {
            tile
          }

          words(size: size, detail: detail)

          FormSymbol.image(
            FormSymbol.chevronForward, size: scale(ResolvedTheme.Choice.chevronSize),
            pointsAlongLine: true
          )
          .foregroundStyle(theme.colors.textMuted.color)
          .padding(.top, ResolvedTheme.Choice.chevronLift)
        }
      }
      .padding(ResolvedTheme.Choice.padding)
      .contentShape(Rectangle())
    }
    .buttonStyle(ChoiceStyle(theme: theme))
    .accessibilityElement(children: .combine)
  }

  private func words(size: CGFloat, detail: CGFloat) -> some View {
    VStack(alignment: .leading, spacing: ResolvedTheme.Choice.detailGap) {
      Text(block.title)
        .wholeWords(block.title)
        .formText(
          theme.body(size, ResolvedTheme.Weight.strong), size: size, color: theme.colors.text,
          lineHeight: theme.metrics.text.lineHeight)
      Text(block.detail)
        .formText(
          theme.body(detail), size: detail, color: theme.colors.textMuted,
          lineHeight: theme.metrics.text.lineHeight)
    }
    .multilineTextAlignment(.leading)
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// A choice's ground and edge: the link color's edge and tint while pressed
/// (`.hp-choice:hover`).
private struct ChoiceStyle: SwiftUI.ButtonStyle {
  let theme: ResolvedTheme

  func makeBody(configuration: Configuration) -> some View {
    let colors = theme.colors

    configuration.label
      .formPanel(
        fill: configuration.isPressed ? colors.tint : colors.surface,
        line: configuration.isPressed ? colors.link : colors.fieldBorder,
        radius: theme.radius.panel)
  }
}
