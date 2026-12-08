import SwiftUI

/// A button, as `.hp-button` draws it: the primary fill, the secondary outline, or a passkey or
/// provider button with its mark on the start side (`.hp-button--social`). While its request is
/// out it shows the spinner and what it is doing; while any request is out no button can be
/// pressed, and each is dimmed as the web form's disabled buttons are.
struct ButtonBlockView: View {
  let theme: ResolvedTheme
  let block: ButtonBlock
  let perform: (FormAction) -> Void

  /// The button did its work a moment ago, and says so.
  @State private var done = false

  private var scale = FormScale()

  init(theme: ResolvedTheme, block: ButtonBlock, perform: @escaping (FormAction) -> Void) {
    self.theme = theme
    self.block = block
    self.perform = perform
  }

  var body: some View {
    control
      .buttonStyle(FormButtonStyle(theme: theme, style: block.style))
      .disabled(block.disabled || block.busy)
      .opacity(
        block.disabled || block.busy ? ResolvedTheme.Button.disabledOpacity : ResolvedTheme.opaque
      )
      .accessibilityLabel(
        block.busy
          ? (block.busyLabel ?? block.accessibilityLabel)
          : done ? (block.doneLabel ?? block.accessibilityLabel) : block.accessibilityLabel
      )
      .accessibilityHint(block.accessibilityHint ?? "")
      .accessibilityAddTraits(block.busy ? .updatesFrequently : [])
  }

  /// A button that shares draws the system's share link where there is one; the form presents
  /// the share sheet itself on iOS 15.
  @ViewBuilder private var control: some View {
    if case .share(let text) = block.action, #available(iOS 16, macOS 13, *) {
      ShareLink(item: text) {
        label
      }
    } else {
      Button {
        perform(block.action)

        if let doneLabel = block.doneLabel {
          done = true
          FormAnnouncer.announce(doneLabel)
        }
      } label: {
        label
      }
      .task(id: done) {
        guard done else {
          return
        }

        try? await Task.sleep(nanoseconds: ResolvedTheme.Copy.copiedFor)

        if !Task.isCancelled {
          done = false
        }
      }
    }
  }

  @ViewBuilder private var label: some View {
    let buttons = theme.metrics.buttons

    if block.busy {
      HStack(spacing: CGFloat(buttons.gap)) {
        FormSpinner(size: scale(ResolvedTheme.Button.spinnerSize))
        words(block.busyLabel ?? block.label)
      }
    } else if block.style == .social {
      // The mark, the words centred, and a column as wide as the mark on the end side.
      let mark = scale(buttons.socialIconSize)

      HStack(spacing: CGFloat(buttons.socialIconGap)) {
        ProviderMarkView(mark: block.mark ?? .generic, size: mark, color: theme.colors.text)
        words(block.label, lineHeight: ResolvedTheme.Button.socialLineHeight)
          .frame(maxWidth: .infinity)
        Color.clear
          .frame(width: mark, height: mark)
      }
    } else if done, let doneLabel = block.doneLabel {
      HStack(spacing: CGFloat(buttons.gap)) {
        FormSymbol.image(FormSymbol.tick, size: scale(buttons.iconSize))
        words(doneLabel)
      }
    } else {
      HStack(spacing: CGFloat(buttons.gap)) {
        if let icon = block.icon {
          FormSymbol.image(icon, size: scale(buttons.iconSize))
        }

        words(block.label)
      }
    }
  }

  private func words(_ text: String, lineHeight: Double? = nil) -> some View {
    let buttons = theme.metrics.buttons
    let size = scale(buttons.fontSize)

    return Text(text)
      .font(theme.body(size, buttons.fontWeight))
      .lineSpacing(
        ResolvedTheme.lineSpacing(
          size: size, lineHeight: lineHeight ?? theme.metrics.text.lineHeight)
      )
      .multilineTextAlignment(.center)
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// How a form button is drawn in each state: the theme's fill, label color and edge for its
/// style, and the pressed fill (the web's hover) while held.
struct FormButtonStyle: SwiftUI.ButtonStyle {
  let theme: ResolvedTheme
  let style: CanopyUI.ButtonStyle

  private var scale = FormScale()

  init(theme: ResolvedTheme, style: CanopyUI.ButtonStyle) {
    self.theme = theme
    self.style = style
  }

  func makeBody(configuration: Configuration) -> some View {
    let buttons = theme.metrics.buttons
    let colors = theme.colors
    let pressed = configuration.isPressed
    let fill: ThemeColor
    let text: ThemeColor
    let edge: ThemeColor?

    switch style {
    case .primary:
      fill = pressed ? colors.buttonPressed : colors.button
      text = colors.buttonText
      edge = nil
    case .secondary:
      fill = pressed ? colors.tint : colors.surface
      text = colors.text
      edge = pressed ? colors.link : colors.fieldBorder
    case .social:
      fill = pressed ? colors.surface2 : colors.surface
      text = colors.text
      edge = pressed ? colors.textSecondary : colors.fieldBorder
    }

    return configuration.label
      .foregroundStyle(text.color)
      .padding(.vertical, CGFloat(buttons.paddingBlock))
      .padding(.horizontal, CGFloat(buttons.paddingInline))
      .frame(maxWidth: .infinity, minHeight: scale(buttons.height))
      .background(
        RoundedRectangle(cornerRadius: theme.radius.control, style: .continuous)
          .fill(fill.color)
      )
      .overlay {
        if let edge {
          RoundedRectangle(cornerRadius: theme.radius.control, style: .continuous)
            .strokeBorder(edge.color, lineWidth: CGFloat(buttons.borderWidth))
        }
      }
      .contentShape(RoundedRectangle(cornerRadius: theme.radius.control, style: .continuous))
  }
}

/// The ring that turns while a request is out (`.hp-spinner`): all of a circle but its end
/// side, in the text's color, slower when the reader asks for less motion.
struct FormSpinner: View {
  let size: CGFloat

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var turning = false

  var body: some View {
    Circle()
      .trim(from: .zero, to: ResolvedTheme.Button.spinnerArc)
      .stroke(style: StrokeStyle(lineWidth: ResolvedTheme.Button.spinnerLineWidth, lineCap: .butt))
      .frame(width: size, height: size)
      .rotationEffect(.degrees(turning ? ResolvedTheme.Button.fullTurn : .zero))
      .animation(
        .linear(
          duration: reduceMotion
            ? ResolvedTheme.Button.spinnerTurnReduced : ResolvedTheme.Button.spinnerTurn
        )
        .repeatForever(autoreverses: false),
        value: turning
      )
      .onAppear {
        turning = true
      }
      // It turns clockwise in every language, as the web form's does.
      .modifier(GlyphDirection(pointsAlongLine: false))
      .accessibilityHidden(true)
  }
}

/// Buttons of equal weight side by side, each as wide as the others (`.hp-actions{gap:8px}`,
/// `.hp-actions .hp-button{flex:1}`); one under another, the same gap apart, where a row is too
/// narrow for their words.
struct ActionsBlockView: View {
  let theme: ResolvedTheme
  let buttons: [ButtonBlock]
  let perform: (FormAction) -> Void

  var body: some View {
    if #available(iOS 16, macOS 13, *) {
      ViewThatFits(in: .horizontal) {
        row
        column
      }
    } else {
      row
    }
  }

  private var row: some View {
    HStack(spacing: ResolvedTheme.Actions.gap) {
      ForEach(Array(buttons.enumerated()), id: \.offset) { _, button in
        ButtonBlockView(theme: theme, block: button, perform: perform)
          .frame(maxWidth: .infinity)
      }
    }
  }

  private var column: some View {
    VStack(spacing: ResolvedTheme.Actions.gap) {
      ForEach(Array(buttons.enumerated()), id: \.offset) { _, button in
        ButtonBlockView(theme: theme, block: button, perform: perform)
      }
    }
  }
}
