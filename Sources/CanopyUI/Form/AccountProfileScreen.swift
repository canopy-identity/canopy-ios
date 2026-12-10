import Canopy
import Foundation

/// What the profile shows and edits, from the Environment's fields and the profile read, as
/// `#profilePage` works it out: the Environment's own fields the person may see, and of those and
/// the names, the ones they may change.
struct ProfileForm: Equatable, Sendable {
  /// The most characters a name takes.
  static let nameMaxLength = 100
  static let nameKeys = ["first_name", "last_name"]

  let profile: AccountProfile
  /// The names are managed elsewhere and shown read-only.
  let managed: Bool
  /// The Environment's own fields the person sees, in the form's language.
  let shown: [LocalizedField]
  /// The names as the profile asks them.
  let names: [LocalizedField]
  /// The keys of the fields the person may change.
  let editable: Set<String>
  /// The answers as saved, as the controls hold them.
  let saved: [String: String]

  init(config: DirectAuthConfig, words: Words, profile: AccountProfile) {
    self.profile = profile
    managed = profile.nameManaged
    shown = config.signupFields.map { LocalizedField($0, words) }
      .filter { !$0.isBuiltIn && $0.personCanSee }
    names = Self.nameKeys.map { LocalizedField(name: $0, in: config.signupFields) }
    editable = Set((managed ? [] : Self.nameKeys) + shown.filter(\.personCanEdit).map(\.key))
    saved = Self.formValues(profile.profile)
  }

  /// Saved answers as the controls hold them, as `formValues` reads them: text, a number as
  /// written, and a ticked box as `"true"`; an unticked box holds nothing.
  static func formValues(_ answers: [String: SignupAnswer]) -> [String: String] {
    var values: [String: String] = [:]

    for (key, answer) in answers {
      switch answer {
      case .flag(false):
        continue
      case .flag(true):
        values[key] = FormFields.ticked
      case .text(let text):
        values[key] = text
      case .number(let number):
        values[key] = WordValue.written(number)
      }
    }

    return values
  }

  /// The fields as the profile opens: the names and the answers as saved.
  var fields: FormFields {
    FormFields(firstName: profile.firstName, lastName: profile.lastName, profile: saved)
  }

  /// How many of the fields the person may change hold something other than what is saved, as
  /// the save bar counts them.
  func changed(_ typed: FormFields) -> Int {
    var count = 0

    if !managed {
      count += typed.firstName == profile.firstName ? 0 : 1
      count += typed.lastName == profile.lastName ? 0 : 1
    }

    for asked in shown where asked.personCanEdit {
      let now = typed.profile[asked.key] ?? ""
      let was = saved[asked.key] ?? ""

      if asked.type == .checkbox {
        count += (now == FormFields.ticked) == (was == FormFields.ticked) ? 0 : 1
      } else {
        count += now == was ? 0 : 1
      }
    }

    return count
  }

  /// The inputs the save sends, as the browser checks them first: each name and each answer the
  /// person may change, required where the field is.
  func rules(_ typed: FormFields) -> [InputRule] {
    var rules: [InputRule] = []

    if !managed {
      rules.append(InputRule(key: .firstName, value: typed.firstName, required: names[0].required))
      rules.append(InputRule(key: .lastName, value: typed.lastName, required: names[1].required))
    }

    for asked in shown where asked.personCanEdit {
      let value = typed.profile[asked.key] ?? ""

      rules.append(
        InputRule(
          key: .profile(asked.key),
          value: asked.type == .checkbox ? (value == FormFields.ticked ? value : "") : value,
          required: asked.required))
    }

    return rules
  }

  /// The form read as a change to the answers, as `profileChange` reads it: every field the
  /// person may change, by its type. A box left unticked is sent as unticked unless it is
  /// optional and was never answered; text left empty takes away the answer given; a number is
  /// sent as one where the text reads as one, and otherwise as the text, for the API to refuse
  /// with the field named.
  func change(_ typed: FormFields) -> [String: SignupAnswer?] {
    var change: [String: SignupAnswer?] = [:]
    let answered = profile.profile

    for asked in shown where asked.personCanEdit {
      let raw = typed.profile[asked.key] ?? ""

      if asked.type == .checkbox {
        let ticked = raw == FormFields.ticked

        if ticked || asked.required || answered[asked.key] != nil {
          change[asked.key] = .some(.flag(ticked))
        }

        continue
      }

      let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)

      // Empty takes an answer away; with none given, there is nothing to send.
      if text.isEmpty {
        if answered[asked.key] != nil {
          change.updateValue(nil, forKey: asked.key)
        }

        continue
      }

      if asked.type == .number,
        text.range(of: #"^-?\d+(\.\d+)?$"#, options: .regularExpression) != nil,
        let number = Double(text)
      {
        change[asked.key] = .some(.number(number))
      } else {
        change[asked.key] = .some(.text(text.replacingOccurrences(of: "\r\n", with: "\n")))
      }
    }

    return change
  }
}

extension AccountScreens {
  /// The profile, as `#profilePage` draws it: the names, then the Environment's own fields the
  /// person sees, each they may not change read-only with who may; and, while there is anything
  /// to change, the save bar.
  func profile(_ page: ProfilePage, alert: FormMessage?) -> ScreenContent {
    let form = ProfileForm(config: config, words: words, profile: page.profile)
    let app: WordVars = ["app": .init(config.productDisplayName)]
    // A refusal for a field this page does not ask (one that changed since the page was drawn)
    // has no field to sit on.
    let problems = page.problems.filter { form.editable.contains($0.key) }
    let stray = page.problems.contains { !form.editable.contains($0.key) }
    let nameLabels = (first: m(.profileFirstLabel), last: m(.profileLastLabel))
    var nameBlocks: [Block]
    var refused: [ErrorSummaryBlock.Item] = []

    if form.managed {
      nameBlocks = [
        .pair(
          readOnlyName(.firstName, label: nameLabels.first, value: page.profile.firstName),
          readOnlyName(.lastName, label: nameLabels.last, value: page.profile.lastName)),
        .detail(m(.profileManaged)),
      ]
    } else {
      let names = askFields(
        localized: form.names, problems: problems, nameLabels: nameLabels,
        nameMaxLength: ProfileForm.nameMaxLength)

      nameBlocks = names.blocks
      refused += names.refusedItems
    }

    var sections = [
      SectionBlock(
        title: m(.profileSectionTitle), detail: m(.profileSectionDetail), icon: .user,
        blocks: nameBlocks)
    ]

    if !form.shown.isEmpty {
      let answers = askFields(
        localized: form.shown, problems: problems, nameLabels: nameLabels,
        locked: m(.profileLocked, app), values: form.saved)

      refused += answers.refusedItems
      sections.append(
        SectionBlock(
          title: m(.profileDetailsTitle), detail: m(.profileDetailsDetail, app), icon: .codes,
          blocks: answers.blocks))
    }

    var content = ScreenContent(
      heading: m(.title), subtitle: m(.subtitle),
      alert: alert ?? (stray ? FormMessage(tone: .error, text: m(.profileFieldsChanged)) : nil),
      tabs: tabs(.profile), wide: true)

    // With nothing the person may change there is nothing to save.
    guard !form.editable.isEmpty else {
      content.sections = [sections.map { .section($0) }]

      return content
    }

    let summary =
      refused.count > 1 ? ErrorSummaryBlock(title: t(.fieldsSummary), items: refused) : nil

    content.sections = [
      (summary.map { [.errorSummary($0)] } ?? []) + sections.map { .section($0) }
        + [.saveBar(saveBar(page, form: form, refusedCount: problems.count))]
    ]
    content.focus = summary != nil ? .errorSummary : refused.first.map { .field($0.field) }

    return content
  }

  /// The save bar: where the changes stand, as the web form's `saveBar` keeps it as the person
  /// types, and Discard and Save while there is something to save.
  private func saveBar(_ page: ProfilePage, form: ProfileForm, refusedCount: Int) -> SaveBarBlock {
    let count = form.changed(fields)
    let drawn: SaveBarBlock.State = refusedCount > 0 ? .refused : page.saved ? .saved : .clean
    let state: SaveBarBlock.State
    let note: String

    // As drawn, the bar says what was last done; a form drawn again with changes still in it
    // (kept from a save refused for a field it does not draw) says so from the start. Once the
    // person edits, it says where the changes stand.
    if (page.edited || drawn == .clean) && count > 0 {
      state = .unsaved
      note = m(.profileFooterUnsaved, ["count": .init(count)])
    } else if page.edited {
      state = .clean
      note = m(.profileFooterClean)
    } else {
      state = drawn

      switch drawn {
      case .refused:
        note = m(.profileFooterRefused, ["count": .init(refusedCount)])
      case .saved:
        note = m(.profileFooterSaved)
      default:
        note = m(.profileFooterPlain)
      }
    }

    let offers = state == .unsaved || state == .refused

    return SaveBarBlock(
      state: state,
      saving: activity?.action == .saveProfile,
      note: note,
      discard: offers
        ? button(m(.profileDiscard), .discardProfile, style: .secondary, isMain: false) : nil,
      save: offers ? button(m(.profileSave), .saveProfile) : nil)
  }
}
