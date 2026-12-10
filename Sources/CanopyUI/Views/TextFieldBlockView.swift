import SwiftUI

/// What Return does on a field: move to the next field of its form, or press its form's action.
struct FieldReturn {
  /// The field Return moves to; `nil` on its form's last field.
  var next: FieldKey?
  /// The action Return presses on the last field.
  var submit: FormAction?
}

/// One line of text in a field's frame, as the web form's `field` draws it: the label above, the
/// hint under it, the box, then the refusal, the line after it and the link under it. The role
/// decides the keyboard, what the device offers to fill it with, capitals and corrections; a
/// password has Show and Hide; Return moves to the next field and presses the form's action on
/// the last. A code is drawn by `CodeFieldBlockView`, which wears this one in monospace.
struct TextFieldBlockView: View {
  let theme: ResolvedTheme
  let block: FieldBlock
  @Binding var text: String
  let focus: FocusState<FieldKey?>.Binding
  let onReturn: FieldReturn
  let perform: (FormAction) -> Void
  /// Set in monospace with the code's letter spacing (`.hp-input--mono`).
  var mono = false

  @State private var revealed = false
  private var scale = FormScale()

  init(
    theme: ResolvedTheme, block: FieldBlock, text: Binding<String>,
    focus: FocusState<FieldKey?>.Binding, onReturn: FieldReturn,
    perform: @escaping (FormAction) -> Void, mono: Bool = false
  ) {
    self.theme = theme
    self.block = block
    _text = text
    self.focus = focus
    self.onReturn = onReturn
    self.perform = perform
    self.mono = mono
  }

  private var focused: Bool {
    focus.wrappedValue == block.key
  }

  /// The count shows for a field that takes a most, while focused or near the most, as the web
  /// form's counter does.
  private var showsCount: Bool {
    guard let count = block.count else {
      return false
    }

    return focused || Double(text.count) > Double(count.max) * ResolvedTheme.Field.countShownFrom
  }

  var body: some View {
    FieldFrame(
      theme: theme, label: block.label, optional: block.optional, hint: block.hint,
      error: block.error, note: block.note, locked: block.locked, under: block.under,
      perform: perform
    ) {
      HStack(spacing: .zero) {
        control

        if showsCount, let count = block.count {
          CharacterCountView(theme: theme, count: count, length: text.count)
            .padding(.trailing, CGFloat(theme.metrics.fields.paddingInline))
        }

        if let reveal = block.reveal {
          revealButton(reveal)
        }
      }
      // The box is as tall as what it holds, never the space the column has to spare.
      .fixedSize(horizontal: false, vertical: true)
      .modifier(
        FieldBox(
          theme: theme,
          state: FieldBoxState(
            focused: focused, refused: block.error != nil, readOnly: block.readOnly)))
    }
  }

  @ViewBuilder private var control: some View {
    let fields = theme.metrics.fields
    let size = scale(fields.fontSize)
    // A field shows a placeholder only where the web form writes one (the work email): with no
    // prompt, a system text field would show its title there, which for a code would be drawn
    // with the code's letter spacing.
    let prompt = Text(block.placeholder ?? "").foregroundColor(theme.colors.textMuted.color)

    Group {
      if block.role.secure && !revealed {
        SecureField(block.label, text: limited, prompt: prompt)
      } else {
        TextField(block.label, text: limited, prompt: prompt)
      }
    }
    .font(mono ? theme.mono(size) : theme.body(size))
    .modifier(ControlTracking(tracking: mono ? size * CGFloat(fields.codeLetterSpacing) : .zero))
    .foregroundStyle((block.readOnly ? theme.colors.textSecondary : theme.colors.text).color)
    .padding(.vertical, CGFloat(fields.paddingBlock))
    .padding(.horizontal, CGFloat(fields.paddingInline))
    .focused(focus, equals: block.key)
    .disabled(block.disabled || block.readOnly)
    .modifier(TextRole(role: block.role))
    .submitLabel(onReturn.next == nil ? .go : .next)
    .onSubmit(pressReturn)
    .modifier(FieldWritingModifier(role: block.role, mono: mono))
    .accessibilityLabel(block.accessibilityLabel)
    .accessibilityHint(block.accessibilityHint ?? "")
    .accessibilityValue(block.error ?? "")
  }

  /// The typed text, cut to the most a code takes.
  private var limited: Binding<String> {
    guard let most = block.maxLength else {
      return $text
    }

    return Binding(
      get: { text },
      set: { text = String($0.prefix(most)) }
    )
  }

  private func pressReturn() {
    if let next = onReturn.next {
      focus.wrappedValue = next
    } else if let submit = onReturn.submit {
      perform(submit)
    }
  }

  private func revealButton(_ reveal: RevealControl) -> some View {
    let size = scale(ResolvedTheme.Field.revealFontSize)

    return Button {
      revealed.toggle()
      // The field drawn in place of the other keeps the reader in it.
      focus.wrappedValue = block.key
    } label: {
      Text(revealed ? reveal.hide : reveal.show)
        .font(theme.body(size, ResolvedTheme.Weight.semibold))
        .foregroundStyle(theme.colors.link.color)
        .padding(.horizontal, ResolvedTheme.Field.revealPaddingInline)
        .frame(minHeight: scale(theme.metrics.fields.height))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .disabled(block.disabled)
    .accessibilityAddTraits(revealed ? .isSelected : [])
  }
}

/// The keyboard, the suggestions, capitals and corrections a field's role asks for.
struct TextRole: ViewModifier {
  let role: FieldRole

  func body(content: Content) -> some View {
    #if canImport(UIKit)
      content
        .keyboardType(keyboard)
        .textContentType(contentType)
        .textInputAutocapitalization(capitalization)
        .autocorrectionDisabled(!role.autocorrects)
    #else
      content
        .autocorrectionDisabled(!role.autocorrects)
    #endif
  }

  #if canImport(UIKit)
    private var keyboard: UIKeyboardType {
      switch role.keyboard {
      case .email:
        return .emailAddress
      case .numberPad:
        return .numberPad
      case .decimalPad:
        return .decimalPad
      case .ascii:
        return .asciiCapable
      case .standard:
        return .default
      }
    }

    private var contentType: UITextContentType? {
      switch role.contentType {
      case .username:
        return .username
      case .emailAddress:
        return .emailAddress
      case .password:
        return .password
      case .newPassword:
        return .newPassword
      case .oneTimeCode:
        return .oneTimeCode
      case .givenName:
        return .givenName
      case .familyName:
        return .familyName
      case nil:
        return nil
      }
    }

    private var capitalization: TextInputAutocapitalization {
      switch role.capitalization {
      case .never:
        return role == .recoveryCode ? .characters : .never
      case .words:
        return .words
      case .sentences:
        return .sentences
      }
    }
  #endif
}
