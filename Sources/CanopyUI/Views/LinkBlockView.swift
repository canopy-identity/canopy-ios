import SwiftUI

/// A link that moves between screens, as `.hp-link` draws it: underlined words in the link color,
/// after the back arrow when it leads back.
struct LinkBlockView: View {
  let theme: ResolvedTheme
  let link: LinkBlock
  /// The words' size: the links' own unless the place it stands in sets one.
  var size: CGFloat?
  let perform: (FormAction) -> Void

  private var scale = FormScale()

  init(
    theme: ResolvedTheme, link: LinkBlock, size: CGFloat? = nil,
    perform: @escaping (FormAction) -> Void
  ) {
    self.theme = theme
    self.link = link
    self.size = size
    self.perform = perform
  }

  var body: some View {
    let links = theme.metrics.links
    let points = scale(size ?? CGFloat(links.fontSize))

    Button {
      perform(link.action)
    } label: {
      HStack(spacing: ResolvedTheme.Link.iconGap) {
        if link.back {
          FormSymbol.image(.back, size: scale(ResolvedTheme.Link.iconSize))
        }

        Text(link.label)
          .font(theme.body(points, links.fontWeight))
          .underline()
          .wholeWords(link.label)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
      .foregroundStyle(theme.colors.link.color)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(link.accessibilityLabel)
    .accessibilityRemoveTraits(.isButton)
    .accessibilityAddTraits(.isLink)
  }
}

/// Links stacked and centred under a form (`.hp-links`).
struct LinksBlockView: View {
  let theme: ResolvedTheme
  let links: [LinkBlock]
  let perform: (FormAction) -> Void

  var body: some View {
    VStack(spacing: CGFloat(theme.metrics.links.gap)) {
      ForEach(Array(links.enumerated()), id: \.offset) { _, link in
        LinkBlockView(theme: theme, link: link, perform: perform)
      }
    }
    .frame(maxWidth: .infinity)
  }
}

/// "or" between two ways in, with a rule on each side (`.hp-divider`).
struct DividerBlockView: View {
  let theme: ResolvedTheme
  let text: String

  private var scale = FormScale()

  init(theme: ResolvedTheme, text: String) {
    self.theme = theme
    self.text = text
  }

  var body: some View {
    let links = theme.metrics.links

    HStack(spacing: CGFloat(links.dividerGap)) {
      rule
      Text(text)
        .font(theme.body(scale(links.dividerFontSize)))
        .foregroundStyle(theme.colors.textMuted.color)
      rule
    }
  }

  private var rule: some View {
    Rectangle()
      .fill(theme.colors.line.color)
      .frame(height: ResolvedTheme.hairline)
      .frame(maxWidth: .infinity)
      .accessibilityHidden(true)
  }
}

/// A sentence and its link under a rule, such as "No account? Create an account" (`.hp-sep`).
struct FootnoteBlockView: View {
  let theme: ResolvedTheme
  let block: FootnoteBlock
  let perform: (FormAction) -> Void

  private var scale = FormScale()

  init(theme: ResolvedTheme, block: FootnoteBlock, perform: @escaping (FormAction) -> Void) {
    self.theme = theme
    self.block = block
    self.perform = perform
  }

  var body: some View {
    let size = ResolvedTheme.Link.footnoteFontSize

    Group {
      if #available(iOS 16, macOS 13, *) {
        ViewThatFits(in: .horizontal) {
          inline(size)
          stacked(size)
        }
      } else {
        stacked(size)
      }
    }
    .frame(maxWidth: .infinity)
    .padding(.top, ResolvedTheme.Link.footnotePaddingTop)
    .formRule(.top, width: ResolvedTheme.hairline, color: theme.colors.line)
  }

  /// The space between the sentence and its link.
  static let space = " "

  /// The sentence and its link on one line.
  private func inline(_ size: CGFloat) -> some View {
    HStack(spacing: .zero) {
      words(size)
      Text(FootnoteBlockView.space)
        .font(theme.body(scale(size)))
      LinkBlockView(theme: theme, link: block.link, size: size, perform: perform)
    }
  }

  /// The link under the sentence, where one line is too narrow for both.
  private func stacked(_ size: CGFloat) -> some View {
    VStack(spacing: .zero) {
      words(size)
      LinkBlockView(theme: theme, link: block.link, size: size, perform: perform)
    }
  }

  private func words(_ size: CGFloat) -> some View {
    Text(block.text)
      .font(theme.body(scale(size)))
      .foregroundStyle(theme.colors.textMuted.color)
      .multilineTextAlignment(.center)
  }
}

/// A paragraph in the secondary text color (`.hp-p`).
struct ParagraphBlockView: View {
  let theme: ResolvedTheme
  let text: String

  private var scale = FormScale()

  init(theme: ResolvedTheme, text: String) {
    self.theme = theme
    self.text = text
  }

  var body: some View {
    let size = scale(theme.metrics.text.fontSize)

    Text(text)
      .formText(
        theme.body(size), size: size, color: theme.colors.textSecondary,
        lineHeight: theme.metrics.text.lineHeight
      )
      .frame(maxWidth: .infinity, alignment: .leading)
      .fixedSize(horizontal: false, vertical: true)
  }
}
