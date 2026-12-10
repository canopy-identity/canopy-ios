import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// What each account form screen draws, state by state: every test builds one state from the
/// recorded configuration and the sample reads, with stand-in words that answer `T(key)` for each
/// key, and reads the `ScreenContent` the describers make of it.
private func said(_ key: AccountWordingKey, _ values: String...) -> String {
  ([FormFixtures.said(key)] + values).joined(separator: " ")
}

@Suite("Account screens")
struct AccountScreensTests {
  private static let utc = TimeZone(identifier: "UTC") ?? .current

  // MARK: - Building a state

  private static func config(fields: [[String: Any]]? = nil) throws -> DirectAuthConfig {
    try FormFixtures.config { config in
      // The recorded Environment names no phone app; the account form is drawn for one.
      config["native_passkeys_available"] = true

      if let fields {
        config["signup_fields"] = fields
      }
    }
  }

  private static func screens(
    _ config: DirectAuthConfig, fields: FormFields = FormFields(), activity: FormAction? = nil,
    passkeys: Bool = true, webAuthn: Bool = true, returnURL: Bool = true
  ) throws -> AccountScreens {
    AccountScreens(
      config: config, words: Words(try FormFixtures.accountStandInText()), fields: fields,
      activity: activity.map { Activity(action: $0) },
      platform: FormPlatform(passkeys: passkeys, webAuthn: webAuthn), hasReturnURL: returnURL,
      timeZone: utc)
  }

  private static func draw(
    _ state: AccountState, config: DirectAuthConfig? = nil, fields: FormFields? = nil,
    activity: FormAction? = nil, passkeys: Bool = true, webAuthn: Bool = true,
    returnURL: Bool = true
  ) throws -> ScreenContent {
    let config = try config ?? Self.config()
    var typed = fields ?? FormFields()

    if fields == nil, case .profile(let page) = state.page {
      typed =
        ProfileForm(
          config: config, words: Words(try FormFixtures.accountStandInText()), profile: page.profile
        ).fields
    }

    return try screens(
      config, fields: typed, activity: activity, passkeys: passkeys, webAuthn: webAuthn,
      returnURL: returnURL
    ).describe(state.inCatalog())
  }

  private static func sections(_ content: ScreenContent) -> [SectionBlock] {
    content.sections.flatMap { $0 }.compactMap {
      if case .section(let section) = $0 {
        return section
      }

      return nil
    }
  }

  private static func rows(_ section: SectionBlock) -> RowsBlock? {
    section.blocks.lazy.compactMap {
      if case .rows(let rows) = $0 {
        return rows
      }

      return nil
    }.first
  }

  private static func saveBar(_ content: ScreenContent) -> SaveBarBlock? {
    content.sections.flatMap { $0 }.lazy.compactMap {
      if case .saveBar(let bar) = $0 {
        return bar
      }

      return nil
    }.first
  }

  /// The profile field `key`, as drawn.
  private static func field(_ content: ScreenContent, _ key: FieldKey) -> SignupFieldBlock? {
    for block in content.blocks {
      switch block {
      case .signupField(let field) where field.key == key:
        return field
      case .pair(let first, let second):
        if first.key == key {
          return first
        }

        if second.key == key {
          return second
        }
      default:
        continue
      }
    }

    return nil
  }

  private static func run(_ text: String, bold: Bool = false) -> NoteRun {
    NoteRun(text: text, bold: bold)
  }

  // MARK: - The frame

  @Test("the security settings have the heading, the subtitle, the tabs and the wide column")
  func securityFrame() throws {
    let content = try Self.draw(AccountState(.security(AccountSamples.plain())))

    #expect(content.heading == said(.title))
    #expect(content.subtitle == said(.subtitle))
    #expect(content.wide)
    #expect(content.sectionsOnCard)
    #expect(content.back == nil)
    #expect(
      content.tabs
        == TabsBlock(
          tabs: [
            TabsBlock.Tab(
              label: said(.tabsSecurity), icon: .shield, current: true,
              action: .showAccountTab(.security)),
            TabsBlock.Tab(
              label: said(.tabsProfile), icon: .user, current: false,
              action: .showAccountTab(.profile)),
          ],
          accessibilityLabel: said(.tabsLabel)))
  }

  @Test("a message sits in the alert slot above the sections")
  func securityAlert() throws {
    let alert = FormMessage(tone: .error, text: "R(server_error)")
    let content = try Self.draw(AccountState(.security(AccountSamples.plain()), alert: alert))

    #expect(content.alert == alert)
  }

  // MARK: - How you sign in

  @Test("how you sign in: the address, the password, and adding a passkey")
  func signInRowsPlain() throws {
    let content = try Self.draw(AccountState(.security(AccountSamples.plain())))
    let section = try #require(Self.sections(content).first)

    #expect(section.title == said(.signInSectionTitle))
    #expect(section.detail == said(.signInSectionDetail))
    #expect(section.icon == .lock)
    #expect(
      Self.rows(section)?.rows == [
        ListRow(
          mark: .icon(.mail), title: said(.signInEmailLabel), detail: AccountSamples.email,
          action: .button(label: said(.signInChange), action: .openChange(.changeEmail))),
        ListRow(
          mark: .icon(.lock), title: said(.signInPasswordLabel), detail: said(.passwordSet),
          action: .button(label: said(.signInChange), action: .openChange(.password))),
        ListRow(
          mark: .icon(.key), title: said(.signInPasskeyLabel),
          detail: said(.signInPasskeyAddDetail),
          action: .button(
            label: said(.signInPasskeyAddLink), action: .openChange(.addSignInPasskey))),
      ])
    #expect(Self.rows(section)?.footer == nil)
  }

  @Test("adding a sign-in passkey is absent on a device without passkeys")
  func signInRowsNoPasskeys() throws {
    let content = try Self.draw(
      AccountState(.security(AccountSamples.plain())), passkeys: false)
    let rows = try #require(Self.sections(content).first.flatMap(Self.rows))

    #expect(rows.rows.map(\.title) == [said(.signInEmailLabel), said(.signInPasswordLabel)])
  }

  @Test("an address managed elsewhere has no Change, and a password to set says how")
  func signInRowsManagedAndSet() throws {
    var data = try AccountSamples.plain()

    data.security = try AccountSamples.security {
      $0["can_add_second_factor"] = false
      $0["can_add_sign_in_passkey"] = false
      $0["can_change_password"] = false
      $0["can_set_password"] = true
      $0["can_change_email"] = false
    }

    let content = try Self.draw(AccountState(.security(data)))
    let rows = try #require(Self.sections(content).first.flatMap(Self.rows))

    #expect(
      rows.rows == [
        ListRow(
          mark: .icon(.mail), title: said(.signInEmailLabel),
          detail: "\(AccountSamples.email) · \(said(.signInEmailManaged))"),
        ListRow(
          mark: .icon(.lock), title: said(.signInPasswordLabel),
          detail: "\(said(.passwordNotSet)) · \(said(.signInNotSetDetail))",
          action: .button(label: said(.passwordSetLink), action: .openChange(.password))),
      ])
  }

  @Test("a password the person may neither change nor set has no row")
  func signInRowsNoPassword() throws {
    var data = try AccountSamples.plain()

    data.security = try AccountSamples.security {
      $0["can_change_password"] = false
      $0["can_add_sign_in_passkey"] = false
    }

    let content = try Self.draw(AccountState(.security(data)))
    let rows = try #require(Self.sections(content).first.flatMap(Self.rows))

    #expect(rows.rows.map(\.title) == [said(.signInEmailLabel)])
  }

  @Test("sign-in passkeys, linked accounts and providers to link each have a row")
  func signInRowsFull() throws {
    let content = try Self.draw(AccountState(.security(AccountSamples.full())))
    let rows = try #require(Self.sections(content).first.flatMap(Self.rows)).rows

    #expect(rows.count == 6)
    #expect(
      rows[2]
        == ListRow(
          mark: .icon(.key), title: "MacBook Touch ID",
          detail: "\(said(.signInPasskeyLabel)) · \(said(.factorsLastUsed, "Nov 2, 2026"))",
          action: .menu(
            label: said(.twoStepActions, "MacBook Touch ID"),
            items: [
              MenuItem(
                label: said(.factorsRemoveLink), action: .openChange(.removeFactor("f1")),
                danger: true)
            ])))
    #expect(rows[3].title == said(.signInPasskeyLabel))
    #expect(
      rows[4]
        == ListRow(
          mark: .provider(.google), title: "Google",
          detail: "\(AccountSamples.email) · \(said(.linkedAccountsLinkedOn, "Mar 14, 2026"))",
          action: .menu(
            label: said(.twoStepActions, "Google"),
            items: [
              MenuItem(
                label: said(.linkedAccountsUnlinkLink), action: .openChange(.unlink("l1")),
                danger: true)
            ])))
    #expect(
      rows[5]
        == ListRow(
          mark: .provider(.github), title: "GitHub", detail: said(.linkedAccountsNotLinked),
          action: .button(
            label: said(.linkedAccountsLinkLink), action: .openChange(.link("github")))))
  }

  @Test("with no return address, no provider is offered to link")
  func signInRowsNoReturnURL() throws {
    let content = try Self.draw(
      AccountState(.security(AccountSamples.full())), returnURL: false)
    let rows = try #require(Self.sections(content).first.flatMap(Self.rows)).rows

    #expect(!rows.contains { $0.title == "GitHub" })
    #expect(rows.contains { $0.title == "Google" })
  }

  @Test("a provider of a kind Canopy has no mark for wears the generic one")
  func providerMarks() {
    #expect(AccountScreens.mark("google") == .google)
    #expect(AccountScreens.mark("oidc") == .generic)
    #expect(AccountScreens.mark("passkey") == .generic)
  }

  // MARK: - Two-step verification

  @Test("two-step verification off: the warning badge and the first method to set up")
  func twoStepOff() throws {
    let content = try Self.draw(AccountState(.security(AccountSamples.plain())))
    let section = try #require(Self.sections(content).dropFirst().first)

    #expect(section.title == said(.twoStepSectionTitle))
    #expect(section.detail == said(.twoStepOffDetail))
    #expect(section.badge == BadgeBlock(text: said(.twoStepStateOff), tone: .warning))
    #expect(
      section.blocks == [
        .emptyState(
          EmptyStateBlock(
            icon: .key, title: said(.twoStepEmptyTitle), detail: said(.twoStepEmptyDetail),
            action: SectionButton(
              label: said(.twoStepSetUpFirst), action: .openChange(.addSecondFactor),
              style: .primary, icon: .plus)))
      ])
  }

  @Test("a security key this device cannot use is the only method: nothing offers to add one")
  func twoStepKeyUnusable() throws {
    var off = try AccountSamples.plain()
    var on = try AccountSamples.full()

    off.security = try AccountSamples.security { $0["second_factor_kinds"] = ["webauthn"] }
    on.security = try AccountSamples.security {
      $0["two_step_enabled"] = true
      $0["second_factor_kinds"] = ["webauthn"]
    }

    let empty = try #require(
      Self.sections(try Self.draw(AccountState(.security(off)), webAuthn: false)).dropFirst()
        .first)
    let listed = try #require(
      Self.sections(try Self.draw(AccountState(.security(on)), webAuthn: false)).dropFirst()
        .first)

    #expect(
      empty.blocks == [
        .emptyState(
          EmptyStateBlock(
            icon: .key, title: said(.twoStepEmptyTitle), detail: said(.twoStepEmptyDetail),
            action: nil))
      ])
    #expect(try #require(Self.rows(listed)).footer?.actions == [])

    // An authenticator app is still offered, so Add method stays.
    let both = try #require(
      Self.sections(
        try Self.draw(AccountState(.security(AccountSamples.full())), webAuthn: false)
      ).dropFirst().first)

    #expect(try #require(Self.rows(both)).footer?.actions.map(\.label) == [said(.twoStepAddMethod)])
  }

  @Test("two-step verification is left out when it is off and cannot be set up")
  func twoStepHidden() throws {
    var data = try AccountSamples.plain()

    data.security = try AccountSamples.security { $0["can_add_second_factor"] = false }

    let content = try Self.draw(AccountState(.security(data)))

    #expect(
      Self.sections(content).map(\.title) == [
        said(.signInSectionTitle), said(.signedInSectionTitle),
      ])
  }

  @Test("two-step verification on: each method, the recovery codes, and the footer")
  func twoStepOn() throws {
    let content = try Self.draw(AccountState(.security(AccountSamples.full())))
    let section = try #require(Self.sections(content).dropFirst().first)
    let rows = try #require(Self.rows(section))

    #expect(section.detail == said(.twoStepSectionDetail))
    #expect(section.badge == BadgeBlock(text: said(.twoStepStateOn)))
    #expect(
      rows.rows == [
        ListRow(
          mark: .icon(.phone), title: "Authenticator",
          detail:
            "T(authHosted.mfaManage.factors.types.totp) · \(said(.factorsLastUsed, "Nov 2, 2026"))",
          action: .menu(
            label: said(.twoStepActions, "Authenticator"),
            items: [
              MenuItem(
                label: said(.factorsRemoveLink), action: .openChange(.removeFactor("f2")),
                danger: true)
            ])),
        ListRow(
          mark: .icon(.key), title: "YubiKey 5C",
          badges: [BadgeBlock(text: said(.factorsNotAllowed), tone: .warning)],
          detail: "T(authHosted.mfaManage.factors.types.webauthn) · \(said(.factorsNeverUsed))",
          action: .menu(
            label: said(.twoStepActions, "YubiKey 5C"),
            items: [
              MenuItem(
                label: said(.factorsRemoveLink), action: .openChange(.removeFactor("f3")),
                danger: true)
            ])),
        ListRow(
          mark: .icon(.codes), title: said(.twoStepCodesTitle),
          detail: said(.twoStepCodesDetail, "8"),
          action: .link(label: said(.twoStepNewCodes), action: .openChange(.regenerateCodes))),
      ])
    #expect(
      rows.footer
        == RowsFooter(
          note: [
            Self.run(said(.twoStepFooterMethods) + " "), Self.run("2", bold: true),
            Self.run(" · "), Self.run(said(.twoStepFooterNotAllowed) + " "),
            Self.run("1", bold: true),
          ],
          actions: [
            SectionButton(
              label: said(.twoStepAddMethod), action: .openChange(.addSecondFactor),
              style: .secondary, icon: .plus)
          ]))
  }

  @Test("with every method accepted and none to add, the footer has the count alone")
  func twoStepSettled() throws {
    var data = try AccountSamples.full()

    data.factors = data.factors.filter(\.allowed)
    data.security = try AccountSamples.security {
      $0["can_add_second_factor"] = false
      $0["recovery_codes_remaining"] = 3
    }

    let content = try Self.draw(AccountState(.security(data)))
    let rows = try #require(Self.sections(content).dropFirst().first.flatMap(Self.rows))

    #expect(
      rows.footer
        == RowsFooter(
          note: [Self.run(said(.twoStepFooterMethods) + " "), Self.run("1", bold: true)],
          actions: []))
    #expect(rows.rows.last?.detail == said(.twoStepCodesDetail, "3"))
  }

  // MARK: - Where you're signed in

  @Test("this device alone: its badge, no Sign out, and the count")
  func sessionsThisDevice() throws {
    let content = try Self.draw(AccountState(.security(AccountSamples.plain())))
    let section = try #require(Self.sections(content).last)
    let rows = try #require(Self.rows(section))

    #expect(section.title == said(.signedInSectionTitle))
    #expect(section.icon == .laptop)
    #expect(
      rows.rows == [
        ListRow(
          mark: .icon(.phone), title: FormFixtures.said(.deviceName, "Safari", "iOS"),
          badges: [BadgeBlock(text: said(.sessionsThisDevice))],
          detail: "\(said(.sessionsSignedIn, "Nov 2, 2026")) · 203.0.113.7")
      ])
    #expect(
      rows.footer
        == RowsFooter(
          note: [Self.run(said(.sessionsFooterCount) + " "), Self.run("1", bold: true)],
          actions: [
            SectionButton(
              label: said(.signedInSignOutEverywhereElse), action: .openChange(.signOutEverywhere),
              style: .danger, icon: .signOut)
          ]))
  }

  @Test("other sessions: named for their device, each with Sign out, and the total beyond them")
  func sessionsOthers() throws {
    let content = try Self.draw(AccountState(.security(AccountSamples.full())))
    let rows = try #require(
      Self.sections(content).first { $0.title == said(.signedInSectionTitle) }.flatMap(Self.rows))

    #expect(
      rows.rows.map(\.title) == [
        FormFixtures.said(.deviceName, "Safari", "iOS"),
        FormFixtures.said(.deviceName, "Chrome", "macOS"),
        FormFixtures.said(.deviceName, "Firefox", "Windows"),
        said(.sessionsUnknownDevice),
      ])
    #expect(
      rows.rows.map(\.mark) == [.icon(.phone), .icon(.laptop), .icon(.laptop), .icon(.question)])
    #expect(rows.rows[2].detail == said(.sessionsSignedIn, "Nov 2, 2026"))
    #expect(
      rows.rows[1].action
        == .menu(
          label: said(.twoStepActions, FormFixtures.said(.deviceName, "Chrome", "macOS")),
          items: [
            MenuItem(
              label: said(.sessionsSignOutLink), action: .signOutSession("s2"), acts: true,
              danger: true)
          ]))
    #expect(
      rows.footer?.note == [
        Self.run(said(.sessionsFooterMore) + " "), Self.run("4", bold: true), Self.run(" "),
        Self.run("12", bold: true),
      ])
  }

  @Test("while a request is out, every row menu's action is disabled")
  func sessionsBusy() throws {
    let content = try Self.draw(
      AccountState(.security(AccountSamples.full())), activity: .signOutSession("s2"))
    let items = Self.sections(content).compactMap(Self.rows).flatMap(\.rows).compactMap { row in
      if case .menu(_, let items)? = row.action {
        return items
      }

      return nil
    }.flatMap { $0 }

    let acting = items.filter { $0.acts }
    let routing = items.filter { !$0.acts }

    #expect(!acting.isEmpty)
    #expect(acting.allSatisfy { $0.disabled })
    #expect(routing.allSatisfy { !$0.disabled })
  }

  // MARK: - Trusted devices

  @Test("trusted devices: each named, with Stop trusting, and Stop trusting all")
  func trustedDevices() throws {
    let content = try Self.draw(AccountState(.security(AccountSamples.full())))
    let section = try #require(Self.sections(content).last)
    let rows = try #require(Self.rows(section))
    let chrome = FormFixtures.said(.deviceName, "Chrome", "macOS")

    #expect(section.title == said(.signedInTrustedTitle))
    #expect(section.detail == said(.signedInTrustedDetail))
    #expect(section.icon == .shield)
    #expect(
      rows.rows == [
        ListRow(
          mark: .icon(.laptop), title: chrome,
          detail: said(.trustedDevicesLastSeen, "Nov 20, 2026"),
          action: .menu(
            label: said(.twoStepActions, chrome),
            items: [
              MenuItem(
                label: said(.signedInStopTrusting), action: .stopTrustingDevice("d1"), acts: true,
                danger: true)
            ])),
        ListRow(
          mark: .icon(.laptop), title: said(.trustedDevicesUnnamedDevice),
          detail: said(.trustedDevicesLastSeen, "Nov 20, 2026"),
          action: .menu(
            label: said(.twoStepActions, said(.trustedDevicesUnnamedDevice)),
            items: [
              MenuItem(
                label: said(.signedInStopTrusting), action: .stopTrustingDevice("d2"), acts: true,
                danger: true)
            ])),
      ])
    #expect(
      rows.footer
        == RowsFooter(
          note: [Self.run(said(.signedInFooterTrusted) + " "), Self.run("2", bold: true)],
          actions: [
            SectionButton(
              label: said(.signedInStopTrustingAll), action: .openChange(.stopTrustingDevices),
              style: .secondary, icon: .shieldOff)
          ]))
  }

  @Test("with no trusted device the section is left out")
  func noTrustedDevices() throws {
    let content = try Self.draw(AccountState(.security(AccountSamples.plain())))

    #expect(!Self.sections(content).contains { $0.title == said(.signedInTrustedTitle) })
  }

  // MARK: - Device names

  @Test("a device is named for its browser on its system, whichever is known, or the fallback")
  func deviceNames() throws {
    let words = Words(try FormFixtures.accountStandInText())

    #expect(
      DeviceNames.name(AccountSamples.windowsFirefox, fallback: "?", words: words)
        == FormFixtures.said(.deviceName, "Firefox", "Windows"))
    #expect(
      DeviceNames.name(
        "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/131.0 Safari/537.36 Edg/131.0",
        fallback: "?", words: words) == FormFixtures.said(.deviceName, "Edge", "Linux"))
    #expect(DeviceNames.name("curl/8.4.0", fallback: "?", words: words) == "?")
    #expect(
      DeviceNames.name("Mozilla/5.0 (Windows NT 10.0)", fallback: "?", words: words) == "Windows")
    #expect(DeviceNames.name(nil, fallback: "?", words: words) == "?")
    #expect(DeviceNames.name("", fallback: "?", words: words) == "?")
    #expect(DeviceNames.icon("Mozilla/5.0 (Linux; Android 14) Mobile") == .phone)
    #expect(DeviceNames.icon(AccountSamples.macChrome) == .laptop)
    #expect(DeviceNames.icon(nil) == .question)
  }

  // MARK: - The profile

  private static func ownFields(locked: Set<String> = ["employee_id"]) throws -> DirectAuthConfig {
    try config(fields: AccountSamples.profileFields(locked: locked))
  }

  private static func answered(managed: Bool = false) throws -> AccountProfile {
    try AccountSamples.profile {
      $0["profile"] = AccountSamples.answers
      $0["name_managed"] = managed
    }
  }

  @Test("the profile: the names, the details, a field the person may not change, the save bar")
  func profileOpen() throws {
    let config = try Self.ownFields()
    let content = try Self.draw(
      AccountState(.profile(ProfilePage(profile: Self.answered()))), config: config)
    let sections = Self.sections(content)
    let app = config.productDisplayName

    #expect(content.heading == said(.title))
    #expect(content.tabs?.tabs.map(\.current) == [false, true])
    #expect(!content.sectionsOnCard)
    #expect(sections.map(\.title) == [said(.profileSectionTitle), said(.profileDetailsTitle)])
    #expect(sections.map(\.icon) == [.user, .codes])
    #expect(
      sections.map(\.detail) == [said(.profileSectionDetail), said(.profileDetailsDetail, app)])
    #expect(Self.field(content, .firstName)?.label == said(.profileFirstLabel))
    #expect(Self.field(content, .firstName)?.maxLength == ProfileForm.nameMaxLength)
    #expect(Self.field(content, .lastName)?.label == said(.profileLastLabel))

    let locked = try #require(Self.field(content, .profile("employee_id")))

    #expect(locked.readOnly)
    #expect(locked.shown == "E-1815")
    #expect(locked.locked == said(.profileLocked, app))
    #expect(Self.field(content, .profile("company"))?.readOnly == false)
    #expect(Self.field(content, .profile("company"))?.locked == nil)
    #expect(
      Self.saveBar(content)
        == SaveBarBlock(
          state: .clean, saving: false, note: said(.profileFooterPlain), discard: nil, save: nil))
    #expect(content.focus == nil)
  }

  @Test("a profile with no fields of the Environment's own asks the names alone")
  func profileNamesOnly() throws {
    let content = try Self.draw(
      AccountState(.profile(ProfilePage(profile: AccountSamples.profile()))), config: Self.config())

    #expect(Self.sections(content).map(\.title) == [said(.profileSectionTitle)])
    #expect(Self.saveBar(content)?.state == .clean)
  }

  @Test("names managed elsewhere are shown read-only, with why")
  func profileManaged() throws {
    let content = try Self.draw(
      AccountState(.profile(ProfilePage(profile: Self.answered(managed: true)))),
      config: Self.ownFields())
    let names = try #require(Self.sections(content).first)

    guard case .pair(let first, let last) = names.blocks.first else {
      Issue.record("the names are not side by side")

      return
    }

    #expect(first.readOnly && last.readOnly)
    #expect(first.shown == "Ada")
    #expect(last.shown == "Lovelace")
    #expect(names.blocks.last == .detail(said(.profileManaged)))
    #expect(Self.saveBar(content) != nil)
  }

  @Test("with nothing the person may change, there is no save bar")
  func profileReadOnly() throws {
    let content = try Self.draw(
      AccountState(.profile(ProfilePage(profile: Self.answered(managed: true)))),
      config: Self.ownFields(locked: [
        "company", "about", "team", "seats", "newsletter", "employee_id",
      ]))

    #expect(Self.saveBar(content) == nil)
    #expect(Self.sections(content).count == 2)
  }

  @Test("edited: the save bar counts the unsaved changes and offers Discard and Save")
  func profileUnsaved() throws {
    var page = ProfilePage(profile: try Self.answered())
    var fields = FormFields(
      firstName: "Augusta", lastName: "Lovelace",
      profile: ProfileForm.formValues(try Self.answered().profile))

    page.edited = true
    fields.profile["newsletter"] = ""

    let content = try Self.draw(
      AccountState(.profile(page)), config: Self.ownFields(), fields: fields)
    let bar = try #require(Self.saveBar(content))

    #expect(bar.state == .unsaved)
    #expect(bar.note == said(.profileFooterUnsaved, "2"))
    #expect(bar.discard?.label == said(.profileDiscard))
    #expect(bar.discard?.action == .discardProfile)
    #expect(bar.save?.label == said(.profileSave))
    #expect(bar.save?.action == .saveProfile)
    #expect(!bar.saving)
  }

  @Test("edited back to what is saved: everything is saved, with nothing to press")
  func profileEditedClean() throws {
    var page = ProfilePage(profile: try Self.answered())

    page.edited = true

    let bar = try #require(
      Self.saveBar(try Self.draw(AccountState(.profile(page)), config: Self.ownFields())))

    #expect(bar == SaveBarBlock(state: .clean, saving: false, note: said(.profileFooterClean)))
  }

  @Test("saving: the save bar says so and Save says it is saving")
  func profileSaving() throws {
    var page = ProfilePage(profile: try Self.answered())
    let fields = FormFields(
      firstName: "Augusta", lastName: "Lovelace",
      profile: ProfileForm.formValues(try Self.answered().profile))

    page.edited = true

    let config = try Self.ownFields()
    let content = try Self.draw(
      AccountState(.profile(page)), config: config, fields: fields, activity: .saveProfile)

    #expect(Self.saveBar(content)?.saving == true)
    #expect(
      try Self.screens(config, activity: .saveProfile).busyLabel(.saveProfile)
        == said(.profileSaving))
  }

  @Test("just saved: the save bar says the changes were saved")
  func profileSaved() throws {
    let content = try Self.draw(
      AccountState(.profile(ProfilePage(profile: Self.answered(), saved: true))),
      config: Self.ownFields())

    #expect(
      Self.saveBar(content)
        == SaveBarBlock(state: .saved, saving: false, note: said(.profileFooterSaved)))
  }

  private static func problem(_ key: String, _ code: String) throws -> SignupFieldProblem {
    try AccountSamples.decode(["key": key, "code": code, "message": ""])
  }

  @Test("a save refused for one field: its message under it, focus on it, the bar says to fix it")
  func profileRefusedOne() throws {
    var fields = FormFields(
      firstName: "Ada", lastName: "Lovelace",
      profile: ProfileForm.formValues(try Self.answered().profile))

    fields.profile["company"] = ""

    let page = ProfilePage(
      profile: try Self.answered(), problems: [try Self.problem("company", "required")])
    let content = try Self.draw(
      AccountState(.profile(page)), config: Self.ownFields(), fields: fields)
    let bar = try #require(Self.saveBar(content))

    #expect(Self.field(content, .profile("company"))?.error != nil)
    #expect(content.focus == .field(.profile("company")))
    #expect(bar.state == .refused)
    #expect(bar.note == said(.profileFooterRefused, "1"))
    #expect(bar.save != nil && bar.discard != nil)
    #expect(!content.blocks.contains { if case .errorSummary = $0 { true } else { false } })
  }

  @Test("a save refused for two fields: the summary first, and focus on it")
  func profileRefusedTwo() throws {
    let page = ProfilePage(
      profile: try Self.answered(),
      problems: [try Self.problem("company", "required"), try Self.problem("seats", "too_high")])
    let content = try Self.draw(AccountState(.profile(page)), config: Self.ownFields())

    guard case .errorSummary(let summary) = content.sections.first?.first else {
      Issue.record("the summary is not first")

      return
    }

    #expect(summary.items.count == 2)
    #expect(content.focus == .errorSummary)
    #expect(Self.saveBar(content)?.note == said(.profileFooterRefused, "2"))
  }

  @Test("a refusal for a field the page does not ask says the fields changed")
  func profileStray() throws {
    let page = ProfilePage(
      profile: try Self.answered(), problems: [try Self.problem("retired", "not_asked")])
    let content = try Self.draw(AccountState(.profile(page)), config: Self.ownFields())

    #expect(content.alert == FormMessage(tone: .error, text: said(.profileFieldsChanged)))
    #expect(Self.saveBar(content)?.state == .clean)
  }

  @Test("a profile changed elsewhere says so above the fields")
  func profileConflict() throws {
    let alert = FormMessage(tone: .error, text: said(.profileConflict))
    let content = try Self.draw(
      AccountState(.profile(ProfilePage(profile: Self.answered())), alert: alert),
      config: Self.ownFields())

    #expect(content.alert == alert)
  }

  @Test("a required field emptied is marked by the input checks")
  func profileInvalid() throws {
    var page = ProfilePage(profile: try Self.answered())
    var state = AccountState(.profile(page))
    var fields = FormFields(
      firstName: "Ada", lastName: "Lovelace",
      profile: ProfileForm.formValues(try Self.answered().profile))

    page.edited = true
    state.page = .profile(page)
    state.invalid = [
      InvalidInput(key: .profile("company"), problem: .required, action: .saveProfile)
    ]
    fields.profile["company"] = ""

    let content = try Self.draw(state, config: Self.ownFields(), fields: fields)

    #expect(Self.field(content, .profile("company"))?.error != nil)
    #expect(Self.field(content, .profile("about"))?.error == nil)
  }

  // MARK: - The profile's change

  @Test("the change sends each field the person may change, by its type")
  func profileChange() throws {
    let config = try Self.ownFields()
    let words = Words(try FormFixtures.accountStandInText())
    let form = ProfileForm(config: config, words: words, profile: try Self.answered())
    var typed = form.fields

    typed.profile["company"] = "  Babbage & Co  "
    typed.profile["about"] = "one\r\ntwo"
    typed.profile["seats"] = "12"
    typed.profile["newsletter"] = ""
    typed.profile["team"] = ""

    let change = form.change(typed)

    #expect(change["company"] == .some(.text("Babbage & Co")))
    #expect(change["about"] == .some(.text("one\ntwo")))
    #expect(change["seats"] == .some(.number(12)))
    #expect(change["newsletter"] == .some(.flag(false)))
    #expect(change.keys.contains("team"))
    #expect(change["team"] == .some(nil))
    #expect(change["employee_id"] == nil)
    #expect(form.changed(typed) == 5)

    typed.profile["seats"] = "twelve"

    #expect(form.change(typed)["seats"] == .some(.text("twelve")))
  }

  @Test("an optional box never ticked is not sent; text never given and left empty is not sent")
  func profileChangeUnanswered() throws {
    let config = try Self.ownFields()
    let words = Words(try FormFixtures.accountStandInText())
    let form = ProfileForm(config: config, words: words, profile: try AccountSamples.profile())

    #expect(form.change(form.fields).isEmpty)
    #expect(form.changed(form.fields) == 0)
  }

  // MARK: - The session ending

  @Test("the session ended: the quiet clock, the heading and what to do")
  func ended() throws {
    let content = try Self.draw(AccountState(.ended))

    #expect(content.heading == said(.expiredTitle))
    #expect(content.subtitle == said(.sessionExpired))
    #expect(content.mark == ScreenMark(icon: .clock, tone: .quiet))
    #expect(content.tabs == nil)
    #expect(content.sections.isEmpty)
  }

  @Test("signed out everywhere: the success mark, the heading and what to do")
  func signedOut() throws {
    let content = try Self.draw(AccountState(.signedOut))

    #expect(content.heading == said(.sessionsSignedOutTitle))
    #expect(content.subtitle == said(.sessionsSignedOutBody))
    #expect(content.mark == ScreenMark(icon: .signOut, tone: .success))
  }

  // MARK: - The change screens

  /// A state of every change screen, as the routes reach them.
  static func changePages() throws -> [AccountPage] {
    let enrollment: TotpEnrollmentStart = try AccountSamples.decode([
      "enrollment_token": "e", "otpauth_uri": "otpauth://totp/Example:ada", "manual_entry_key": "K",
    ])

    return [
      .password(ChangeForm()),
      .email(EmailPage()),
      .emailCode(email: AccountSamples.email),
      .linked(LinkedPage(action: .link, id: "github", name: "GitHub")),
      .linked(LinkedPage(action: .unlink, id: "l1", name: "Google")),
      .stepUp(StepUpPage(purpose: .add)),
      .firstProof(FirstProofPage(purpose: .add)),
      .addMethod,
      .addTotp(TotpSetupPage(enrollment: enrollment)),
      .addWebAuthn(passkey: true, failed: false),
      .addWebAuthn(passkey: false, failed: false),
      .codes(CodesPage(codes: ["aaaa-bbbb"])),
      .confirm(.signOutEverywhere),
      .confirm(.revokeAllDevices),
    ]
  }

  @Test("every screen has the footer")
  func footerEverywhere() throws {
    let config = try FormFixtures.config {
      var branding = $0["branding"] as? [String: Any] ?? [:]

      branding["support_url"] = "mailto:help@example.test"
      branding["attribution"] = true
      $0["branding"] = branding
    }

    for page in try Self.changePages() + [.ended, .signedOut, .security(AccountSamples.plain())] {
      #expect(try Self.draw(AccountState(page), config: config).footer != nil)
    }
  }
}
