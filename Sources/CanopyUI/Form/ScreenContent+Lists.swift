import Foundation

/// The tabs between sibling screens, the current one marked (`pageTabs`, `.hp-tabs`).
struct TabsBlock: Equatable, Sendable {
  struct Tab: Equatable, Sendable {
    var label: String
    var icon: FormIcon
    var current: Bool
    var action: FormAction
  }

  var tabs: [Tab]
  /// What a screen reader calls the tabs.
  var accessibilityLabel: String
}

/// A pill beside a title (`.hp-badge`): on in the link color, or a warning in amber.
struct BadgeBlock: Equatable, Sendable {
  enum Tone: String, Equatable, Sendable {
    case plain
    case warning
  }

  var text: String
  var tone: Tone = .plain
}

/// A titled section of a settings screen (`section`, `.hp-section`): an icon and a title with
/// its badge, a line saying what it holds, set in line with the title, and its blocks.
struct SectionBlock: Equatable, Sendable {
  var title: String
  var detail: String?
  var icon: FormIcon?
  var badge: BadgeBlock?
  var blocks: [Block]
}

/// The tile at a row's start: an icon, or a provider's mark.
enum RowMark: Equatable, Sendable {
  case icon(FormIcon)
  case provider(ProviderMark)
}

/// One item of a row's menu: one that opens a screen, or one that acts at once.
struct MenuItem: Equatable, Sendable {
  var label: String
  var action: FormAction
  /// Acts at once rather than opening a screen, which the hosted pages post from a form of its
  /// own: like every button, it cannot be pressed while a request is out.
  var acts = false
  /// Ends or removes something, drawn in red.
  var danger = false
  /// A request is out and the item acts.
  var disabled = false
}

/// What stands at a row's end.
enum RowAction: Equatable, Sendable {
  /// A small button that opens a screen (`rowButton`).
  case button(label: String, action: FormAction)
  /// A quiet text action (`rowLink`).
  case link(label: String, action: FormAction)
  /// The "⋯" menu (`rowMenu`), named for a screen reader ("iPhone actions").
  case menu(label: String, items: [MenuItem])
}

/// A row in a list, such as a method, a session or a device (`listRow`, `.hp-row`).
struct ListRow: Equatable, Sendable {
  var mark: RowMark?
  var title: String
  var badges: [BadgeBlock] = []
  var detail: String?
  var action: RowAction?
}

/// A run of a footer's note: words, or a count drawn bold (`noteWithCounts`).
struct NoteRun: Equatable, Sendable {
  var text: String
  var bold: Bool
}

/// How a section's own button is drawn (`sectionButton`).
enum SectionButtonStyle: String, Equatable, Sendable {
  case primary
  case secondary
  /// One that ends or removes something: outlined in red inside a list's footer.
  case danger
}

/// A section's own action, a small button in a list's footer or an empty list's placeholder. It
/// opens a screen, so, as the hosted page's link, it stays live while a request is out.
struct SectionButton: Equatable, Sendable {
  var label: String
  var action: FormAction
  var style: SectionButtonStyle
  var icon: FormIcon?
}

/// The foot of a list (`.hp-rows__foot`): a note, and the section's actions.
struct RowsFooter: Equatable, Sendable {
  var note: [NoteRun]
  var actions: [SectionButton]

  /// The note's words, as a screen reader reads them.
  var noteText: String {
    note.map(\.text).joined()
  }
}

/// Rows in one bordered list, ending in a footer when it has one (`rows`, `rowsWithFooter`).
struct RowsBlock: Equatable, Sendable {
  var rows: [ListRow]
  var footer: RowsFooter?
}

/// An empty list's placeholder (`emptyState`, `.hp-empty`).
struct EmptyStateBlock: Equatable, Sendable {
  var icon: FormIcon?
  var title: String
  var detail: String?
  var action: SectionButton?
}

/// The foot of a form that saves several fields at once (`saveBar`, `.hp-save-bar`): a line
/// saying where the changes stand, and Discard and Save while there is something to save.
struct SaveBarBlock: Equatable, Sendable {
  /// Where the changes stand, which decides the bar's colors and its mark.
  enum State: String, Equatable, Sendable {
    /// Nothing changed since the form was drawn, or every change undone.
    case clean
    /// The changes were just saved.
    case saved
    /// The save was refused for a field.
    case refused
    /// Something is changed and not saved.
    case unsaved
  }

  var state: State
  /// The save is out (`.hp-save-bar--saving`).
  var saving: Bool
  var note: String
  /// Discard and Save, while there is something to save.
  var discard: ButtonBlock?
  var save: ButtonBlock?
}
