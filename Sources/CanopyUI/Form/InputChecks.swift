import Canopy
import Foundation

/// What a browser's own checks find wrong with an input before a form is sent.
enum InputProblem: Equatable, Sendable {
  /// A required input left empty, a required box unticked, a required choice not made.
  case required
  /// An email field that does not hold an address.
  case format
}

/// An input that stopped an action, and the action it stopped.
struct InvalidInput: Equatable, Sendable {
  var key: FieldKey
  var problem: InputProblem
  /// The action whose form holds the input, so a field of the same key in another form on the
  /// screen is not marked.
  var action: FormAction
}

/// One input an action's form holds, as the web form declares it: whether it is required (every
/// input not marked optional or read-only) and whether it takes an email address.
struct InputRule: Equatable, Sendable {
  var key: FieldKey
  var value: String
  var required = true
  var email = false

  /// An email field: the browser drops the spaces around an address before it checks it.
  static func email(_ key: FieldKey = .email, _ value: String) -> InputRule {
    InputRule(key: key, value: value, email: true)
  }

  /// What the browser finds wrong with the input, if anything. An address is held loosely,
  /// `something@something` with no spaces, and the API judges anything stricter.
  var problem: InputProblem? {
    let checked = email ? value.trimmingCharacters(in: .whitespacesAndNewlines) : value

    if checked.isEmpty {
      return required ? .required : nil
    }

    guard email else {
      return nil
    }

    let parts = checked.split(separator: "@", omittingEmptySubsequences: false)
    let spaced = checked.rangeOfCharacter(from: .whitespacesAndNewlines) != nil

    return parts.count >= 2 && !parts[0].isEmpty && !parts[parts.count - 1].isEmpty && !spaced
      ? nil : .format
  }

  /// The inputs of `rules` that stop `action`, in the form's order.
  static func check(_ rules: [InputRule], for action: FormAction) -> [InvalidInput] {
    rules.compactMap { rule in
      rule.problem.map { InvalidInput(key: rule.key, problem: $0, action: action) }
    }
  }
}

extension ScreenContent {
  /// The inputs this screen draws in `action`'s form, with what `fields` holds for each, as the
  /// web form's `field()` marks them: required unless optional or read-only, and an email field
  /// takes an address. Only what is drawn is checked, as a code the screen does not show is not
  /// required on the web.
  func rules(for action: FormAction, _ fields: FormFields) -> [InputRule] {
    let drawn: [FieldBlock] = sections.joined().flatMap { Self.inputs($0) }

    return drawn.filter { $0.submit == action }.map { field in
      let required = field.optional == nil && !field.readOnly

      return InputRule(
        key: field.key, value: fields[text: field.key], required: required,
        email: field.role == .email)
    }
  }

  private static func inputs(_ block: Block) -> [FieldBlock] {
    switch block {
    case .field(let field), .codeField(let field):
      return [field]
    case .section(let section):
      return section.blocks.flatMap(inputs)
    case .group(let group):
      return group.blocks.flatMap(inputs)
    case .fieldset(let fieldset):
      return fieldset.blocks.flatMap(inputs)
    case .disclosure(let disclosure):
      return disclosure.blocks.flatMap(inputs)
    case .body(let blocks):
      return blocks.flatMap(inputs)
    default:
      return []
    }
  }
}

extension Describing {
  /// `content` with each input that stopped an action marked as the browser marks it, the
  /// first one focused. A field that already shows an error keeps it.
  func marked(_ content: ScreenContent, _ invalid: [InvalidInput]) -> ScreenContent {
    guard let first = invalid.first else {
      return content
    }

    var marked = content

    marked.sections = content.sections.map { section in section.map { mark($0, invalid) } }
    marked.focus = .field(first.key)

    return marked
  }

  private func problem(
    _ key: FieldKey, submit: FormAction?, _ invalid: [InvalidInput]
  ) -> InputProblem? {
    invalid.first { $0.key == key && (submit == nil || submit == $0.action) }?.problem
  }

  private func mark(_ block: Block, _ invalid: [InvalidInput]) -> Block {
    switch block {
    case .field(let field):
      return .field(mark(field, invalid))
    case .codeField(let field):
      return .codeField(mark(field, invalid))
    case .signupField(let field):
      return .signupField(mark(field, invalid))
    case .pair(let first, let second):
      return .pair(mark(first, invalid), mark(second, invalid))
    case .checkbox(var box):
      if box.error == nil, problem(box.key, submit: nil, invalid) != nil {
        box.error = t(.fieldsRequiredCheck)
        box.accessibilityHint = Self.described(box.error, box.hint)
      }

      return .checkbox(box)
    case .disclosure(var disclosure):
      disclosure.blocks = disclosure.blocks.map { mark($0, invalid) }

      return .disclosure(disclosure)
    case .group(var group):
      group.blocks = group.blocks.map { mark($0, invalid) }

      return .group(group)
    case .fieldset(var fieldset):
      fieldset.blocks = fieldset.blocks.map { mark($0, invalid) }

      return .fieldset(fieldset)
    case .body(let blocks):
      return .body(blocks.map { mark($0, invalid) })
    case .section(var section):
      section.blocks = section.blocks.map { mark($0, invalid) }

      return .section(section)
    default:
      return block
    }
  }

  private func mark(_ field: FieldBlock, _ invalid: [InvalidInput]) -> FieldBlock {
    guard field.error == nil, !field.readOnly,
      let found = problem(field.key, submit: field.submit, invalid)
    else {
      return field
    }

    var marked = field

    marked.error = t(found == .format ? .fieldsFormat : .fieldsRequired)
    marked.accessibilityHint = Self.described(marked.error, field.hint, field.note)

    return marked
  }

  private func mark(_ field: SignupFieldBlock, _ invalid: [InvalidInput]) -> SignupFieldBlock {
    guard field.error == nil, !field.readOnly, let found = problem(field.key, submit: nil, invalid)
    else {
      return field
    }

    var marked = field

    switch (found, field.control) {
    case (.format, _):
      marked.error = t(.fieldsFormat)
    case (_, .checkbox):
      marked.error = t(.fieldsRequiredCheck)
    case (_, .dropdown):
      marked.error = t(.fieldsRequiredChoice)
    default:
      marked.error = t(.fieldsRequired)
    }

    // The range is what an error stands beside, so it is not said under the field too.
    if field.control == .number {
      marked.note = nil
    }

    marked.accessibilityHint = Self.described(marked.error, field.hint, marked.note)

    return marked
  }
}
