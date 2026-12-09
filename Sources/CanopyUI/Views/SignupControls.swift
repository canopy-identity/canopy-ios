import SwiftUI

/// A box to tick and its label, as the web form's `checkbox` draws it: the box on the start
/// side, the label beside it with `[words](https://address)` drawn as links, the word that says
/// it may be left unticked, the hint under the label, and the refusal in a red panel around it
/// all (`.hp-check-wrap--error`).
struct CheckboxBlockView: View {
  let theme: ResolvedTheme
  let block: CheckboxBlock
  @Binding var checked: Bool

  private var scale = FormScale()

  init(theme: ResolvedTheme, block: CheckboxBlock, checked: Binding<Bool>) {
    self.theme = theme
    self.block = block
    _checked = checked
  }

  var body: some View {
    let checkbox = theme.metrics.checkbox
    let box = scale(checkbox.size)
    let size = scale(checkbox.fontSize)

    VStack(alignment: .leading, spacing: .zero) {
      HStack(alignment: .top, spacing: CGFloat(checkbox.gap)) {
        FormSymbol.image(checked ? FormSymbol.checked : FormSymbol.unchecked, size: box)
          .foregroundStyle((checked ? theme.colors.link : theme.colors.fieldBorder).color)
          .padding(.top, ResolvedTheme.Checkbox.lift)

        CheckboxLabel(theme: theme, label: block.label, optional: block.optional, size: size)
      }
      .contentShape(Rectangle())
      .onTapGesture {
        if !block.disabled {
          checked.toggle()
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(block.accessibilityLabel)
      .accessibilityHint(block.accessibilityHint ?? "")
      .accessibilityValue(block.error ?? "")
      .modifier(ToggleTraits(on: checked))
      .accessibilityAction {
        if !block.disabled {
          checked.toggle()
        }
      }

      if let hint = block.hint {
        HintLine(theme: theme, text: hint)
          .padding(.top, ResolvedTheme.Checkbox.hintGap)
          .padding(.leading, box + CGFloat(checkbox.gap))
      }

      if let error = block.error {
        FieldErrorLine(theme: theme, text: error)
          .padding(.top, CGFloat(theme.metrics.fields.errorGap))
      }

      if let locked = block.locked {
        LockedLine(theme: theme, text: locked)
          .padding(.top, CGFloat(theme.metrics.fields.hintGap))
          .padding(.leading, ResolvedTheme.Locked.checkboxInset)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .opacity(
      block.disabled && block.locked == nil
        ? ResolvedTheme.Button.disabledOpacity : ResolvedTheme.opaque
    )
    .modifier(CheckboxRefusal(theme: theme, refused: block.error != nil))
  }
}

/// The red panel around a refused checkbox (`.hp-check-wrap--error`).
struct CheckboxRefusal: ViewModifier {
  let theme: ResolvedTheme
  let refused: Bool

  func body(content: Content) -> some View {
    if refused {
      content
        .padding(ResolvedTheme.Checkbox.errorPadding)
        .background(
          RoundedRectangle(cornerRadius: theme.radius.control, style: .continuous)
            .fill(theme.colors.red.tint.color)
        )
        .overlay(
          RoundedRectangle(cornerRadius: theme.radius.control, style: .continuous)
            .strokeBorder(theme.colors.error.color, lineWidth: ResolvedTheme.hairline)
        )
    } else {
      content
    }
  }
}

/// A checkbox's label: its words, any `[words](https://address)` as a link that opens in the
/// browser, and the word that says it may be left unticked.
struct CheckboxLabel: View {
  let theme: ResolvedTheme
  let label: String
  let optional: String?
  let size: CGFloat

  var body: some View {
    var text = Text(CheckboxLabel.attributed(label, link: theme.colors.link))
      .font(theme.body(size))
      .foregroundColor(theme.colors.text.color)

    if let optional {
      text =
        text + Text(" ")
        + Text(optional).font(theme.body(size)).foregroundColor(theme.colors.textMuted.color)
    }

    return
      text
      .lineSpacing(ResolvedTheme.lineSpacing(size: size, lineHeight: theme.metrics.text.lineHeight))
      .fixedSize(horizontal: false, vertical: true)
  }

  /// `label` with each `[words](address)` whose address is an `https` one as a link, as the web
  /// form's `labelParts` reads it; any other is left as written.
  static func attributed(_ label: String, link: ThemeColor) -> AttributedString {
    var result = AttributedString()
    let whole = label as NSString
    var from = Int.zero

    let matches =
      labelLink?.matches(in: label, range: NSRange(location: .zero, length: whole.length)) ?? []

    for match in matches {
      let words = whole.substring(with: match.range(at: 1))
      let address = whole.substring(with: match.range(at: 2))

      result += AttributedString(
        whole.substring(with: NSRange(location: from, length: match.range.location - from)))

      if let url = URL(string: address), url.scheme == "https", url.host != nil {
        var part = AttributedString(words)

        part.link = url
        part.foregroundColor = link.color
        part.underlineStyle = .single
        result += part
      } else {
        result += AttributedString(whole.substring(with: match.range))
      }

      from = match.range.location + match.range.length
    }

    result += AttributedString(whole.substring(from: from))

    return result
  }
}

/// `[words](address)`, as a checkbox's label writes a link (the web form's `LABEL_LINK`).
private let labelLink = try? NSRegularExpression(pattern: #"\[([^\[\]]+)\]\(([^()\s]+)\)"#)

/// A dropdown in a field's frame (`selectField`): the choice made, or the placeholder in the
/// muted color, with the chevron on the end side; pressing it lists the choices.
struct ChoiceBlockView: View {
  let theme: ResolvedTheme
  let block: SignupFieldBlock
  let choices: [ChoiceOption]
  let placeholder: String
  @Binding var value: String

  private var scale = FormScale()

  init(
    theme: ResolvedTheme, block: SignupFieldBlock, choices: [ChoiceOption], placeholder: String,
    value: Binding<String>
  ) {
    self.theme = theme
    self.block = block
    self.choices = choices
    self.placeholder = placeholder
    _value = value
  }

  var body: some View {
    let fields = theme.metrics.fields
    let size = scale(fields.fontSize)
    let chosen = choices.first { $0.value == value }

    FieldFrame(
      theme: theme, label: block.label, optional: block.optional, hint: block.hint,
      error: block.error, note: block.note, perform: { _ in },
      box: {
        Menu {
          Picker(block.label, selection: $value) {
            ForEach(choices, id: \.value) { choice in
              Text(choice.label).tag(choice.value)
            }
          }
        } label: {
          HStack(spacing: CGFloat(fields.paddingInline)) {
            Text(chosen?.label ?? placeholder)
              .font(theme.body(size))
              .foregroundStyle((chosen == nil ? theme.colors.textMuted : theme.colors.text).color)
              .lineLimit(ResolvedTheme.Field.choiceLines)
              .frame(maxWidth: .infinity, alignment: .leading)

            FormSymbol.image(FormSymbol.chevronDown, size: scale(ResolvedTheme.Field.chevronSize))
              .foregroundStyle(theme.colors.textMuted.color)
          }
          .padding(.vertical, CGFloat(fields.paddingBlock))
          .padding(.horizontal, CGFloat(fields.paddingInline))
          .contentShape(Rectangle())
        }
        .disabled(block.disabled)
        .modifier(FieldBox(theme: theme, state: FieldBoxState(refused: block.error != nil)))
        .accessibilityLabel(block.accessibilityLabel)
        .accessibilityValue(chosen?.label ?? placeholder)
        .accessibilityHint(block.accessibilityHint ?? "")
      })
  }
}

/// Several lines of text in a field's frame (`textArea`), with its count always under it when it
/// takes a most.
struct LongTextBlockView: View {
  let theme: ResolvedTheme
  let block: SignupFieldBlock
  @Binding var text: String
  let focus: FocusState<FieldKey?>.Binding

  private var scale = FormScale()

  init(
    theme: ResolvedTheme, block: SignupFieldBlock, text: Binding<String>,
    focus: FocusState<FieldKey?>.Binding
  ) {
    self.theme = theme
    self.block = block
    _text = text
    self.focus = focus
  }

  var body: some View {
    let fields = theme.metrics.fields
    let size = scale(fields.fontSize)
    let count = block.count.map {
      AnyView(CharacterCountView(theme: theme, count: $0, length: text.count))
    }

    FieldFrame(
      theme: theme, label: block.label, optional: block.optional, hint: block.hint,
      error: block.error, note: block.note, count: count, locked: block.locked,
      perform: { _ in },
      box: {
        TextEditor(text: $text)
          .font(theme.body(size))
          .lineSpacing(
            ResolvedTheme.lineSpacing(
              size: size, lineHeight: ResolvedTheme.Field.longTextLineHeight)
          )
          .foregroundStyle(theme.colors.text.color)
          .modifier(ClearTextEditorBackground())
          .padding(.vertical, CGFloat(fields.paddingBlock))
          .padding(.horizontal, CGFloat(fields.paddingInline))
          // A text box keeps its height and scrolls what passes it, as a textarea does
          // (`.hp-input textarea{min-height:100px}`).
          .frame(height: scale(ResolvedTheme.Field.longTextMinHeight))
          .focused(focus, equals: block.key)
          .disabled(block.disabled || block.readOnly)
          .modifier(TextRole(role: block.role))
          .modifier(FieldWritingModifier(role: block.role, mono: false))
          .modifier(
            FieldBox(
              theme: theme,
              state: FieldBoxState(
                focused: focus.wrappedValue == block.key, refused: block.error != nil,
                readOnly: block.readOnly),
              minHeight: scale(ResolvedTheme.Field.longTextMinHeight))
          )
          .accessibilityLabel(block.accessibilityLabel)
          .accessibilityHint(block.accessibilityHint ?? "")
          .accessibilityValue(block.error ?? "")
      })
  }
}

/// One of the Environment's sign-up fields, drawn as its control: a line or a number as a text
/// field, several lines, a dropdown or a checkbox.
struct SignupFieldBlockView: View {
  let theme: ResolvedTheme
  let block: SignupFieldBlock
  @Binding var fields: FormFields
  let focus: FocusState<FieldKey?>.Binding
  let onReturn: FieldReturn
  let perform: (FormAction) -> Void

  var body: some View {
    switch block.control {
    case .text, .number:
      TextFieldBlockView(
        theme: theme, block: block.asField, text: text, focus: focus, onReturn: onReturn,
        perform: perform)
    case .longText:
      LongTextBlockView(theme: theme, block: block, text: text, focus: focus)
    case .dropdown(let choices, let placeholder):
      ChoiceBlockView(
        theme: theme, block: block, choices: choices, placeholder: placeholder, value: text)
    case .checkbox:
      CheckboxBlockView(
        theme: theme, block: block.asCheckbox,
        checked: block.readOnly
          ? .constant(block.shown == FormFields.ticked) : $fields[check: block.key])
    }
  }

  /// What the control edits; a read-only field shows its value and takes nothing.
  private var text: Binding<String> {
    block.readOnly ? .constant(block.shown ?? "") : $fields[text: block.key]
  }
}

extension SignupFieldBlock {
  /// The field a line or a number is drawn as.
  var asField: FieldBlock {
    FieldBlock(
      key: key, role: role, label: label, hint: hint, note: note, error: error, optional: optional,
      readOnly: readOnly, disabled: disabled, maxLength: maxLength, count: count, locked: locked,
      accessibilityLabel: accessibilityLabel, accessibilityHint: accessibilityHint)
  }

  /// The checkbox a box to tick is drawn as.
  var asCheckbox: CheckboxBlock {
    CheckboxBlock(
      key: key, label: label, hint: hint, error: error, optional: optional, required: required,
      disabled: disabled || readOnly, locked: locked, accessibilityLabel: accessibilityLabel,
      accessibilityHint: accessibilityHint)
  }
}
