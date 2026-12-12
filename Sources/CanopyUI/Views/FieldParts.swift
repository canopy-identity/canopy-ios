import SwiftUI

/// What a field's box shows about it, which decides its edge.
struct FieldBoxState: Equatable {
  var focused = false
  var refused = false
  var readOnly = false
}

/// The box a field's control stands in, as `.hp-input` draws it: the field's ground inside its
/// border, at least the field's height, the focus ring and halo while focused
/// (`.hp-input:focus-within`), the refusal's edge when refused (`.hp-input--error`), and the quiet
/// ground of a read-only field (`.hp-input--readonly`). Every field kind draws its control in it.
struct FieldBox: ViewModifier {
  let theme: ResolvedTheme
  let state: FieldBoxState
  /// The least height: the field's own, or more for several lines.
  var minHeight: CGFloat?

  private var scale = FormScale()

  init(theme: ResolvedTheme, state: FieldBoxState, minHeight: CGFloat? = nil) {
    self.theme = theme
    self.state = state
    self.minHeight = minHeight
  }

  func body(content: Content) -> some View {
    let fields = theme.metrics.fields
    let radius = theme.radius.control
    let colors = theme.colors
    let ring = CGFloat(fields.focusRingWidth)
    let halo = CGFloat(fields.focusHaloWidth)
    let edge: ThemeColor =
      state.refused
      ? colors.error
      : state.focused ? colors.focus : state.readOnly ? colors.line : colors.fieldBorder

    content
      .frame(minHeight: minHeight ?? scale(fields.height))
      .background(
        RoundedRectangle(cornerRadius: radius, style: .continuous)
          .fill((state.readOnly ? colors.surface2 : colors.fieldBackground).color)
      )
      .background {
        if state.focused && !state.refused {
          RoundedRectangle(cornerRadius: radius + halo, style: .continuous)
            .fill(colors.tintStrong.color)
            .padding(-halo)
        }
      }
      .overlay(
        RoundedRectangle(cornerRadius: radius, style: .continuous)
          .strokeBorder(edge.color, lineWidth: CGFloat(fields.borderWidth))
      )
      .overlay {
        if state.focused || state.refused {
          RoundedRectangle(cornerRadius: radius + ring, style: .continuous)
            .strokeBorder(edge.color, lineWidth: ring)
            .padding(-ring)
        }
      }
  }
}

/// A field's frame, as `.hp-field` lays it out: the label (with the word that says it may be left
/// empty), the hint under it, the control's box, the refusal, the line after the field, and the
/// link under it on the end side. Every field kind draws in it, so each spaces its parts alike.
struct FieldFrame<Box: View>: View {
  let theme: ResolvedTheme
  let label: String
  var optional: String?
  var hint: String?
  var error: String?
  var note: String?
  /// A count under the box, for several lines of text (`.hp-count-row`).
  var count: AnyView?
  /// The line saying who may change a field the person may not (`.hp-locked`).
  var locked: String?
  var under: LinkBlock?
  let perform: (FormAction) -> Void
  @ViewBuilder let box: () -> Box

  @Environment(\.revealField) private var revealField
  private var scale = FormScale()

  init(
    theme: ResolvedTheme, label: String, optional: String? = nil, hint: String? = nil,
    error: String? = nil, note: String? = nil, count: AnyView? = nil, locked: String? = nil,
    under: LinkBlock? = nil, perform: @escaping (FormAction) -> Void,
    @ViewBuilder box: @escaping () -> Box
  ) {
    self.theme = theme
    self.label = label
    self.optional = optional
    self.hint = hint
    self.error = error
    self.note = note
    self.count = count
    self.locked = locked
    self.under = under
    self.perform = perform
    self.box = box
  }

  var body: some View {
    let fields = theme.metrics.fields

    VStack(alignment: .leading, spacing: .zero) {
      FieldLabel(theme: theme, label: label, optional: optional)

      if let hint {
        HintLine(theme: theme, text: hint)
          .padding(.top, CGFloat(fields.hintGap))
      }

      box()
        .revealFrame(revealField.map(RevealPart.box))
        .padding(.top, CGFloat(fields.labelGap))

      if let error {
        FieldErrorLine(theme: theme, text: error)
          .revealFrame(revealField.map(RevealPart.error))
          .padding(.top, CGFloat(fields.errorGap))
      }

      if let count {
        HStack {
          Spacer(minLength: .zero)
          count
        }
        .padding(.top, ResolvedTheme.Field.countGap)
      }

      if let note {
        HintLine(theme: theme, text: note)
          .padding(.top, CGFloat(fields.hintGap))
      }

      if let locked {
        LockedLine(theme: theme, text: locked)
          .padding(.top, CGFloat(fields.hintGap))
      }

      if let under {
        HStack {
          Spacer(minLength: .zero)
          LinkBlockView(
            theme: theme, link: under, size: ResolvedTheme.Field.underFontSize, perform: perform)
        }
        .padding(.top, ResolvedTheme.Field.underGap)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

/// A field's label and, after it, the word that says it may be left empty (`.hp-label`,
/// `.hp-optional`).
struct FieldLabel: View {
  let theme: ResolvedTheme
  let label: String
  var optional: String?
  /// Read by a screen reader as its own line, where no control speaks it as its name.
  var spoken = false

  private var scale = FormScale()

  init(theme: ResolvedTheme, label: String, optional: String? = nil, spoken: Bool = false) {
    self.theme = theme
    self.label = label
    self.optional = optional
    self.spoken = spoken
  }

  var body: some View {
    let fields = theme.metrics.fields
    let size = scale(fields.labelFontSize)
    var words = Text(label).font(theme.body(size, fields.labelFontWeight))
      .foregroundColor(theme.colors.text.color)

    if let optional {
      words =
        words + Text(" ")
        + Text(optional).font(theme.body(size, ResolvedTheme.Weight.regular))
        .foregroundColor(theme.colors.textMuted.color)
    }

    return
      words
      .lineSpacing(ResolvedTheme.lineSpacing(size: size, lineHeight: theme.metrics.text.lineHeight))
      .fixedSize(horizontal: false, vertical: true)
      .accessibilityHidden(!spoken)
  }
}

/// A line of help in the muted color (`.hp-hint`).
struct HintLine: View {
  let theme: ResolvedTheme
  let text: String

  private var scale = FormScale()

  init(theme: ResolvedTheme, text: String) {
    self.theme = theme
    self.text = text
  }

  var body: some View {
    let size = scale(theme.metrics.fields.hintFontSize)

    Text(text)
      .formText(
        theme.body(size), size: size, color: theme.colors.textMuted,
        lineHeight: theme.metrics.text.lineHeight
      )
      .fixedSize(horizontal: false, vertical: true)
  }
}

/// The line under a field the person may not change, saying who may, after the lock
/// (`.hp-hint.hp-locked`).
struct LockedLine: View {
  let theme: ResolvedTheme
  let text: String

  private var scale = FormScale()

  init(theme: ResolvedTheme, text: String) {
    self.theme = theme
    self.text = text
  }

  var body: some View {
    let size = scale(theme.metrics.fields.hintFontSize)

    HStack(alignment: .top, spacing: ResolvedTheme.Locked.gap) {
      FormSymbol.image(.lock, size: scale(ResolvedTheme.Locked.iconSize))
        .padding(.top, ResolvedTheme.Locked.iconLift)

      Text(text)
        .formText(
          theme.body(size), size: size, color: theme.colors.textMuted,
          lineHeight: theme.metrics.text.lineHeight
        )
        .fixedSize(horizontal: false, vertical: true)
    }
    .foregroundStyle(theme.colors.textMuted.color)
  }
}

/// A field's refusal, with its mark (`.hp-field-error`).
struct FieldErrorLine: View {
  let theme: ResolvedTheme
  let text: String

  private var scale = FormScale()

  init(theme: ResolvedTheme, text: String) {
    self.theme = theme
    self.text = text
  }

  var body: some View {
    let fields = theme.metrics.fields
    let size = scale(fields.errorFontSize)

    HStack(alignment: .top, spacing: ResolvedTheme.Field.errorIconGap) {
      FormSymbol.image(FormSymbol.fieldError, size: scale(fields.errorIconSize))
        .padding(.top, ResolvedTheme.Field.errorIconLift)

      Text(text)
        .formText(
          theme.body(size, fields.errorFontWeight), size: size, color: theme.colors.error,
          lineHeight: theme.metrics.text.lineHeight
        )
        .fixedSize(horizontal: false, vertical: true)
    }
    .foregroundStyle(theme.colors.error.color)
  }
}

/// How many characters are typed of the most a field takes (`.hp-count`), in the refusal's color
/// past it.
struct CharacterCountView: View {
  let theme: ResolvedTheme
  let count: CharacterCount
  let length: Int

  private var scale = FormScale()

  init(theme: ResolvedTheme, count: CharacterCount, length: Int) {
    self.theme = theme
    self.count = count
    self.length = length
  }

  var body: some View {
    let over = length > count.max
    let size = scale(ResolvedTheme.Field.countFontSize)

    Text("\(length)/\(count.max)")
      .font(theme.body(size, over ? ResolvedTheme.Weight.semibold : ResolvedTheme.Weight.regular))
      .monospacedDigit()
      .foregroundStyle((over ? theme.colors.error : theme.colors.textMuted).color)
      .accessibilityHidden(true)
  }
}

/// Which way a field's text reads and which side it stands on, as the stylesheet sets them:
/// codes (`.hp-input--mono input`) read left to right from the left in every language; an
/// address (`input[type=email]`, which the username and email roles are) reads left to right
/// and, in a right-to-left form, stands on the right (`:dir(rtl){text-align:end}`); every other
/// field, a password included, follows the form, on its start side.
struct FieldWriting: Equatable {
  /// The direction the typed text reads in.
  let direction: LayoutDirection
  /// Whether the text stands on the right edge of its box.
  let right: Bool

  static func of(role: FieldRole, mono: Bool, in form: LayoutDirection) -> FieldWriting {
    if mono {
      return FieldWriting(direction: .leftToRight, right: false)
    }

    if role == .username || role == .email {
      return FieldWriting(direction: .leftToRight, right: form == .rightToLeft)
    }

    return FieldWriting(direction: form, right: form == .rightToLeft)
  }
}

/// Sets a text control's side from `FieldWriting`, on the edge itself: a system text control does
/// not take its alignment from the form's direction, so the control is laid out left to right
/// and told which edge to keep to.
struct FieldWritingModifier: ViewModifier {
  let role: FieldRole
  let mono: Bool

  @Environment(\.layoutDirection) private var form

  func body(content: Content) -> some View {
    let writing = FieldWriting.of(role: role, mono: mono, in: form)

    content
      .multilineTextAlignment(writing.right ? .trailing : .leading)
      .environment(\.layoutDirection, .leftToRight)
  }
}
