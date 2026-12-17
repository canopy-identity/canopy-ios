import SwiftUI

/// A value shown in full with its Copy control, as `.hp-copy` draws it: the value in the
/// monospaced face on the second surface, and the control on the end side, which says the value
/// was copied for as long as the web form's does. The value reads left to right in every
/// language (`.hp-copy code{direction:ltr}`). It is a secret (an authenticator app's key), so it
/// is hidden while the app is not active (`secretValue()`).
struct CopyBoxBlockView: View {
  let theme: ResolvedTheme
  let block: CopyBoxBlock
  let perform: (FormAction) -> Void

  @State private var copied = false

  private var scale = FormScale()

  init(theme: ResolvedTheme, block: CopyBoxBlock, perform: @escaping (FormAction) -> Void) {
    self.theme = theme
    self.block = block
    self.perform = perform
  }

  var body: some View {
    if let label = block.label {
      // The line that names the value, as `.hp-label`, and the box under it
      // (`.hp-copy{margin-top:6px}`).
      VStack(alignment: .leading, spacing: .zero) {
        FieldLabel(theme: theme, label: label, spoken: true)
        box
          .padding(.top, ResolvedTheme.Copy.lead)
      }
    } else {
      box
    }
  }

  private var box: some View {
    let codes = theme.metrics.codes
    let size = scale(codes.keyFontSize)
    let colors = theme.colors

    return HStack(spacing: .zero) {
      Text(block.value)
        .font(theme.mono(size))
        .tracking(size * CGFloat(codes.keyLetterSpacing))
        .foregroundStyle(colors.text.color)
        .fixedSize(horizontal: false, vertical: true)
        .secretValue()
        .padding(.vertical, CGFloat(codes.keyPaddingBlock))
        .padding(.horizontal, CGFloat(codes.keyPaddingInline))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(colors.surface2.color)
        .environment(\.layoutDirection, .leftToRight)
        .textSelection(.enabled)

      Button(action: copy) {
        HStack(spacing: ResolvedTheme.Copy.buttonGap) {
          FormSymbol.image(
            copied ? FormSymbol.tick : FormSymbol.name(.copy),
            size: scale(ResolvedTheme.Copy.iconSize))
          Text(copied ? block.copied : block.copy)
            .font(
              theme.body(scale(ResolvedTheme.Copy.buttonFontSize), ResolvedTheme.Weight.semibold))
        }
        .foregroundStyle(colors.link.color)
        .padding(.horizontal, ResolvedTheme.Copy.buttonPaddingInline)
        .frame(maxHeight: .infinity)
        .background(colors.surface.color)
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .formRule(.leading, width: ResolvedTheme.hairline, color: colors.fieldBorder)
      .accessibilityLabel(copied ? block.copied : block.copy)
    }
    .fixedSize(horizontal: false, vertical: true)
    .clipShape(RoundedRectangle(cornerRadius: theme.radius.control, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: theme.radius.control, style: .continuous)
        .strokeBorder(colors.fieldBorder.color, lineWidth: ResolvedTheme.hairline)
    )
    .task(id: copied) {
      guard copied else {
        return
      }

      try? await Task.sleep(nanoseconds: ResolvedTheme.Copy.copiedFor)

      if !Task.isCancelled {
        copied = false
      }
    }
  }

  private func copy() {
    perform(.copy(block.value))
    copied = true
    FormAnnouncer.announce(block.copied)
  }
}

/// Codes in a grid, such as the recovery codes, as `.hp-codes` lists them: the theme's columns,
/// each code centred on one line in the monospaced face, in a panel on the second surface. The
/// codes read left to right in every language (`.hp-codes{direction:ltr}`), and are hidden while
/// the app is not active (`secretValue()`).
struct CodeGridBlockView: View {
  let theme: ResolvedTheme
  let block: CodeGridBlock

  private var scale = FormScale()

  init(theme: ResolvedTheme, block: CodeGridBlock) {
    self.theme = theme
    self.block = block
  }

  var body: some View {
    let codes = theme.metrics.codes
    let size = scale(theme.codesFontSize)
    let columns = Array(
      repeating: GridItem(.flexible(), spacing: CGFloat(codes.columnGap)),
      count: max(theme.codesColumns, ResolvedTheme.Codes.leastColumns))

    LazyVGrid(columns: columns, spacing: CGFloat(codes.rowGap)) {
      ForEach(Array(block.codes.enumerated()), id: \.offset) { _, code in
        Text(code)
          .font(theme.mono(size))
          .monospacedDigit()
          .tracking(size * theme.codesLetterSpacing)
          .lineLimit(ResolvedTheme.Codes.lines)
          .minimumScaleFactor(ResolvedTheme.Codes.leastScale)
          .frame(maxWidth: .infinity)
      }
    }
    .secretValue()
    .foregroundStyle(theme.colors.text.color)
    .padding(.vertical, theme.codesPaddingBlock)
    .padding(.horizontal, theme.codesPaddingInline)
    .formPanel(fill: theme.colors.surface2, line: theme.colors.line, radius: theme.radius.panel)
    .environment(\.layoutDirection, .leftToRight)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(block.accessibilityLabel)
  }
}
