import Canopy
import Foundation

/// A sign-up field as the form's language reads it: a field of the Environment's own with the
/// wording its text holds for that language (`signupFields.<key>.*`), and the field's own
/// where it holds none, as `localizeSignupFields` reads it.
struct LocalizedField: Equatable, Sendable {
  let key: String
  let type: SignupField.Kind
  let required: Bool
  let personCanSee: Bool
  let personCanEdit: Bool
  let maxLength: Int?
  let min: Double?
  let max: Double?
  let label: String
  let helpText: String?
  let patternMessage: String?
  let choices: [ChoiceOption]

  init(_ field: SignupField, _ words: Words) {
    let own = { (key: String, fallback: String) in words.text.texts[key] ?? fallback }
    let prefix = "signupFields.\(field.key)"

    key = field.key
    type = field.type
    required = field.required
    personCanSee = field.personCanSee == true
    personCanEdit = field.personCanEdit == true
    maxLength = field.maxLength
    min = field.min
    max = field.max

    if field.type == .builtIn {
      label = field.label ?? ""
      helpText = field.helpText
      patternMessage = field.patternMessage
      choices = []

      return
    }

    label = own("\(prefix).label", field.label ?? field.key)
    helpText = field.helpText.map { own("\(prefix).helpText", $0) }
    patternMessage = field.patternMessage.map { own("\(prefix).patternMessage", $0) }
    choices = (field.choices ?? []).map {
      ChoiceOption(value: $0.value, label: own("\(prefix).choices.\($0.value)", $0.label))
    }
  }

  /// A name as the profile asks it, as `nameFields` makes it: required only where the
  /// Environment's list holds it as required, as the API checks it.
  init(name key: String, in list: [SignupField]) {
    self.key = key
    type = .builtIn
    required = list.contains { $0.key == key && $0.required }
    personCanSee = true
    personCanEdit = true
    maxLength = nil
    min = nil
    max = nil
    label = ""
    helpText = nil
    patternMessage = nil
    choices = []
  }

  var isBuiltIn: Bool { type == .builtIn }
  /// Whether the person sees the field: every name, and an own field the Environment shows.
  var visible: Bool { isBuiltIn || personCanSee }
}

/// The fields a form asks, described: each block in the list's order, the list of refused
/// fields when more than one was refused, and what takes focus.
struct AskedFields: Equatable, Sendable {
  /// The fields, the page's own email and password where the list places them, and the two
  /// names side by side where one follows the other.
  var blocks: [Block]
  /// The list of refused fields, which goes first in the form.
  var summary: ErrorSummaryBlock?
  /// The refused fields, in the list's order.
  var refused: [FieldKey]
  /// The refused fields as the list of them names each.
  var refusedItems: [ErrorSummaryBlock.Item]
  /// A refusal named a field this form does not draw.
  var stray: Bool
  /// The first field that takes typing, which the form opens on.
  var opening: FieldKey?
}

extension Describing {
  /// The sign-up fields a form asks, as `#askFields` and `signupFieldControls` draw them: in the
  /// form's language, with each refused field's error beside it.
  ///
  /// - Parameters:
  ///   - nameLabels: what the form calls the first and last name.
  ///   - email: the page's own email field, drawn where the list places it.
  ///   - password: the page's own password field, drawn where the list places it.
  ///   - confirm: the page's field that takes the password again, drawn after it.
  func askFields(
    _ list: [SignupField],
    problems: [SignupFieldProblem],
    nameLabels: (first: String, last: String),
    email: FieldBlock?,
    password: FieldBlock?,
    confirm: FieldBlock? = nil
  ) -> AskedFields {
    askFields(
      localized: list.map { LocalizedField($0, words) }, problems: problems,
      nameLabels: nameLabels, email: email, password: password, confirm: confirm)
  }

  /// The fields of `localized` a form asks, as `askFields` draws them.
  ///
  /// - Parameters:
  ///   - locked: the line under a field the person sees and may not change; with one, such a
  ///     field is drawn read-only, showing its answer in `values`.
  ///   - values: the answers a read-only field shows, by key, as the controls hold them.
  ///   - nameMaxLength: the most characters a name takes.
  func askFields(
    localized: [LocalizedField],
    problems: [SignupFieldProblem],
    nameLabels: (first: String, last: String),
    email: FieldBlock? = nil,
    password: FieldBlock? = nil,
    confirm: FieldBlock? = nil,
    locked: String? = nil,
    values: [String: String] = [:],
    nameMaxLength: Int? = nil
  ) -> AskedFields {
    var errors: [String: String] = [:]

    for problem in problems {
      guard
        let asked = localized.first(where: {
          $0.key == problem.key && $0.key != "email" && $0.key != "password" && $0.visible
        }), errors[asked.key] == nil
      else {
        continue
      }

      errors[asked.key] = signupProblemText(asked, problem)
    }

    var drawn: [(key: String, block: Block)] = []
    var refused: [ErrorSummaryBlock.Item] = []
    var opening: FieldKey?

    for asked in localized {
      if asked.key == "email" || asked.key == "password" {
        let own = asked.key == "email" ? email : password

        if let own {
          drawn.append((asked.key, .field(own)))

          if !own.readOnly {
            opening = opening ?? own.key
          }
        }

        if asked.key == "password", password != nil, let confirm {
          drawn.append(("confirm_password", .field(confirm)))
        }

        continue
      }

      guard asked.visible else {
        continue
      }

      var made = control(asked, error: errors[asked.key], nameLabels: nameLabels)

      if asked.isBuiltIn {
        made.maxLength = nameMaxLength
      } else if let locked, !asked.personCanEdit {
        made = lockedControl(made, asked, value: values[asked.key] ?? "", locked: locked)
      }

      drawn.append((asked.key, .signupField(made)))

      if made.control != .checkbox, !made.readOnly {
        opening = opening ?? made.key
      }

      if errors[asked.key] != nil {
        refused.append(
          ErrorSummaryBlock.Item(
            text: made.control == .checkbox ? Self.labelText(made.label) : made.label,
            field: made.key))
      }
    }

    return AskedFields(
      blocks: Self.paired(drawn),
      summary: refused.count > 1
        ? ErrorSummaryBlock(title: t(.fieldsSummary), items: refused) : nil,
      refused: refused.map(\.field),
      refusedItems: refused,
      stray: problems.contains { errors[$0.key] == nil },
      opening: opening)
  }

  /// One field as the control its type takes, as `ownControl` draws it; a name as a text field.
  private func control(
    _ asked: LocalizedField, error: String?, nameLabels: (first: String, last: String)
  ) -> SignupFieldBlock {
    let field = asked
    let optional = field.required ? nil : t(.commonOptional)

    if asked.isBuiltIn {
      let first = asked.key == "first_name"
      let label = first ? nameLabels.first : nameLabels.last

      return SignupFieldBlock(
        key: first ? .firstName : .lastName,
        role: first ? .givenName : .familyName,
        control: .text,
        label: label,
        error: error,
        optional: optional,
        required: field.required,
        disabled: activity != nil,
        accessibilityLabel: Self.spoken(label, optional),
        accessibilityHint: Self.described(error))
    }

    let hint = asked.helpText
    let count = field.maxLength.map {
      CharacterCount(max: $0, limit: t(.fieldsLimit, ["max": .init($0)]))
    }
    var made = SignupFieldBlock(
      key: .profile(asked.key),
      role: .text,
      control: .text,
      label: asked.label,
      hint: hint,
      error: error,
      optional: optional,
      required: field.required,
      disabled: activity != nil,
      accessibilityLabel: Self.spoken(asked.label, optional),
      accessibilityHint: Self.described(error, hint))

    switch field.type {
    case .checkbox:
      made.role = .check
      made.control = .checkbox
      made.accessibilityLabel = Self.spoken(Self.labelText(asked.label), optional)
    case .dropdown:
      made.role = .choice
      made.control = .dropdown(choices: asked.choices, placeholder: t(.fieldsChoose))
    case .longText:
      made.role = .longText
      made.control = .longText
      made.count = count
    case .number:
      // The range is what the error says, so it is not said twice.
      made.role = .number
      made.control = .number
      made.note = error == nil ? signupRangeText(asked) : nil
      made.accessibilityHint = Self.described(error, hint, made.note)
    default:
      made.count = count
    }

    return made
  }

  /// A field the person sees and may not change, as `lockedControl` draws it: its answer
  /// read-only, with the line saying who may change it, required of nobody; a choice shows as the
  /// words it is offered under.
  private func lockedControl(
    _ made: SignupFieldBlock, _ asked: LocalizedField, value: String, locked: String
  ) -> SignupFieldBlock {
    var held = made

    held.readOnly = true
    held.locked = locked
    held.optional = nil
    held.required = false
    held.error = nil
    held.count = nil
    held.note = nil
    held.shown =
      asked.type == .dropdown
      ? (asked.choices.first { $0.value == value }?.label ?? value) : value
    held.accessibilityLabel =
      asked.type == .checkbox ? Self.labelText(asked.label) : asked.label
    held.accessibilityHint = Self.described(asked.helpText, locked)

    // A choice shows as words in a field, as the web form draws it read-only.
    if case .dropdown = made.control {
      held.control = .text
      held.role = .text
    }

    return held
  }

  /// A name read-only, as the profile shows a name the person may not change.
  func readOnlyName(_ key: FieldKey, label: String, value: String) -> SignupFieldBlock {
    SignupFieldBlock(
      key: key, role: key == .firstName ? .givenName : .familyName, control: .text, label: label,
      required: false, readOnly: true, shown: value, accessibilityLabel: label)
  }

  /// The drawn fields, the two names sharing a row where one follows the other.
  private static func paired(_ drawn: [(key: String, block: Block)]) -> [Block] {
    var blocks: [Block] = []
    var index = 0
    let names: Set<String> = ["first_name", "last_name"]

    while index < drawn.count {
      let current = drawn[index]

      if names.contains(current.key), index + 1 < drawn.count, names.contains(drawn[index + 1].key),
        case .signupField(let first) = current.block,
        case .signupField(let second) = drawn[index + 1].block
      {
        blocks.append(.pair(first, second))
        index += 2

        continue
      }

      blocks.append(current.block)
      index += 1
    }

    return blocks
  }

  /// What a refused field says beside it, as `signupProblemText` words each refusal code. A
  /// pattern the customer wrote a sentence for says theirs.
  func signupProblemText(_ asked: LocalizedField, _ problem: SignupFieldProblem) -> String {
    let formats = Formats(language: words.text.language)
    let field = asked
    let custom = !asked.isBuiltIn

    switch problem.code {
    case .required:
      if asked.key == "first_name" {
        return t(.fieldsFirstNameRequired)
      }

      if asked.key == "last_name" {
        return t(.fieldsLastNameRequired)
      }

      if custom, field.type == .dropdown {
        return t(.fieldsRequiredChoice)
      }

      return custom && field.type == .checkbox ? t(.fieldsRequiredCheck) : t(.fieldsRequired)
    case .tooLong:
      let max = problem.maxLength ?? (custom ? field.maxLength : nil) ?? 0

      return t(.fieldsTooLong, ["max": .init(formats.number(Double(max)))])
    case .notANumber:
      return t(.fieldsNotANumber)
    case .tooLow, .tooHigh:
      if custom, let min = field.min, let max = field.max {
        return t(
          .fieldsNumberBetween,
          ["min": .init(formats.number(min)), "max": .init(formats.number(max))])
      }

      return problem.code == .tooLow
        ? t(.fieldsNumberMin, ["min": .init(formats.number(problem.min ?? field.min ?? 0))])
        : t(.fieldsNumberMax, ["max": .init(formats.number(problem.max ?? field.max ?? 0))])
    case .notAChoice:
      return t(.fieldsNotAChoice)
    case .notOneLine:
      return t(.fieldsOneLine)
    case .pattern:
      return (custom ? asked.patternMessage : nil) ?? t(.fieldsFormat)
    default:
      return t(.fieldsFormat)
    }
  }

  /// The line under a number field that states its range, where it has one.
  func signupRangeText(_ asked: LocalizedField) -> String? {
    let formats = Formats(language: words.text.language)

    switch (asked.min, asked.max) {
    case (let min?, let max?):
      return t(
        .fieldsRangeBetween, ["min": .init(formats.number(min)), "max": .init(formats.number(max))])
    case (let min?, nil):
      return t(.fieldsRangeMin, ["min": .init(formats.number(min))])
    case (nil, let max?):
      return t(.fieldsRangeMax, ["max": .init(formats.number(max))])
    case (nil, nil):
      return nil
    }
  }

  /// A checkbox's label as words alone, for wherever it is named rather than drawn: each
  /// `[words](https://address)` as its words.
  static func labelText(_ label: String) -> String {
    guard let pattern = try? NSRegularExpression(pattern: #"\[([^\[\]]+)\]\(([^()\s]+)\)"#) else {
      return label
    }

    let whole = label as NSString
    var result = ""
    var last = 0

    for match in pattern.matches(in: label, range: NSRange(location: 0, length: whole.length)) {
      let address = whole.substring(with: match.range(at: 2))

      guard URL(string: address)?.scheme?.lowercased() == "https" else {
        continue
      }

      result += whole.substring(with: NSRange(location: last, length: match.range.location - last))
      result += whole.substring(with: match.range(at: 1))
      last = match.range.location + match.range.length
    }

    return result + whole.substring(from: last)
  }
}

/// The answers a form holds for the Environment's own fields the person sees, as the API takes
/// them, as `signupAnswersOf` reads them: a box as ticked or not, text trimmed, a number where
/// the text reads as one (otherwise the text, for the API to refuse with the field named), and
/// nothing for text left empty.
func signupAnswers(_ list: [SignupField], typed: [String: String]) -> [String: SignupAnswer] {
  var answers: [String: SignupAnswer] = [:]

  for asked in list where asked.type != .builtIn && asked.personCanSee == true {
    let value = typed[asked.key] ?? ""

    if asked.type == .checkbox {
      answers[asked.key] = .flag(value == "true")

      continue
    }

    let text = value.trimmingCharacters(in: .whitespacesAndNewlines)

    if text.isEmpty {
      continue
    }

    if asked.type == .number,
      text.range(of: #"^-?\d+(\.\d+)?$"#, options: .regularExpression) != nil,
      let number = Double(text)
    {
      answers[asked.key] = .number(number)

      continue
    }

    answers[asked.key] = .text(text.replacingOccurrences(of: "\r\n", with: "\n"))
  }

  return answers
}
