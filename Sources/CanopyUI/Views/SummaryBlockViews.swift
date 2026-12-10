import SwiftUI

/// Read-only label and value rows, such as what an invitation offers, as `.hp-sum` draws them: a
/// panel on the second surface, a rule between rows, the term muted in a column of its own and
/// the value in the text color. On a narrow screen (`@media(max-width:420px)`) and at the
/// accessibility text sizes the value stands under its term.
struct SummaryBlockView: View {
  let theme: ResolvedTheme
  let block: SummaryBlock

  @Environment(\.dynamicTypeSize) private var typeSize

  private var scale = FormScale()

  init(theme: ResolvedTheme, block: SummaryBlock) {
    self.theme = theme
    self.block = block
  }

  private typealias Sheet = ResolvedTheme.Summary

  var body: some View {
    VStack(alignment: .leading, spacing: .zero) {
      ForEach(Array(block.items.enumerated()), id: \.offset) { index, item in
        row(item)
          .padding(.vertical, Sheet.rowPadding)
          .formRule(
            .top, width: index == block.items.startIndex ? .zero : ResolvedTheme.hairline,
            color: theme.colors.line)
      }
    }
    .padding(.vertical, Sheet.paddingBlock)
    .padding(.horizontal, Sheet.paddingInline)
    .formPanel(fill: theme.colors.surface2, line: theme.colors.line, radius: theme.radius.panel)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(block.accessibilityLabel)
  }

  private var stacked: Bool {
    theme.width < Sheet.stackBelow || typeSize.isAccessibilitySize
  }

  @ViewBuilder private func row(_ item: SummaryBlock.Item) -> some View {
    Group {
      if stacked {
        VStack(alignment: .leading, spacing: Sheet.stackedGap) {
          term(item.term)
          value(item.value)
        }
      } else {
        HStack(alignment: .top, spacing: Sheet.columnGap) {
          term(item.term)
            .padding(.top, Sheet.termLift)
            .frame(width: scale(Sheet.termWidth), alignment: .leading)
          value(item.value)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }

  private func term(_ text: String) -> some View {
    Text(text)
      .font(theme.body(scale(Sheet.termFontSize)))
      .foregroundStyle(theme.colors.textMuted.color)
      .fixedSize(horizontal: false, vertical: true)
  }

  private func value(_ text: String) -> some View {
    Text(text)
      .font(theme.body(scale(Sheet.fontSize), ResolvedTheme.Weight.semibold))
      .foregroundStyle(theme.colors.text.color)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// Who is signed in, as `.hp-who` draws it: a boxed line with its icon, in the success tint when
/// it is the right person, and the link after it (such as Sign out) on the same line where it
/// fits, else under it.
struct WhoLineBlockView: View {
  let theme: ResolvedTheme
  let block: WhoLineBlock
  let perform: (FormAction) -> Void

  private var scale = FormScale()

  init(theme: ResolvedTheme, block: WhoLineBlock, perform: @escaping (FormAction) -> Void) {
    self.theme = theme
    self.block = block
    self.perform = perform
  }

  private typealias Sheet = ResolvedTheme.Who

  var body: some View {
    let colors = theme.colors

    HStack(alignment: .top, spacing: Sheet.gap) {
      FormSymbol.image(block.icon, size: scale(Sheet.iconSize))
        .foregroundStyle((block.ok ? colors.green.accent : colors.textMuted).color)
        .padding(.top, Sheet.iconLift)

      words
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(.vertical, Sheet.paddingBlock)
    .padding(.horizontal, Sheet.paddingInline)
    .formPanel(
      fill: block.ok ? colors.green.tint : colors.surface,
      line: block.ok ? colors.green.line : colors.line, radius: theme.radius.panel
    )
    .accessibilityElement(children: .contain)
  }

  @ViewBuilder private var words: some View {
    if let link = block.link {
      if #available(iOS 16, macOS 13, *) {
        ViewThatFits(in: .horizontal) {
          HStack(alignment: .firstTextBaseline, spacing: .zero) {
            text
            Text(FootnoteBlockView.space)
              .font(theme.body(scale(Sheet.fontSize)))
            linkView(link)
          }
          stacked(link)
        }
      } else {
        stacked(link)
      }
    } else {
      text
    }
  }

  private func stacked(_ link: LinkBlock) -> some View {
    VStack(alignment: .leading, spacing: .zero) {
      text
      linkView(link)
    }
  }

  private var text: some View {
    let size = scale(Sheet.fontSize)

    return Text(block.text)
      .formText(
        theme.body(size), size: size, color: theme.colors.textSecondary,
        lineHeight: Sheet.lineHeight
      )
      .fixedSize(horizontal: false, vertical: true)
  }

  private func linkView(_ link: LinkBlock) -> some View {
    LinkBlockView(theme: theme, link: link, size: Sheet.fontSize, perform: perform)
  }
}

/// A statement the reader agrees to by acting, set apart from the form as `.hp-consent` draws
/// it: a rule on the start side and the words in the secondary text color.
struct ConsentBlockView: View {
  let theme: ResolvedTheme
  let text: String

  private var scale = FormScale()

  init(theme: ResolvedTheme, text: String) {
    self.theme = theme
    self.text = text
  }

  private typealias Sheet = ResolvedTheme.Consent

  var body: some View {
    let size = scale(Sheet.fontSize)

    Text(text)
      .formText(
        theme.body(size), size: size, color: theme.colors.textSecondary,
        lineHeight: Sheet.lineHeight
      )
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.leading, Sheet.indent)
      .formRule(.leading, width: Sheet.ruleWidth, color: theme.colors.line)
  }
}

/// A numbered step's heading ("1 Scan"), as `.hp-step` draws it: the number in a tinted round
/// badge, which a screen reader skips, and the step's name, heard as a heading.
struct StepBlockView: View {
  let theme: ResolvedTheme
  let number: Int
  let title: String

  private var scale = FormScale()

  init(theme: ResolvedTheme, number: Int, title: String) {
    self.theme = theme
    self.number = number
    self.title = title
  }

  private typealias Sheet = ResolvedTheme.Step

  var body: some View {
    let colors = theme.colors
    let badge = scale(Sheet.badgeSize)

    HStack(spacing: Sheet.gap) {
      Text(verbatim: String(number))
        .font(theme.body(scale(Sheet.badgeFontSize), ResolvedTheme.Weight.bold))
        .foregroundStyle(colors.link.color)
        .frame(width: badge, height: badge)
        .background(Circle().fill(colors.tint.color))
        .overlay(Circle().strokeBorder(colors.tintStrong.color, lineWidth: ResolvedTheme.hairline))
        .accessibilityHidden(true)

      Text(title)
        .font(theme.body(scale(Sheet.fontSize), ResolvedTheme.Weight.strong))
        .wholeWords(title)
        .foregroundStyle(colors.text.color)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}
