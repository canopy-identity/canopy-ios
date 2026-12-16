import SwiftUI

/// Everything a block view needs from the screen it stands on: the look, what is typed, focus,
/// what Return does on each field, and what pressing a control asks for.
struct BlockContext {
  let theme: ResolvedTheme
  let fields: Binding<FormFields>
  let focus: FocusState<FieldKey?>.Binding
  /// Where a screen reader is moved after an action, when not to a field.
  let spoken: AccessibilityFocusState<SpokenTarget?>.Binding
  /// What Return does on each field, from the field order of the screen.
  let returns: [FieldKey: FieldReturn]
  let perform: (FormAction) -> Void

  func onReturn(_ key: FieldKey) -> FieldReturn {
    returns[key] ?? FieldReturn()
  }
}

/// One block of a screen, drawn by the view for its kind.
struct BlockView: View {
  let block: Block
  let context: BlockContext

  var body: some View {
    let theme = context.theme

    switch block {
    case .field(let field):
      TextFieldBlockView(
        theme: theme, block: field, text: context.fields[text: field.key], focus: context.focus,
        onReturn: context.onReturn(field.key), perform: context.perform
      )
      .environment(\.revealField, field.key)
      .revealFrame(.field(field.key))
      .id(ScreenAnchor.field(field.key))
    case .codeField(let field):
      CodeFieldBlockView(
        theme: theme, block: field, text: context.fields[text: field.key], focus: context.focus,
        onReturn: context.onReturn(field.key), perform: context.perform
      )
      .environment(\.revealField, field.key)
      .revealFrame(.field(field.key))
      .id(ScreenAnchor.field(field.key))
    case .button(let button):
      ButtonBlockView(theme: theme, block: button, perform: context.perform)
        .accessibilityFocused(context.spoken, equals: .button(button.action))
        .revealFrame(.button(button.action))
        .id(button.isMain ? ScreenAnchor.main : ScreenAnchor.button(button.action))
    case .actions(let buttons):
      ActionsBlockView(theme: theme, buttons: buttons, perform: context.perform)
    case .links(let links):
      LinksBlockView(theme: theme, links: links, perform: context.perform)
    case .divider(let text):
      DividerBlockView(theme: theme, text: text)
    case .providers(let providers):
      ProvidersBlockView(theme: theme, block: providers, perform: context.perform)
    case .footnote(let footnote):
      FootnoteBlockView(theme: theme, block: footnote, perform: context.perform)
    case .paragraph(let text):
      ParagraphBlockView(theme: theme, text: text)
    case .checkbox(let checkbox):
      CheckboxBlockView(theme: theme, block: checkbox, checked: context.fields[check: checkbox.key])
        .id(ScreenAnchor.field(checkbox.key))
    case .errorSummary(let summary):
      ErrorSummaryBlockView(theme: theme, block: summary, perform: context.perform)
        .accessibilityFocused(context.spoken, equals: .errorSummary)
        .revealFrame(.banner)
        .id(ScreenAnchor.errorSummary)
    case .signupField(let field):
      SignupFieldBlockView(
        theme: theme, block: field, fields: context.fields, focus: context.focus,
        onReturn: context.onReturn(field.key), perform: context.perform
      )
      .environment(\.revealField, field.key)
      .revealFrame(.field(field.key))
      .id(ScreenAnchor.field(field.key))
    case .pair(let first, let second):
      PairBlockView(first: first, second: second, context: context)
    case .disclosure(let disclosure):
      DisclosureBlockView(block: disclosure, context: context)
    case .notice(let message):
      AlertBlockView(theme: theme, message: message)
    case .stepIndicator(let progress):
      StepIndicatorBlockView(theme: theme, progress: progress)
    case .methodRows(let rows):
      MethodRowsBlockView(theme: theme, block: rows, perform: context.perform)
    case .copyBox(let copy):
      CopyBoxBlockView(theme: theme, block: copy, perform: context.perform)
    case .codeGrid(let codes):
      CodeGridBlockView(theme: theme, block: codes)
    case .summary(let summary):
      SummaryBlockView(theme: theme, block: summary)
    case .whoLine(let who):
      WhoLineBlockView(theme: theme, block: who, perform: context.perform)
    case .consent(let text):
      ConsentBlockView(theme: theme, text: text)
    case .step(let number, let title):
      StepBlockView(theme: theme, number: number, title: title)
    case .group(let group):
      GroupBlockView(group: group, context: context)
    case .section(let section):
      SectionBlockView(block: section, context: context)
    case .rows(let rows):
      RowsBlockView(theme: theme, block: rows, perform: context.perform)
    case .emptyState(let empty):
      EmptyStateBlockView(theme: theme, block: empty, perform: context.perform)
    case .saveBar(let bar):
      SaveBarBlockView(theme: theme, block: bar, perform: context.perform)
    case .detail(let text):
      DetailLineView(theme: theme, text: text)
    case .fieldset(let fieldset):
      FieldsetBlockView(block: fieldset, context: context)
    case .radios(let radios):
      RadioChoicesBlockView(theme: theme, block: radios, perform: context.perform)
    case .choice(let choice):
      ChoiceCardView(theme: theme, block: choice, perform: context.perform)
    case .hint(let text):
      HintLine(theme: theme, text: text)
    case .body(let blocks):
      BlockColumn(blocks: blocks, context: context)
    }
  }
}

/// A screen's parts one under another, as the web form's card stacks its top-level `.hp-body`
/// elements: each part after the first stands `body_gap` below the one before
/// (`.hp-body{margin-top:24px}`), and the blocks inside a part are spaced by `BlockColumn`. The
/// space above the first part is the screen's (`ScreenView.bodyGap`).
struct SectionColumn: View {
  let sections: [[Block]]
  let context: BlockContext
  /// The parts are sections standing straight on the card, each its own margin below the one
  /// before (`.hp-section{margin-top:24px}`).
  var onCard = false

  var body: some View {
    VStack(alignment: .leading, spacing: .zero) {
      ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
        BlockColumn(blocks: section, context: context, onCard: onCard)
          .padding(
            .top,
            index == sections.startIndex
              ? .zero : onCard ? ResolvedTheme.Section.marginTop : SectionColumn.gap(context.theme))
      }
    }
    // Each part as tall as its blocks: spare height stays below the column, never shared out.
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// The space between two parts (`.hp-body{margin-top:24px}`, the theme's `body_gap`).
  static func gap(_ theme: ResolvedTheme) -> CGFloat {
    CGFloat(theme.metrics.spacing.bodyGap)
  }
}

/// Blocks in a column, each the space its kind takes from the one before it, as `.hp-body`
/// spaces its children (`gap:var(--hp-field-gap,18px)`), with the leads the stylesheet adds to a
/// kind (`.hp-copy{margin-top:6px}`).
struct BlockColumn: View {
  let blocks: [Block]
  let context: BlockContext
  /// The column is a section standing straight on the card, whose own margin the part's gap
  /// already is.
  var onCard = false

  var body: some View {
    VStack(alignment: .leading, spacing: .zero) {
      ForEach(Array(blocks.enumerated()), id: \.offset) { index, block in
        BlockView(block: block, context: context)
          .padding(
            .top,
            index == blocks.startIndex
              ? (onCard ? .zero : BlockColumn.lead(block))
              : BlockColumn.gap(before: block, context.theme)
          )
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  /// The space above `block` when another stands before it: the column's gap, and the margin
  /// the stylesheet gives the block's kind on top of it.
  static func gap(before block: Block, _ theme: ResolvedTheme) -> CGFloat {
    let gap = CGFloat(theme.metrics.spacing.fieldGap)

    switch block {
    case .copyBox(let copy) where copy.label == nil:
      return gap + ResolvedTheme.Copy.lead
    case .detail:
      // `.hp-section__detail{margin-top:4px}`
      return gap + ResolvedTheme.Section.detailGap
    default:
      return gap + lead(block)
    }
  }

  /// The margin a block's kind keeps above it even as a column's first block: a section's
  /// (`.hp-section{margin-top:24px}`) and the save bar's (`.hp-save-bar{margin-top:24px}`).
  static func lead(_ block: Block) -> CGFloat {
    switch block {
    case .section:
      return ResolvedTheme.Section.marginTop
    case .saveBar:
      return ResolvedTheme.SaveBar.marginTop
    default:
      return .zero
    }
  }
}

/// Where the screen scrolls to: a field, the main button, another button.
enum ScreenAnchor: Hashable {
  case field(FieldKey)
  case main
  case button(FormAction)
  case errorSummary
  /// The stretch a field's reveal shows (`RevealTarget`).
  case reveal
}

/// The passkey and provider buttons, one under another (`.hp-social`).
struct ProvidersBlockView: View {
  let theme: ResolvedTheme
  let block: ProvidersBlock
  let perform: (FormAction) -> Void

  var body: some View {
    VStack(spacing: CGFloat(theme.metrics.buttons.socialGap)) {
      ForEach(Array(block.buttons.enumerated()), id: \.offset) { _, button in
        ButtonBlockView(theme: theme, block: button, perform: perform)
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(block.accessibilityLabel)
  }
}

/// Two fields side by side, such as first and last name (`.hp-pair`); stacked on the compact
/// card, where the theme gives the pair one column, and at the accessibility text sizes.
struct PairBlockView: View {
  let first: SignupFieldBlock
  let second: SignupFieldBlock
  let context: BlockContext

  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let theme = context.theme
    let stacked =
      theme.fieldPairColumns < ResolvedTheme.Pair.columns || typeSize.isAccessibilitySize

    let column = CGFloat(theme.metrics.spacing.fieldGap)
    let row = CGFloat(theme.metrics.fields.pairGap)

    // One layout that changes shape keeps both fields the same views, so turning the phone or
    // changing the text size keeps the focus and the keyboard.
    if #available(iOS 16, macOS 13, *) {
      let layout =
        stacked
        ? AnyLayout(VStackLayout(alignment: .leading, spacing: column))
        : AnyLayout(HStackLayout(alignment: .top, spacing: row))

      layout {
        fields
      }
    } else if stacked {
      VStack(alignment: .leading, spacing: column) {
        fields
      }
    } else {
      HStack(alignment: .top, spacing: row) {
        fields
      }
    }
  }

  @ViewBuilder private var fields: some View {
    BlockView(block: .signupField(first), context: context)
    BlockView(block: .signupField(second), context: context)
  }
}

/// A part that opens and closes, such as "Can't use single sign-on?" (`.hp-other-factor`): a rule
/// above, the title in the link color, and its blocks under it while open.
struct DisclosureBlockView: View {
  let block: DisclosureBlock
  let context: BlockContext

  private var scale = FormScale()

  init(block: DisclosureBlock, context: BlockContext) {
    self.block = block
    self.context = context
  }

  var body: some View {
    let theme = context.theme
    let size = scale(theme.metrics.text.fontSize)

    VStack(alignment: .leading, spacing: .zero) {
      Button {
        context.perform(block.toggle)
      } label: {
        Text(block.title)
          .font(theme.body(size, ResolvedTheme.Weight.semibold))
          .foregroundStyle(theme.colors.link.color)
          .frame(maxWidth: .infinity, alignment: .leading)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityAddTraits(block.isOpen ? .isSelected : [])

      if block.isOpen {
        BlockColumn(blocks: block.blocks, context: context)
          .padding(.top, ResolvedTheme.Disclosure.openGap)
      }
    }
    .padding(.top, ResolvedTheme.Disclosure.paddingTop)
    .formRule(.top, width: ResolvedTheme.hairline, color: theme.colors.line)
  }
}

/// Blocks that belong together, as `.hp-group` stacks them (`gap:14px`), below a rule with
/// space under it when another group comes before (`.hp-group+.hp-group`).
struct GroupBlockView: View {
  let group: GroupBlock
  let context: BlockContext

  var body: some View {
    let theme = context.theme

    VStack(alignment: .leading, spacing: .zero) {
      ForEach(Array(group.blocks.enumerated()), id: \.offset) { index, block in
        BlockView(block: block, context: context)
          .padding(.top, index == group.blocks.startIndex ? .zero : ResolvedTheme.Group.gap)
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.top, group.ruled ? ResolvedTheme.Group.ruleGap : .zero)
    .formRule(.top, width: group.ruled ? ResolvedTheme.hairline : .zero, color: theme.colors.line)
  }
}
