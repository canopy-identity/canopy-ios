import Foundation
import SwiftUI
import Testing

@testable import Canopy
@testable import CanopyUI

#if canImport(AppKit)
  import AppKit
#endif

/// What the views rest on that can be checked without a simulator: the catalog of states, the
/// measures copied from the stylesheet, the order Return follows, the fields a control edits,
/// the links a checkbox label holds, the provider marks' paths, and the model's dispatch.
@MainActor
@Suite("Form views")
struct FormViewsTests {
  // MARK: - The catalog

  @Test("the catalog builds every state, each named for its state and once")
  func catalogBuildsEveryState() throws {
    let catalog = try CatalogCoverage.catalog()
    let ids = catalog.entries.map(\.id)

    #expect(Set(ids).count == ids.count)
    #expect(
      catalog.groups.map(\.id) == [
        "sign-in", "sign-up", "verify", "reset", "second-factor", "set-up", "profile", "invitation",
        "signed-in",
      ])

    for entry in catalog.entries {
      let name = FormCatalog.stateName(entry.state)

      #expect(entry.id == name || entry.id.hasPrefix("\(name)~"), "\(entry.id) is not \(name)")

      let content = entry.content(entry.fields)
      let cancelled = entry.content(entry.fields, showsCancel: true)

      #expect(content.heading != nil, "\(entry.id) has no heading")
      #expect(cancelled.cancel != nil, "\(entry.id) draws no Cancel when asked")
    }
  }

  @Test("the catalog holds the states the app's options and the device decide")
  func catalogHostStates() throws {
    let catalog = try CatalogCoverage.catalog()
    let entry = { (id: String) in try #require(catalog.entry(id), "\(id)") }

    #expect(try entry("sign-in/login-password~cancel").content(FormFields()).cancel != nil)
    #expect(try entry("sign-in/login-password").content(FormFields()).cancel == nil)
    #expect(try !entry("sign-in/login-password~no-return-url").flow.hasReturnURL)

    for id in [
      "sign-in/login-sso~nothing", "second-factor/webauthn~unsupported",
    ] {
      #expect(try entry(id).content(FormFields()).alert?.tone == .error, "\(id)")
    }

    #expect(try !entry("set-up/enroll-webauthn~unsupported").flow.platform.webAuthn)
  }

  @Test("the catalog builds every account form state, each named for its state and once")
  func catalogBuildsEveryAccountState() throws {
    let catalog = try CatalogCoverage.catalog()
    let ids = catalog.accountEntries.map(\.id)

    #expect(Set(ids).count == ids.count)
    #expect(
      catalog.accountGroups.map(\.id) == [
        "account-security", "account-profile", "account-ended", "account-password",
        "account-email", "account-email-code", "account-linked", "account-step-up",
        "account-first-proof", "account-add-method", "account-add-totp", "account-add-key",
        "account-codes", "account-confirm",
      ])

    for entry in catalog.accountEntries {
      let name = FormCatalog.accountStateName(entry.state)

      #expect(entry.id == name || entry.id.hasPrefix("\(name)~"), "\(entry.id) is not \(name)")
      #expect(entry.content(entry.fields).heading != nil, "\(entry.id) has no heading")
      #expect(!entry.words.get(.title).hasPrefix("authHosted."), "\(entry.id) has no words")
    }

    #if canImport(AppKit)
      for entry in catalog.accountEntries {
        for width in [CGFloat(375), CGFloat(catalog.theme.metrics.compact.breakpoint) + 100] {
          let view = ScreenView(
            content: entry.content(entry.fields), theme: catalog.theme,
            appearance: CanopyFormAppearance(colorScheme: .dark),
            fields: .constant(entry.fields), perform: { _ in }
          )
          .environment(\.layoutDirection, .rightToLeft)
          let host = NSHostingView(rootView: view)

          host.frame = CGRect(x: 0, y: 0, width: width, height: 800)
          host.layoutSubtreeIfNeeded()

          #expect(host.fittingSize.width >= 0)
        }
      }
    #endif
  }

  @Test("no catalog state draws a sentence with a placeholder left in it")
  func catalogFillsEveryPlaceholder() throws {
    let catalog = try CatalogCoverage.catalog()

    for entry in catalog.entries {
      let content = String(describing: entry.content(entry.fields, showsCancel: true))

      #expect(!content.contains("{{"), "\(entry.id) leaves a placeholder unfilled")
    }

    for entry in catalog.accountEntries {
      let content = String(describing: entry.content(entry.fields))

      #expect(!content.contains("{{"), "\(entry.id) leaves a placeholder unfilled")
    }

    for load in catalog.loads {
      #expect(
        !String(describing: load.status).contains("{{"),
        "\(load.id) leaves a placeholder unfilled")
    }
  }

  @Test("a list footer with no buttons is left out on a phone, where its note hides")
  func noteOnlyFooter() throws {
    let narrow = ResolvedTheme.Rows.narrowBelow - 1
    let wide = ResolvedTheme.Rows.narrowBelow
    let note = RowsFooter(note: [NoteRun(text: "2 methods", bold: false)], actions: [])
    let button = RowsFooter(
      note: note.note,
      actions: [
        SectionButton(
          label: "Add method", action: .openChange(.addSecondFactor), style: .secondary,
          icon: .plus)
      ])

    #expect(!RowsFooterView.drawn(note, width: narrow))
    #expect(RowsFooterView.drawn(note, width: wide))
    #expect(RowsFooterView.drawn(button, width: narrow))

    // The catalog states whose list ends in a footer holding only its note.
    let catalog = try CatalogCoverage.catalog()

    for id in [
      "account-security/two-step-on", "account-security/two-step-on-trusted~key-unusable",
    ] {
      let entry = try #require(catalog.accountEntry(id), "\(id)")
      let footers = entry.content(entry.fields).sections.flatMap { $0 }.flatMap { block in
        guard case .section(let section) = block else {
          return [RowsFooter]()
        }

        return section.blocks.compactMap {
          if case .rows(let rows) = $0 {
            return rows.footer
          }

          return nil
        }
      }

      #expect(footers.contains { $0.actions.isEmpty }, "\(id) has no footer with its note alone")
    }
  }

  @Test("the catalog draws each state in the real screen view, in every look it switches to")
  func catalogDrawsEveryState() throws {
    #if canImport(AppKit)
      let catalog = try CatalogCoverage.catalog()
      let brand = try FormFixtures.theme {
        $0["brand"] = ["name": "Analytical Engine", "logo": NSNull()]
      }

      for entry in catalog.entries {
        for theme in [catalog.theme, brand] {
          for width in [CGFloat(375), CGFloat(theme.metrics.compact.breakpoint) + 100] {
            let view = ScreenView(
              content: entry.content(entry.fields), theme: theme,
              appearance: CanopyFormAppearance(colorScheme: .dark),
              fields: .constant(entry.fields), perform: { _ in }
            )
            .environment(\.layoutDirection, .rightToLeft)
            let host = NSHostingView(rootView: view)

            host.frame = CGRect(x: 0, y: 0, width: width, height: 800)
            host.layoutSubtreeIfNeeded()

            #expect(host.fittingSize.width >= 0)
          }
        }
      }
    #endif
  }

  @Test("the catalog holds the loading and failed-load states, themed and plain, and draws each")
  func catalogLoadStates() throws {
    let catalog = try CatalogCoverage.catalog()

    #expect(
      catalog.loads.map(\.id) == [
        "load/loading", "load/loading-plain", "load/failed", "load/failed-no-cancel",
        "load/failed-footer", "load/failed-unthemed", "load/failed-unthemed-no-cancel",
        "load/account-failed", "load/account-failed-plain",
      ])

    for load in catalog.loads {
      guard case .failed(let failure, let showsCancel) = load.status else {
        continue
      }

      let content = failure.content(showsCancel: showsCancel)

      #expect(content.blocks.contains { $0 == .paragraph(failure.message) })
      #expect((content.cancel != nil) == showsCancel)

      if !load.themed {
        #expect(
          failure.message
            == (load.id.contains("account") ? FallbackWords.accountMessage : FallbackWords.message))
      }
    }

    #if canImport(AppKit)
      for load in catalog.loads {
        let view = FormStatusView(
          status: load.status, theme: load.themed ? catalog.theme : nil, perform: { _ in })
        let host = NSHostingView(rootView: view)

        host.frame = CGRect(x: 0, y: 0, width: 375, height: 800)
        host.layoutSubtreeIfNeeded()

        #expect(host.fittingSize.width >= 0)
      }
    #endif
  }

  @Test("every kind of block is drawn by some state in the catalog")
  func catalogDrawsEveryKind() throws {
    let catalog = try CatalogCoverage.catalog()
    var kinds = Set<String>()

    func collect(_ blocks: [Block]) {
      for block in blocks {
        kinds.insert(Self.kind(block))

        if case .disclosure(let disclosure) = block {
          collect(disclosure.blocks)
        }

        if case .group(let group) = block {
          collect(group.blocks)
        }

        if case .section(let section) = block {
          collect(section.blocks)
        }

        if case .fieldset(let fieldset) = block {
          collect(fieldset.blocks)
        }

        if case .body(let blocks) = block {
          collect(blocks)
        }

        if case .pair(let first, let second) = block {
          collect([.signupField(first), .signupField(second)])
        }
      }
    }

    for entry in catalog.entries {
      let content = entry.content(entry.fields)

      collect(content.sections.flatMap { $0 })

      if content.progress != nil {
        kinds.insert("stepIndicator")
      }
    }

    for entry in catalog.accountEntries {
      collect(entry.content(entry.fields).sections.flatMap { $0 })
    }

    #expect(kinds == Self.everyKind)
  }

  private static let everyKind: Set<String> = [
    "field", "codeField", "button", "actions", "links", "divider", "providers", "methodRows",
    "footnote",
    "paragraph", "copyBox", "codeGrid", "checkbox", "summary", "whoLine", "consent",
    "stepIndicator", "errorSummary", "signupField", "pair", "disclosure", "step", "notice",
    "group", "section", "rows", "emptyState", "saveBar", "detail", "fieldset", "radios",
    "choice", "hint", "body",
  ]

  private static func kind(_ block: Block) -> String {
    switch block {
    case .field: "field"
    case .codeField: "codeField"
    case .button: "button"
    case .actions: "actions"
    case .links: "links"
    case .divider: "divider"
    case .providers: "providers"
    case .methodRows: "methodRows"
    case .footnote: "footnote"
    case .paragraph: "paragraph"
    case .copyBox: "copyBox"
    case .codeGrid: "codeGrid"
    case .checkbox: "checkbox"
    case .summary: "summary"
    case .whoLine: "whoLine"
    case .consent: "consent"
    case .stepIndicator: "stepIndicator"
    case .errorSummary: "errorSummary"
    case .signupField: "signupField"
    case .pair: "pair"
    case .disclosure: "disclosure"
    case .step: "step"
    case .notice: "notice"
    case .group: "group"
    case .section: "section"
    case .rows: "rows"
    case .emptyState: "emptyState"
    case .saveBar: "saveBar"
    case .detail: "detail"
    case .fieldset: "fieldset"
    case .radios: "radios"
    case .choice: "choice"
    case .hint: "hint"
    case .body: "body"
    }
  }

  @Test("the right-to-left catalog draws the recorded words right to left")
  func catalogRightToLeft() throws {
    let text = try JSONSerialization.data(
      withJSONObject: FormFixtures.recordedAnswer("get_text", inCase: "config-reads"))
    let turned = try JSONDecoder().decode(
      DirectAuthText.self, from: FormCatalogView.rightToLeft(text))

    #expect(turned.direction == .rtl)
    #expect(turned.texts == (try FormFixtures.text()).texts)
  }

  // MARK: - The stylesheet's measures

  @Test("the measures copied from the stylesheet hold the values its rules set")
  func stylesheetMeasures() {
    typealias Theme = ResolvedTheme

    #expect(Theme.unscaled == 1)
    #expect(Theme.opaque == 1)
    #expect(Theme.hairline == 1)
    let weights: [Int] = [
      Theme.Weight.regular, Theme.Weight.medium, Theme.Weight.semibold, Theme.Weight.strong,
      Theme.Weight.bold,
    ]

    #expect(weights == [400, 500, 600, 650, 700])
    #expect([Theme.Context.paddingBlock, Theme.Context.paddingInline] == [3, 12])
    #expect(
      [
        Theme.Progress.gap, Theme.Progress.lift, Theme.Progress.marginBottom,
        Theme.Progress.topMinHeight, Theme.Progress.countFontSize, Theme.Progress.segmentGap,
        Theme.Progress.segmentHeight, Theme.Progress.segmentRadius, Theme.Progress.labelGap,
        Theme.Progress.labelFontSize, Theme.Progress.labelIconGap, Theme.Progress.labelIconSize,
      ]
        == [9, -6, 24, 22, 13.5, 4, 4, 2, 8, 12.5, 4, 13])
    #expect(Theme.Progress.doneOpacity == 0.45)
    #expect(
      [
        Theme.Field.revealFontSize, Theme.Field.revealPaddingInline, Theme.Field.underGap,
        Theme.Field.underFontSize, Theme.Field.errorIconGap, Theme.Field.errorIconLift,
        Theme.Field.countFontSize, Theme.Field.countGap, Theme.Field.longTextMinHeight,
        Theme.Field.chevronSize,
      ] == [14, 14, 8, 14, 6, 2, 12.5, 5, 100, 18])
    #expect(Theme.Field.longTextLineHeight == 1.5)
    #expect(Theme.Field.countShownFrom == 0.8)
    #expect([Theme.Button.spinnerSize, Theme.Button.spinnerLineWidth] == [16, 2])
    #expect(
      [
        Theme.Button.spinnerTurn, Theme.Button.spinnerTurnReduced, Theme.Button.fullTurn,
        Theme.Button.disabledOpacity, Theme.Button.socialLineHeight,
      ] == [0.8, 2.4, 360, 0.5, 1.3])
    #expect(
      [
        Theme.Link.iconSize, Theme.Link.iconGap, Theme.Link.footnotePaddingTop,
        Theme.Link.footnoteFontSize,
      ] == [16, 6, 20, 14.5])
    #expect(
      [Theme.Alert.iconLift, Theme.Alert.listGap, Theme.Alert.listIndent, Theme.Alert.itemGap]
        == [1, 6, 18, 2])
    #expect(
      [Theme.Checkbox.lift, Theme.Checkbox.hintGap, Theme.Checkbox.errorPadding] == [2, 2, 12])
    #expect(
      [
        Theme.Summary.paddingBlock, Theme.Summary.paddingInline, Theme.Summary.termWidth,
        Theme.Summary.columnGap, Theme.Summary.rowPadding, Theme.Summary.fontSize,
        Theme.Summary.termFontSize, Theme.Summary.termLift, Theme.Summary.stackBelow,
        Theme.Summary.stackedGap,
      ] == [4, 14, 104, 12, 9, 14.5, 13.5, 1, 421, 1])
    #expect(
      [Theme.Consent.fontSize, Theme.Consent.indent, Theme.Consent.ruleWidth] == [14, 12, 2])
    #expect(Theme.Consent.lineHeight == 1.55)
    #expect(
      [
        Theme.Who.gap, Theme.Who.paddingBlock, Theme.Who.paddingInline, Theme.Who.fontSize,
        Theme.Who.iconSize, Theme.Who.iconLift,
      ] == [10, 11, 13, 14.5, 18, 2])
    #expect(Theme.Who.lineHeight == 1.5)
    #expect(
      [Theme.Step.gap, Theme.Step.fontSize, Theme.Step.badgeSize, Theme.Step.badgeFontSize]
        == [9, 14.5, 24, 12.5])
    #expect(
      [
        Theme.Copy.lead, Theme.Copy.buttonFontSize, Theme.Copy.buttonPaddingInline,
        Theme.Copy.buttonGap, Theme.Copy.iconSize,
      ] == [6, 14, 14, 6, 16])
    #expect(Theme.Copy.copiedFor == 2_000_000_000)
    #expect([Theme.Disclosure.paddingTop, Theme.Disclosure.openGap] == [12, 4])
    #expect([Theme.Method.detailGap, Theme.Method.selectedRing] == [1, 1])
    let counts: [Int] = [Theme.Codes.lines, Theme.Codes.leastColumns, Theme.Pair.columns]

    #expect(counts == [1, 1, 2])
    #expect(Theme.Codes.leastScale == 0.5)
    #expect(Theme.Field.choiceLines == 1)
    #expect(Theme.naturalLineHeight == 1.2)
    #expect(Theme.mirrored == -1)
    #expect(Theme.Actions.gap == 8)
  }

  @Test("parts stand the body gap apart, blocks inside one the field gap, as the stylesheet")
  func sectionGaps() throws {
    let theme = ResolvedTheme(
      theme: try FormFixtures.theme(), environmentScheme: .light, width: 390)
    let spacing = theme.metrics.spacing

    // `.hp-body{margin-top:24px;gap:var(--hp-field-gap,18px)}`, `.hp-slot+.hp-body{margin-top:18px}`
    #expect(SectionColumn.gap(theme) == 24)
    #expect(BlockColumn.gap(before: .paragraph("p"), theme) == 18)
    #expect([spacing.bodyGap, spacing.fieldGap, spacing.alertBodyGap] == [24, 18, 18])
  }

  // MARK: - Direction

  @Test("only a glyph that points along the line turns around, and only right to left")
  func glyphDirection() {
    #expect(GlyphDirection.turned(pointsAlongLine: true, in: .rightToLeft))
    #expect(!GlyphDirection.turned(pointsAlongLine: true, in: .leftToRight))
    #expect(!GlyphDirection.turned(pointsAlongLine: false, in: .rightToLeft))
    #expect(!GlyphDirection.turned(pointsAlongLine: false, in: .leftToRight))
    #expect(FormSymbol.directional == [.back, .signOut])
    // Named one fixed way round, so the system does not turn them as well.
    #expect(FormSymbol.name(.back) == "chevron.left")
    #expect(FormSymbol.name(.signOut) == "rectangle.portrait.and.arrow.right")
  }

  @Test("codes and addresses read left to right; every other field follows the form")
  func fieldWriting() {
    let roles: [FieldRole] = [
      .username, .email, .currentPassword, .newPassword, .oneTimeCode, .recoveryCode,
      .givenName, .familyName, .text, .longText, .number,
    ]

    for role in roles {
      #expect(
        FieldWriting.of(role: role, mono: true, in: .rightToLeft)
          == FieldWriting(direction: .leftToRight, right: false))
      #expect(
        FieldWriting.of(role: role, mono: false, in: .leftToRight)
          == FieldWriting(direction: .leftToRight, right: false))

      let address = role == .username || role == .email

      #expect(
        FieldWriting.of(role: role, mono: false, in: .rightToLeft)
          == FieldWriting(direction: address ? .leftToRight : .rightToLeft, right: true),
        "\(role)")
    }
  }

  // MARK: - States the review named

  @Test("the recovery codes put Copy and Save or share side by side, Copy saying Copied after")
  func recoveryCodesActions() throws {
    let catalog = try CatalogCoverage.catalog()
    let entry = try #require(catalog.entry("set-up/codes-then-signed-in-verified"))
    let actions = entry.content(entry.fields).blocks.compactMap { block -> [ButtonBlock]? in
      if case .actions(let buttons) = block {
        return buttons
      }

      return nil
    }

    #expect(actions.count == 1)
    #expect(actions.first?.map(\.style) == [.secondary, .secondary])
    #expect(actions.first?.first?.doneLabel != nil)
    #expect(actions.first?.map(\.icon) == [.copy, .share])
  }

  @Test("an invitation read as someone else offers Sign out; read as the invitee, nothing to type")
  func invitationAsOther() throws {
    let catalog = try CatalogCoverage.catalog()
    let other = try #require(catalog.entry("invitation/grant-session-as-other"))
    let invitee = try #require(catalog.entry("invitation/grant-session-as-invitee"))
    let otherBlocks = other.content(other.fields).blocks
    let inviteeBlocks = invitee.content(invitee.fields).blocks

    #expect(
      otherBlocks.contains {
        if case .button(let button) = $0 {
          return button.action == .signOutForInvitation
        }

        return false
      })
    #expect(
      otherBlocks.contains {
        if case .whoLine(let who) = $0 {
          return !who.ok
        }

        return false
      })
    #expect(
      inviteeBlocks.contains {
        if case .whoLine(let who) = $0 {
          return who.ok
        }

        return false
      })
  }

  @Test("line spacing adds what CSS's line height asks beyond the font's own, never less")
  func lineSpacing() {
    #expect(abs(ResolvedTheme.lineSpacing(size: 10, lineHeight: 1.5) - 3) < 0.0001)
    #expect(ResolvedTheme.lineSpacing(size: 10, lineHeight: 1) == 0)
  }

  @Test("two texts stand as far apart as the lines of one, half of each one's line spacing")
  func lineSpacingBetweenTexts() {
    #expect(
      abs(ResolvedTheme.lineSpacing(between: 10, and: 10, lineHeight: 1.5) - 3) < 0.0001)
    #expect(
      abs(ResolvedTheme.lineSpacing(between: 20, and: 10, lineHeight: 1.5) - 4.5) < 0.0001)
    #expect(ResolvedTheme.lineSpacing(between: 10, and: 10, lineHeight: 1) == 0)
  }

  // MARK: - What Return does

  private static func field(_ key: FieldKey, submit: FormAction? = nil) -> Block {
    .field(
      FieldBlock(key: key, role: .text, label: "", submit: submit, accessibilityLabel: ""))
  }

  private static func signup(_ key: String, _ control: SignupFieldBlock.Control) -> SignupFieldBlock
  {
    SignupFieldBlock(
      key: .profile(key), role: .text, control: control, label: "", required: false,
      accessibilityLabel: "")
  }

  @Test("Return moves through a form's fields and presses its action on the last")
  func returnOrder() {
    let main = ButtonBlock(
      label: "", action: .submitSignUp, style: .primary, isMain: true, accessibilityLabel: "")
    let blocks: [Block] = [
      .pair(Self.signup("first", .text), Self.signup("last", .text)),
      Self.field(.email),
      .signupField(Self.signup("team", .dropdown(choices: [], placeholder: ""))),
      .signupField(Self.signup("about", .longText)),
      .signupField(Self.signup("seats", .number)),
      .button(main),
    ]
    let returns = ScreenFields.returns(blocks)

    #expect(returns[.profile("first")]?.next == .profile("last"))
    #expect(returns[.profile("last")]?.next == .email)
    #expect(returns[.email]?.next == .profile("seats"))
    #expect(returns[.profile("seats")]?.next == nil)
    #expect(returns[.profile("seats")]?.submit == .submitSignUp)
    #expect(returns[.profile("team")] == nil)
    #expect(returns[.profile("about")] == nil)
  }

  @Test("Return stays in its own form where a screen holds two")
  func returnPerForm() {
    let blocks: [Block] = [
      Self.field(.email, submit: .requestCode),
      Self.field(.code, submit: .submitCode),
      .disclosure(
        DisclosureBlock(
          title: "", isOpen: true, toggle: .toggleSsoRecovery,
          blocks: [Self.field(.password, submit: .signInWithSsoRecoveryCode)])),
    ]
    let returns = ScreenFields.returns(blocks)

    #expect(returns[.email]?.next == nil)
    #expect(returns[.email]?.submit == .requestCode)
    #expect(returns[.code]?.submit == .submitCode)
    #expect(returns[.password]?.submit == .signInWithSsoRecoveryCode)
  }

  // MARK: - The values a control edits

  @Test("every key edits its own value; a box to tick reads and writes its own")
  func fieldKeys() {
    var fields = FormFields()
    let texts: [FieldKey] = [
      .email, .password, .confirmPassword, .code, .firstName, .lastName, .factorLabel,
      .profile("company"),
    ]

    for (index, key) in texts.enumerated() {
      fields[text: key] = "value \(index)"
    }

    for (index, key) in texts.enumerated() {
      #expect(fields[text: key] == "value \(index)")
    }

    #expect(fields.email == "value 0")
    #expect(fields.profile["company"] == "value 7")

    fields[check: .acknowledgement] = true
    fields[check: .rememberDevice] = true
    fields[check: .profile("terms")] = true

    #expect(fields.acknowledged)
    #expect(fields.rememberDevice)
    #expect(fields.profile["terms"] == "true")

    fields[check: .profile("terms")] = false

    #expect(fields.profile["terms"] == "")
    #expect(fields[text: .acknowledgement] == "")
  }

  // MARK: - A checkbox's label

  @Test("a checkbox label links only its https addresses, as the web form does")
  func checkboxLinks() {
    let label = CheckboxLabel.attributed(
      "I accept the [terms](https://example.test/terms) and [this](javascript:alert)",
      link: ThemeColor("#0066cc"))
    let links = label.runs.compactMap(\.link)

    #expect(links == [URL(string: "https://example.test/terms")])
    #expect(String(label.characters) == "I accept the terms and [this](javascript:alert)")
  }

  // MARK: - Provider marks

  @Test("each provider mark's paths read whole, inside the mark's square")
  func providerMarks() {
    for mark in [ProviderMark.google, .github, .microsoft, .apple] {
      guard let data = ProviderMarkData.of(mark) else {
        Issue.record("no mark for \(mark)")

        continue
      }

      for layer in data.layers {
        let bounds = SVGPath.parse(layer.data).boundingRect

        #expect(!bounds.isEmpty, "\(mark) draws nothing")
        #expect(bounds.minX >= -1 && bounds.maxX <= data.viewBox + 1, "\(mark) leaves its square")
        #expect(bounds.minY >= -1 && bounds.maxY <= data.viewBox + 1, "\(mark) leaves its square")
      }
    }

    #expect(ProviderMarkData.of(.passkey) == nil)
    #expect(ProviderMarkData.of(.generic) == nil)
  }

  @Test("an arc reads as curves through its end point")
  func arcPath() {
    let path = SVGPath.parse("M0 10a10 10 0 0 1 20 0z")
    let bounds = path.boundingRect

    #expect(abs(bounds.minX) < 0.01)
    #expect(abs(bounds.maxX - 20) < 0.01)
    #expect(abs(bounds.minY) < 0.1)
  }

  // MARK: - The model's dispatch

  @Test("a control's action reaches the model: a screen change and a request each move focus")
  func dispatch() async throws {
    let calls = StubCalls()
    let model = SignInModel(
      calls: calls, platform: FormPlatform(passkeys: false, webAuthn: true),
      deviceLanguages: ["en"])

    await model.load()

    let opened = model.focusRequest

    model.perform(.showForgotPassword)

    #expect(model.state?.page == .forgotPassword)
    #expect(model.focusRequest == opened + 1)

    model.perform(.openSignIn)
    model.fields.email = "ada@example.test"
    model.fields.password = "secret"

    let before = model.focusRequest

    model.perform(.signInWithPassword)

    for _ in 0..<10_000 where calls.counts.current.signIns == 0 {
      await Task.yield()
    }

    for _ in 0..<10_000 where model.busy {
      await Task.yield()
    }

    #expect(calls.counts.current.signIns == 1)
    #expect(model.focusRequest > before)
  }

  @Test("the hand-offs and the screen's own actions send nothing from the model")
  func handOffsDoNothing() async {
    let calls = StubCalls()
    let model = SignInModel(
      calls: calls, platform: FormPlatform(passkeys: false, webAuthn: true),
      deviceLanguages: ["en"])

    await model.load()

    let state = model.state

    for action in [
      FormAction.focus(.email), .copy("x"), .signInWithPasskey, .signInWithProvider("google"),
      .share("x"),
    ] {
      model.perform(action)
    }

    #expect(model.state == state)
    #expect(model.busy == false)
  }
}
