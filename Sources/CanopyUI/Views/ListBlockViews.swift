import SwiftUI

/// The way back above a change screen's heading (`.hp-back`): the back arrow and the words in
/// the link color, on the start side.
struct BackLinkView: View {
  let theme: ResolvedTheme
  let link: LinkBlock
  let perform: (FormAction) -> Void

  private var scale = FormScale()

  init(theme: ResolvedTheme, link: LinkBlock, perform: @escaping (FormAction) -> Void) {
    self.theme = theme
    self.link = link
    self.perform = perform
  }

  var body: some View {
    let size = scale(ResolvedTheme.Back.fontSize)

    Button {
      perform(link.action)
    } label: {
      HStack(spacing: ResolvedTheme.Back.gap) {
        FormSymbol.image(.back, size: scale(ResolvedTheme.Back.iconSize))

        Text(link.label)
          .font(theme.body(size, ResolvedTheme.Weight.semibold))
          .fixedSize(horizontal: false, vertical: true)
      }
      .foregroundStyle(theme.colors.link.color)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityLabel(link.accessibilityLabel)
    .accessibilityRemoveTraits(.isButton)
    .accessibilityAddTraits(.isLink)
  }
}

/// The tabs between sibling screens (`.hp-tabs`): equal tabs in a panel, the current one raised
/// on the card's surface.
struct TabsBlockView: View {
  let theme: ResolvedTheme
  let block: TabsBlock
  let perform: (FormAction) -> Void

  @Environment(\.dynamicTypeSize) private var typeSize
  private var scale = FormScale()

  init(theme: ResolvedTheme, block: TabsBlock, perform: @escaping (FormAction) -> Void) {
    self.theme = theme
    self.block = block
    self.perform = perform
  }

  var body: some View {
    let tabs = theme.metrics.tabs

    HStack(spacing: CGFloat(tabs.gap)) {
      ForEach(Array(block.tabs.enumerated()), id: \.offset) { _, tab in
        self.tab(tab)
      }
    }
    .padding(CGFloat(tabs.padding))
    .formPanel(fill: theme.colors.surface2, line: theme.colors.line, radius: theme.radius.panel)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(block.accessibilityLabel)
  }

  private func tab(_ tab: TabsBlock.Tab) -> some View {
    let tabs = theme.metrics.tabs
    let size = scale(tabs.fontSize)
    let shape = RoundedRectangle(cornerRadius: theme.radius.control, style: .continuous)

    return Button {
      perform(tab.action)
    } label: {
      label(tab, size: size)
        .foregroundStyle((tab.current ? theme.colors.text : theme.colors.textMuted).color)
        .padding(.vertical, ResolvedTheme.Tabs.paddingBlock)
        .padding(.horizontal, ResolvedTheme.Tabs.paddingInline)
        .frame(maxWidth: .infinity, minHeight: scale(tabs.minHeight))
        .background {
          if tab.current {
            shape
              .fill(theme.colors.surface.color)
              .shadow(
                color: .black.opacity(ResolvedTheme.Tabs.shadowOpacity),
                radius: ResolvedTheme.Tabs.shadowRadius, y: ResolvedTheme.Tabs.shadowY)
          }
        }
        .contentShape(shape)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(tab.current ? .isSelected : [])
  }

  /// At the accessibility sizes the icon stands above the label, which wraps between its words,
  /// so both tabs stay inside the row.
  @ViewBuilder private func label(_ tab: TabsBlock.Tab, size: CGFloat) -> some View {
    let icon = FormSymbol.image(tab.icon, size: scale(ResolvedTheme.Tabs.iconSize))
    let text = Text(tab.label).font(theme.body(size, theme.metrics.tabs.fontWeight))

    if typeSize.isAccessibilitySize {
      VStack(spacing: ResolvedTheme.Tabs.iconGap) {
        icon

        text
          .wholeWords(tab.label)
          .multilineTextAlignment(.center)
      }
    } else {
      HStack(spacing: ResolvedTheme.Tabs.iconGap) {
        icon

        text.wholeLine()
      }
    }
  }
}

/// A pill beside a title (`.hp-badge`): in the link color on its tint, or amber for a warning.
struct BadgeView: View {
  let theme: ResolvedTheme
  let badge: BadgeBlock

  private var scale = FormScale()

  init(theme: ResolvedTheme, badge: BadgeBlock) {
    self.theme = theme
    self.badge = badge
  }

  var body: some View {
    let colors = theme.colors
    let (fill, ink, edge): (ThemeColor, ThemeColor, ThemeColor) =
      badge.tone == .warning
      ? (colors.amber.tint, colors.amber.ink, colors.amber.line)
      : (colors.tint, colors.link, colors.tintStrong)

    let size = scale(ResolvedTheme.Badge.fontSize)
    // A pill on one line. Wrapped, its corners stay as round as the one-line pill's, so the curve
    // never cuts into the words.
    let shape = RoundedRectangle(
      cornerRadius: size * ResolvedTheme.Badge.lineHeight / 2 + ResolvedTheme.Badge.paddingBlock,
      style: .continuous)

    // On one line where it fits; where it is wider than the line, as at the accessibility sizes on
    // a small phone, it wraps between its words rather than push the page past the screen.
    Text(badge.text)
      .font(theme.body(size, ResolvedTheme.Weight.semibold))
      .wholeWords(badge.text)
      .multilineTextAlignment(.center)
      .foregroundStyle(ink.color)
      .padding(.vertical, ResolvedTheme.Badge.paddingBlock)
      .padding(.horizontal, ResolvedTheme.Badge.paddingInline)
      .background(shape.fill(fill.color))
      .overlay(shape.strokeBorder(edge.color, lineWidth: ResolvedTheme.hairline))
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// A titled section of a settings screen (`.hp-section`): the icon, the title and its badge, the
/// line saying what it holds set in line with the title, then its blocks.
struct SectionBlockView: View {
  let block: SectionBlock
  let context: BlockContext

  private var scale = FormScale()

  init(block: SectionBlock, context: BlockContext) {
    self.block = block
    self.context = context
  }

  var body: some View {
    let theme = context.theme
    let size = scale(ResolvedTheme.Section.titleFontSize)
    let detailSize = scale(ResolvedTheme.Section.detailFontSize)

    VStack(alignment: .leading, spacing: ResolvedTheme.Section.gap) {
      VStack(alignment: .leading, spacing: ResolvedTheme.Section.detailGap) {
        TitleWithBadges(
          theme: theme, badges: block.badge.map { [$0] } ?? [], gap: ResolvedTheme.Section.titleGap
        ) {
          HStack(spacing: ResolvedTheme.Section.titleGap) {
            if let icon = block.icon {
              FormSymbol.image(icon, size: scale(ResolvedTheme.Section.iconSize))
                .foregroundStyle(theme.colors.link.color)
            }

            Text(block.title)
              .font(theme.heading(size, ResolvedTheme.Weight.bold))
              .wholeWords(block.title)
              .foregroundStyle(theme.colors.text.color)
              .fixedSize(horizontal: false, vertical: true)
              .accessibilityAddTraits(.isHeader)
          }
        }

        if let detail = block.detail {
          Text(detail)
            .formText(
              theme.body(detailSize), size: detailSize, color: theme.colors.textMuted,
              lineHeight: ResolvedTheme.Section.detailLineHeight
            )
            .fixedSize(horizontal: false, vertical: true)
            .padding(.leading, block.icon == nil ? .zero : ResolvedTheme.Section.detailInset)
        }
      }

      BlockColumn(blocks: block.blocks, context: context)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// A muted line under what a section holds (`.hp-section__detail`).
struct DetailLineView: View {
  let theme: ResolvedTheme
  let text: String

  private var scale = FormScale()

  init(theme: ResolvedTheme, text: String) {
    self.theme = theme
    self.text = text
  }

  var body: some View {
    let size = scale(ResolvedTheme.Section.detailFontSize)

    Text(text)
      .formText(
        theme.body(size), size: size, color: theme.colors.textMuted,
        lineHeight: ResolvedTheme.Section.detailLineHeight
      )
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// A section's own button, drawn small (`sectionButton`).
struct SectionButtonView: View {
  let theme: ResolvedTheme
  let button: SectionButton
  /// Inside a list's footer, where a danger button is outlined rather than filled.
  var inFooter = false
  /// Runs the full width, as on a narrow screen.
  var stretched = false
  let perform: (FormAction) -> Void

  var body: some View {
    ButtonBlockView(
      theme: theme, block: block, small: true, stretched: stretched, perform: perform)
  }

  private var block: ButtonBlock {
    let style: CanopyUI.ButtonStyle =
      switch button.style {
      case .primary:
        .primary
      case .secondary:
        .secondary
      case .danger:
        inFooter ? .dangerOutline : .danger
      }

    return ButtonBlock(
      label: button.label, action: button.action, style: style, isMain: false, icon: button.icon,
      accessibilityLabel: button.label)
  }
}

/// Rows in one bordered list (`.hp-rows`), a line between each two, ending in the footer when
/// there is one.
struct RowsBlockView: View {
  let theme: ResolvedTheme
  let block: RowsBlock
  let perform: (FormAction) -> Void

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: theme.radius.panel, style: .continuous)

    VStack(spacing: .zero) {
      ForEach(Array(block.rows.enumerated()), id: \.offset) { index, row in
        ListRowView(theme: theme, row: row, perform: perform)
          .formRule(
            .top, width: index == block.rows.startIndex ? .zero : ResolvedTheme.hairline,
            color: theme.colors.line)
      }

      if let footer = block.footer, RowsFooterView.drawn(footer, width: theme.width) {
        RowsFooterView(theme: theme, footer: footer, perform: perform)
          .formRule(.top, width: ResolvedTheme.hairline, color: theme.colors.line)
      }
    }
    .clipShape(shape)
    .overlay(shape.strokeBorder(theme.colors.line.color, lineWidth: ResolvedTheme.hairline))
  }
}

/// One row (`.hp-row`): the icon tile, the title with its badges and the detail under it, and
/// the row's action at the end. At the accessibility text sizes the action goes under the words.
struct ListRowView: View {
  let theme: ResolvedTheme
  let row: ListRow
  let perform: (FormAction) -> Void

  @Environment(\.dynamicTypeSize) private var typeSize
  private var scale = FormScale()

  init(theme: ResolvedTheme, row: ListRow, perform: @escaping (FormAction) -> Void) {
    self.theme = theme
    self.row = row
    self.perform = perform
  }

  var body: some View {
    Group {
      if typeSize.isAccessibilitySize {
        VStack(alignment: .leading, spacing: ResolvedTheme.Rows.rowGap) {
          HStack(spacing: ResolvedTheme.Rows.columnGap) {
            mark
            words
          }

          action
        }
      } else {
        HStack(spacing: ResolvedTheme.Rows.columnGap) {
          mark
          words
          action
        }
      }
    }
    .padding(.vertical, ResolvedTheme.Rows.paddingBlock)
    .padding(.leading, ResolvedTheme.Rows.paddingLeading)
    .padding(.trailing, ResolvedTheme.Rows.paddingTrailing)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder private var mark: some View {
    if let mark = row.mark {
      let tile = scale(ResolvedTheme.Rows.iconSize)
      let glyph = scale(ResolvedTheme.Rows.iconGlyph)

      Group {
        switch mark {
        case .icon(let icon):
          FormSymbol.image(icon, size: glyph)
            .foregroundStyle(theme.colors.textMuted.color)
        case .provider(let provider):
          ProviderMarkView(mark: provider, size: glyph, color: theme.colors.text)
        }
      }
      .frame(width: tile, height: tile)
      .formPanel(fill: theme.colors.surface3, line: theme.colors.line, radius: theme.radius.icon)
      .accessibilityHidden(true)
    }
  }

  private var words: some View {
    let size = scale(ResolvedTheme.Rows.titleFontSize)
    let detailSize = scale(ResolvedTheme.Rows.detailFontSize)

    return VStack(alignment: .leading, spacing: ResolvedTheme.Rows.detailGap) {
      TitleWithBadges(
        theme: theme, badges: row.badges, gap: ResolvedTheme.Rows.titleGap
      ) {
        Text(row.title)
          .font(theme.body(size, ResolvedTheme.Weight.semibold))
          .foregroundStyle(theme.colors.text.color)
      }

      if let detail = row.detail {
        Text(detail)
          .formText(
            theme.body(detailSize), size: detailSize, color: theme.colors.textMuted,
            lineHeight: ResolvedTheme.Rows.detailLineHeight
          )
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
  }

  @ViewBuilder private var action: some View {
    switch row.action {
    case .button(let label, let action):
      ButtonBlockView(
        theme: theme,
        block: ButtonBlock(
          label: label, action: action, style: .secondary, isMain: false,
          accessibilityLabel: label),
        small: true, perform: perform)
    case .link(let label, let action):
      Button {
        perform(action)
      } label: {
        Text(label)
          .font(theme.body(scale(ResolvedTheme.Rows.linkFontSize), ResolvedTheme.Weight.semibold))
          .foregroundStyle(theme.colors.link.color)
          .padding(.vertical, ResolvedTheme.Rows.linkPaddingBlock)
          .padding(.horizontal, ResolvedTheme.Rows.linkPaddingInline)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityRemoveTraits(.isButton)
      .accessibilityAddTraits(.isLink)
    case .menu(let label, let items):
      RowMenuView(theme: theme, label: label, items: items, perform: perform)
    case nil:
      EmptyView()
    }
  }
}

/// A row's "⋯" menu, as the system's own menu (`.hp-menu`): an item that ends or removes
/// something is the destructive kind, and one that acts cannot be chosen while a request is out.
struct RowMenuView: View {
  let theme: ResolvedTheme
  let label: String
  let items: [MenuItem]
  let perform: (FormAction) -> Void

  private var scale = FormScale()

  init(
    theme: ResolvedTheme, label: String, items: [MenuItem],
    perform: @escaping (FormAction) -> Void
  ) {
    self.theme = theme
    self.label = label
    self.items = items
    self.perform = perform
  }

  var body: some View {
    let size = scale(ResolvedTheme.Rows.menuSize)

    Menu {
      ForEach(Array(items.enumerated()), id: \.offset) { _, item in
        Button(role: item.danger ? .destructive : nil) {
          perform(item.action)
        } label: {
          Text(item.label)
        }
        .disabled(item.disabled)
      }
    } label: {
      FormSymbol.image(.more, size: scale(ResolvedTheme.Rows.menuGlyph))
        .foregroundStyle(theme.colors.textMuted.color)
        .frame(width: size, height: size)
        .contentShape(RoundedRectangle(cornerRadius: theme.radius.control, style: .continuous))
    }
    .accessibilityLabel(label)
  }
}

/// A list's footer (`.hp-rows__foot`): the note with its counts bold, and the section's
/// buttons at the end; on a narrow screen the note hides and the buttons run the full width.
struct RowsFooterView: View {
  let theme: ResolvedTheme
  let footer: RowsFooter
  let perform: (FormAction) -> Void

  @Environment(\.dynamicTypeSize) private var typeSize
  private var scale = FormScale()

  init(theme: ResolvedTheme, footer: RowsFooter, perform: @escaping (FormAction) -> Void) {
    self.theme = theme
    self.footer = footer
    self.perform = perform
  }

  private var narrow: Bool {
    theme.width < ResolvedTheme.Rows.narrowBelow
  }

  /// Whether a footer is drawn at all at `width`: on a narrow screen the note hides, so a footer
  /// with no buttons would be an empty band, and is left out with its rule.
  static func drawn(_ footer: RowsFooter, width: CGFloat) -> Bool {
    !footer.actions.isEmpty || width >= ResolvedTheme.Rows.narrowBelow
  }

  var body: some View {
    let stacked = narrow || typeSize.isAccessibilitySize

    Group {
      if stacked {
        VStack(alignment: .leading, spacing: ResolvedTheme.Rows.footRowGap) {
          if !narrow {
            note
          }

          actions
        }
      } else {
        HStack(spacing: ResolvedTheme.Rows.footColumnGap) {
          note
          actions
        }
      }
    }
    .padding(
      .vertical,
      narrow ? ResolvedTheme.Rows.narrowFootPaddingBlock : ResolvedTheme.Rows.footPaddingBlock
    )
    .padding(
      .leading,
      narrow ? ResolvedTheme.Rows.narrowFootPaddingInline : ResolvedTheme.Rows.footPaddingLeading
    )
    .padding(
      .trailing,
      narrow ? ResolvedTheme.Rows.narrowFootPaddingInline : ResolvedTheme.Rows.footPaddingTrailing
    )
    .frame(maxWidth: .infinity, minHeight: ResolvedTheme.Rows.footMinHeight, alignment: .leading)
    .background(
      ZStack {
        theme.colors.surface.color
        theme.colors.surface2.color.opacity(ResolvedTheme.Rows.footPanelShare)
      }
    )
  }

  private var note: some View {
    let size = scale(ResolvedTheme.Rows.noteFontSize)

    return footer.note.reduce(Text("")) { text, run in
      text
        + Text(run.text)
        .font(
          theme.body(size, run.bold ? ResolvedTheme.Weight.semibold : ResolvedTheme.Weight.regular)
        )
        .foregroundColor((run.bold ? theme.colors.textSecondary : theme.colors.textMuted).color)
    }
    .lineSpacing(
      ResolvedTheme.lineSpacing(size: size, lineHeight: ResolvedTheme.Rows.noteLineHeight)
    )
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder private var actions: some View {
    if !footer.actions.isEmpty {
      HStack(spacing: ResolvedTheme.Rows.actionsGap) {
        ForEach(Array(footer.actions.enumerated()), id: \.offset) { _, button in
          SectionButtonView(
            theme: theme, button: button, inFooter: true, stretched: narrow, perform: perform)
        }
      }
      .frame(maxWidth: narrow ? .infinity : nil)
    }
  }
}

/// An empty list's placeholder (`.hp-empty`): the icon in its tile, the title, the line, and
/// its action, centred on the quiet panel.
struct EmptyStateBlockView: View {
  let theme: ResolvedTheme
  let block: EmptyStateBlock
  let perform: (FormAction) -> Void

  private var scale = FormScale()

  init(theme: ResolvedTheme, block: EmptyStateBlock, perform: @escaping (FormAction) -> Void) {
    self.theme = theme
    self.block = block
    self.perform = perform
  }

  var body: some View {
    let state = ResolvedTheme.EmptyState.self
    let titleSize = scale(state.titleFontSize)
    let detailSize = scale(state.detailFontSize)

    VStack(spacing: state.gap) {
      if let icon = block.icon {
        FormSymbol.image(icon, size: scale(state.iconGlyph))
          .foregroundStyle(theme.colors.textMuted.color)
          .frame(width: scale(state.iconSize), height: scale(state.iconSize))
          .formPanel(fill: theme.colors.surface, line: theme.colors.line, radius: theme.radius.icon)
          .padding(.bottom, state.iconGap)
      }

      Text(block.title)
        .font(theme.body(titleSize, ResolvedTheme.Weight.semibold))
        .foregroundStyle(theme.colors.text.color)
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)

      if let detail = block.detail {
        Text(detail)
          .formText(
            theme.body(detailSize), size: detailSize, color: theme.colors.textMuted,
            lineHeight: state.detailLineHeight
          )
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: state.detailMaxWidth)
      }

      if let action = block.action {
        SectionButtonView(theme: theme, button: action, perform: perform)
          .padding(.top, state.actionsGap)
      }
    }
    .padding(.vertical, state.paddingBlock)
    .padding(.horizontal, state.paddingInline)
    .frame(maxWidth: .infinity)
    .formPanel(fill: theme.colors.surface3, line: theme.colors.line, radius: theme.radius.panel)
  }
}

/// The foot of a form that saves several fields at once (`.hp-save-bar`): where the changes
/// stand, in amber while something is unsaved or saving, green once saved and red when refused,
/// and Discard and Save while there is something to save.
struct SaveBarBlockView: View {
  let theme: ResolvedTheme
  let block: SaveBarBlock
  let perform: (FormAction) -> Void
  /// The copy the screen draws at the foot of the room (`SaveBarPin`), rather than the bar in its
  /// place in the form.
  let pinned: Bool

  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.saveBarPinned) private var drawnPinned
  private var scale = FormScale()

  init(
    theme: ResolvedTheme, block: SaveBarBlock, pinned: Bool = false,
    perform: @escaping (FormAction) -> Void
  ) {
    self.theme = theme
    self.block = block
    self.pinned = pinned
    self.perform = perform
  }

  /// Discard and Save are offered, or the save is out: the bar is kept in reach.
  private var pins: Bool {
    block.discard != nil || block.save != nil || block.saving
  }

  /// Amber while something is unsaved or the save is out.
  private var pending: Bool {
    block.state == .unsaved || block.saving
  }

  private var fullWidth: Bool {
    theme.width < ResolvedTheme.SaveBar.fullWidthBelow || typeSize.isAccessibilitySize
  }

  var body: some View {
    let bar = ResolvedTheme.SaveBar.self
    let colors = theme.colors
    let (fill, edge): (ThemeColor, ThemeColor) =
      pending
      ? (colors.amber.tint, colors.amber.line)
      : block.state == .refused
        ? (colors.red.tint, colors.red.line) : (colors.surface2, colors.line)

    Group {
      if fullWidth {
        VStack(alignment: .leading, spacing: bar.rowGap) {
          note
          actions
        }
      } else {
        HStack(spacing: bar.columnGap) {
          note
          actions
        }
      }
    }
    .padding(.vertical, bar.paddingBlock)
    .padding(.leading, bar.paddingLeading)
    .padding(.trailing, bar.paddingTrailing)
    .frame(maxWidth: .infinity, minHeight: scale(bar.minHeight), alignment: .leading)
    .formPanel(fill: fill, line: edge, radius: theme.radius.panel)
    // The form scrolls under the pinned bar: its tint stands on the card's surface.
    .background(
      RoundedRectangle(cornerRadius: theme.radius.panel, style: .continuous)
        .fill(colors.surface.color)
    )
    .modifier(SaveBarPlaceMark(block: block, says: !pinned && pins, empty: !pinned && drawnPinned))
  }

  private var note: some View {
    let bar = ResolvedTheme.SaveBar.self
    let colors = theme.colors
    let size = scale(bar.fontSize)
    let ink: ThemeColor =
      pending
      ? colors.amber.ink
      : block.state == .saved
        ? colors.green.accent : block.state == .refused ? colors.error : colors.textMuted
    let strong = pending || block.state == .saved || block.state == .refused
    let font = theme.body(
      size, strong ? ResolvedTheme.Weight.semibold : ResolvedTheme.Weight.regular)

    // The mark stands in the middle of the note's first line, however many lines it takes.
    return HStack(alignment: .firstTextBaseline, spacing: bar.noteGap) {
      if pending {
        firstLine(font, width: bar.dotSize) {
          Circle()
            .fill(colors.amber.accent.color)
            .frame(width: bar.dotSize, height: bar.dotSize)
        }
      } else if block.state == .saved {
        firstLine(font, width: scale(bar.iconSize)) {
          FormSymbol.image(.success, size: scale(bar.iconSize))
        }
      } else if block.state == .refused {
        firstLine(font, width: scale(bar.iconSize)) {
          FormSymbol.image(.error, size: scale(bar.iconSize))
        }
      }

      Text(block.note)
        .font(font)
        .fixedSize(horizontal: false, vertical: true)
    }
    .foregroundStyle(ink.color)
    .frame(maxWidth: .infinity, alignment: .leading)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.updatesFrequently)
  }

  /// `mark`, `width` wide, in the middle of one line of text in `font`, standing on that line's
  /// baseline.
  private func firstLine<Mark: View>(
    _ font: Font, width: CGFloat, @ViewBuilder mark: () -> Mark
  ) -> some View {
    Text(verbatim: " ")
      .font(font)
      .fixedSize()
      .hidden()
      .frame(width: width)
      .overlay(mark())
  }

  @ViewBuilder private var actions: some View {
    let buttons = [block.discard, block.save].compactMap { $0 }

    if !buttons.isEmpty {
      HStack(spacing: ResolvedTheme.SaveBar.actionsGap) {
        ForEach(Array(buttons.enumerated()), id: \.offset) { _, button in
          let view = ButtonBlockView(
            theme: theme, block: button, small: true, stretched: fullWidth, perform: perform
          )

          // The pinned copy is drawn over the scrolling column, never scrolled to.
          if pinned {
            view
          } else {
            view
              .revealFrame(.button(button.action))
              .id(button.isMain ? ScreenAnchor.main : ScreenAnchor.button(button.action))
          }
        }
      }
    }
  }
}

/// The save bar's place in the form: said to the screen while the bar has changes to save, and
/// left empty while the screen draws the bar pinned.
private struct SaveBarPlaceMark: ViewModifier {
  let block: SaveBarBlock
  let says: Bool
  let empty: Bool

  func body(content: Content) -> some View {
    content
      .background(
        GeometryReader { proxy in
          Color.clear.preference(
            key: SaveBarPlaceKey.self,
            value: says ? SaveBarPlace(block: block, frame: proxy.frame(in: .global)) : nil)
        }
      )
      .opacity(empty ? 0 : 1)
      .allowsHitTesting(!empty)
      .accessibilityHidden(empty)
  }
}

/// A title and the badges after it, as a wrapping flex line lays them out
/// (`.hp-row__title{display:flex;gap:8px;flex-wrap:wrap}`,
/// `.hp-section__head h2{display:flex;gap:8px;flex-wrap:wrap}`): on one line while they fit,
/// else the title on its own line, wrapping only where it is longer than the line, and the badges
/// under it, `gap` apart either way.
struct TitleWithBadges<Title: View>: View {
  let theme: ResolvedTheme
  let badges: [BadgeBlock]
  let gap: CGFloat
  @ViewBuilder let title: () -> Title

  var body: some View {
    if badges.isEmpty {
      title()
        .fixedSize(horizontal: false, vertical: true)
    } else if #available(iOS 16, macOS 13, *) {
      RowOrColumn(rowSpacing: gap, columnAlignment: .leading, columnSpacing: gap) {
        title()
          .fixedSize(horizontal: false, vertical: true)

        badgeLine
      }
    } else {
      stacked
    }
  }

  private var stacked: some View {
    VStack(alignment: .leading, spacing: gap) {
      title()
        .fixedSize(horizontal: false, vertical: true)

      badgeLine
    }
  }

  private var badgeLine: some View {
    HStack(spacing: gap) {
      ForEach(Array(badges.enumerated()), id: \.offset) { _, badge in
        BadgeView(theme: theme, badge: badge)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
  }
}
