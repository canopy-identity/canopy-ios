import Foundation

/// The order of a screen's fields, which decides what Return does on each: move to the next field
/// of the same form, or, on its last, press the form's action.
enum ScreenFields {
  /// Each typed field's Return, from the screen's blocks in the order drawn.
  static func returns(_ blocks: [Block]) -> [FieldKey: FieldReturn] {
    let main = mainAction(blocks)
    let typed = typedFields(blocks, main: main)
    var returns: [FieldKey: FieldReturn] = [:]

    for (index, field) in typed.enumerated() {
      let next = typed[(index + 1)...].first { $0.submit == field.submit }

      returns[field.key] = FieldReturn(next: next?.key, submit: field.submit)
    }

    return returns
  }

  /// The action of the screen's main button, which Return on a field with no form of its own
  /// presses.
  static func mainAction(_ blocks: [Block]) -> FormAction? {
    for block in blocks {
      switch block {
      case .button(let button) where button.isMain:
        return button.action
      case .disclosure(let disclosure) where disclosure.isOpen:
        if let action = mainAction(disclosure.blocks) {
          return action
        }
      case .group(let group):
        if let action = mainAction(group.blocks) {
          return action
        }
      case .section(let section):
        if let action = mainAction(section.blocks) {
          return action
        }
      case .saveBar(let bar):
        if let save = bar.save {
          return save.action
        }
      default:
        continue
      }
    }

    return nil
  }

  /// The fields a person types into, in order, with the action their form submits.
  private static func typedFields(_ blocks: [Block], main: FormAction?) -> [(
    key: FieldKey, submit: FormAction?
  )] {
    blocks.flatMap { block -> [(key: FieldKey, submit: FormAction?)] in
      switch block {
      case .field(let field), .codeField(let field):
        return field.readOnly ? [] : [(field.key, field.submit ?? main)]
      case .signupField(let field):
        return typed(field) ? [(field.key, main)] : []
      case .pair(let first, let second):
        return [first, second].filter(typed).map { ($0.key, main) }
      case .disclosure(let disclosure) where disclosure.isOpen:
        return typedFields(disclosure.blocks, main: mainAction(disclosure.blocks) ?? main)
      case .group(let group):
        return typedFields(group.blocks, main: main)
      case .section(let section):
        return typedFields(section.blocks, main: main)
      default:
        return []
      }
    }
  }

  /// Whether a sign-up field is typed into on one line, where Return moves on.
  private static func typed(_ field: SignupFieldBlock) -> Bool {
    guard !field.readOnly else {
      return false
    }

    switch field.control {
    case .text, .number:
      return true
    default:
      return false
    }
  }
}
