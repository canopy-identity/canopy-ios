import Canopy
import Foundation

extension AccountScreens {
  /// The security settings, as `#securityPage` draws them: how you sign in, two-step
  /// verification while it is on or can be set up, where you're signed in, and the trusted
  /// devices while there are any.
  func security(_ data: AccountOverview, alert: FormMessage?) -> ScreenContent {
    let security = data.security
    let secondFactors = data.factors.filter(\.countsAsSecondFactor)
    let twoStepOn = !secondFactors.isEmpty
    let twoStepShown = twoStepOn || security.canAddSecondFactor
    var sections: [SectionBlock] = [
      SectionBlock(
        title: m(.signInSectionTitle), detail: m(.signInSectionDetail), icon: .lock,
        blocks: [.rows(RowsBlock(rows: signInRows(data)))])
    ]

    if twoStepShown {
      sections.append(
        SectionBlock(
          title: m(.twoStepSectionTitle),
          detail: twoStepOn ? m(.twoStepSectionDetail) : m(.twoStepOffDetail),
          icon: .key,
          badge: twoStepOn
            ? BadgeBlock(text: m(.twoStepStateOn))
            : BadgeBlock(text: m(.twoStepStateOff), tone: .warning),
          blocks: [twoStep(security, secondFactors)]))
    }

    sections.append(
      SectionBlock(
        title: m(.signedInSectionTitle), detail: m(.signedInSectionDetail), icon: .laptop,
        blocks: [.rows(sessions(data.sessions, total: data.sessionsTotal))]))

    if !data.devices.isEmpty {
      sections.append(
        SectionBlock(
          title: m(.signedInTrustedTitle), detail: m(.signedInTrustedDetail), icon: .shield,
          blocks: [.rows(trusted(data.devices))]))
    }

    return ScreenContent(
      heading: m(.title), subtitle: m(.subtitle), alert: alert,
      sections: sections.map { [.section($0)] }, tabs: tabs(.security), wide: true,
      sectionsOnCard: true)
  }

  /// How you sign in: the address, the password, the passkeys that are not a second factor, and
  /// the providers. A row is left out only when there is nothing the person could do or know
  /// there; on this device, adding a passkey needs passkeys, and linking a provider needs the
  /// app's return address.
  private func signInRows(_ data: AccountOverview) -> [ListRow] {
    let security = data.security
    let profile = data.profile
    var rows = [
      ListRow(
        mark: .icon(.mail), title: m(.signInEmailLabel),
        detail: security.canChangeEmail
          ? profile.email : "\(profile.email) · \(m(.signInEmailManaged))",
        action: security.canChangeEmail
          ? .button(label: m(.signInChange), action: .openChange(.changeEmail)) : nil)
    ]

    if security.canChangePassword || security.canSetPassword {
      rows.append(
        ListRow(
          mark: .icon(.lock), title: m(.signInPasswordLabel),
          detail: security.canChangePassword
            ? m(.passwordSet) : "\(m(.passwordNotSet)) · \(m(.signInNotSetDetail))",
          action: .button(
            label: security.canChangePassword ? m(.signInChange) : m(.passwordSetLink),
            action: .openChange(.password))))
    }

    for factor in data.factors where !factor.countsAsSecondFactor {
      rows.append(
        ListRow(
          mark: .icon(.key), title: factor.label,
          detail: "\(m(.signInPasskeyLabel)) · \(lastUse(factor))",
          action: removeMenu(factor)))
    }

    if security.canAddSignInPasskey && platform.passkeys {
      rows.append(
        ListRow(
          mark: .icon(.key), title: m(.signInPasskeyLabel), detail: m(.signInPasskeyAddDetail),
          action: .button(
            label: m(.signInPasskeyAddLink), action: .openChange(.addSignInPasskey))))
    }

    for link in data.links {
      rows.append(
        ListRow(
          mark: .provider(Self.mark(link.kind?.rawValue ?? "oidc")), title: link.label,
          detail: [link.email, m(.linkedAccountsLinkedOn, ["date": .init(date(link.linkedAt))])]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
          action: .menu(
            label: actions(link.label),
            items: [
              MenuItem(
                label: m(.linkedAccountsUnlinkLink), action: .openChange(.unlink(link.id)),
                danger: true)
            ])))
    }

    if hasReturnURL {
      for provider in security.linkableSocialProviders {
        rows.append(
          ListRow(
            mark: .provider(Self.mark(provider.kind)), title: provider.label,
            detail: m(.linkedAccountsNotLinked),
            action: .button(
              label: m(.linkedAccountsLinkLink), action: .openChange(.link(provider.slug)))))
      }
    }

    return rows
  }

  /// Two-step verification: the empty state with the first method to set up, or the second
  /// factors, the recovery codes, and the footer.
  private func twoStep(_ security: AccountSecurity, _ secondFactors: [AccountFactor]) -> Block {
    guard !secondFactors.isEmpty else {
      return .emptyState(
        EmptyStateBlock(
          icon: .key, title: m(.twoStepEmptyTitle), detail: m(.twoStepEmptyDetail),
          action: canAddMethod(security)
            ? SectionButton(
              label: m(.twoStepSetUpFirst), action: .openChange(.addSecondFactor),
              style: .primary, icon: .plus) : nil))
    }

    var rows = secondFactors.map { factor in
      ListRow(
        mark: .icon(factor.type == .totp ? .phone : .key), title: factor.label,
        badges: factor.allowed ? [] : [BadgeBlock(text: m(.factorsNotAllowed), tone: .warning)],
        detail: "\(factorType(factor)) · \(lastUse(factor))",
        action: removeMenu(factor))
    }

    rows.append(
      ListRow(
        mark: .icon(.codes), title: m(.twoStepCodesTitle),
        detail: m(.twoStepCodesDetail, ["count": .init(security.recoveryCodesRemaining)]),
        action: .link(label: m(.twoStepNewCodes), action: .openChange(.regenerateCodes))))

    let notAllowed = secondFactors.filter { !$0.allowed }.count
    var notes = note(.twoStepFooterMethods, ["count": secondFactors.count])

    if notAllowed > 0 {
      notes.append(NoteRun(text: " · ", bold: false))
      notes += note(.twoStepFooterNotAllowed, ["count": notAllowed])
    }

    return .rows(
      RowsBlock(
        rows: rows,
        footer: RowsFooter(
          note: notes,
          actions: canAddMethod(security)
            ? [
              SectionButton(
                label: m(.twoStepAddMethod), action: .openChange(.addSecondFactor),
                style: .secondary, icon: .plus)
            ] : [])))
  }

  /// Where you're signed in: each session, this one marked, every other with Sign out.
  private func sessions(_ listed: [AccountSession], total: Int) -> RowsBlock {
    let rows = listed.map { session in
      let name = DeviceNames.name(
        session.userAgent, fallback: m(.sessionsUnknownDevice), words: words)

      return ListRow(
        mark: .icon(DeviceNames.icon(session.userAgent)), title: name,
        badges: session.isCurrent ? [BadgeBlock(text: m(.sessionsThisDevice))] : [],
        detail: [m(.sessionsSignedIn, ["date": .init(date(session.createdAt))]), session.ipAddress]
          .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "),
        action: session.isCurrent
          ? nil
          : .menu(
            label: actions(name),
            items: [
              MenuItem(
                label: m(.sessionsSignOutLink), action: .signOutSession(session.id), acts: true,
                danger: true, disabled: activity != nil)
            ]))
    }

    return RowsBlock(
      rows: rows,
      footer: RowsFooter(
        note: total > listed.count
          ? note(.sessionsFooterMore, ["shown": listed.count, "total": total])
          : note(.sessionsFooterCount, ["count": listed.count]),
        actions: [
          SectionButton(
            label: m(.signedInSignOutEverywhereElse), action: .openChange(.signOutEverywhere),
            style: .danger, icon: .signOut)
        ]))
  }

  /// The trusted devices, each with Stop trusting.
  private func trusted(_ devices: [TrustedDevice]) -> RowsBlock {
    RowsBlock(
      rows: devices.map { device in
        let name = DeviceNames.name(
          device.label, fallback: m(.trustedDevicesUnnamedDevice), words: words)

        return ListRow(
          mark: .icon(.laptop), title: name,
          detail: m(.trustedDevicesLastSeen, ["date": .init(date(device.lastSeenAt))]),
          action: .menu(
            label: actions(name),
            items: [
              MenuItem(
                label: m(.signedInStopTrusting), action: .stopTrustingDevice(device.id),
                acts: true, danger: true, disabled: activity != nil)
            ]))
      },
      footer: RowsFooter(
        note: note(.signedInFooterTrusted, ["count": devices.count]),
        actions: [
          SectionButton(
            label: m(.signedInStopTrustingAll), action: .openChange(.stopTrustingDevices),
            style: .secondary, icon: .shieldOff)
        ]))
  }

  /// What a row's menu is called: "iPhone actions".
  private func actions(_ name: String) -> String {
    m(.twoStepActions, ["name": .init(name)])
  }

  /// A passkey's or a second factor's menu, which removes it.
  private func removeMenu(_ factor: AccountFactor) -> RowAction {
    .menu(
      label: actions(factor.label),
      items: [
        MenuItem(
          label: m(.factorsRemoveLink), action: .openChange(.removeFactor(factor.id)),
          danger: true)
      ])
  }

  private func lastUse(_ factor: AccountFactor) -> String {
    factor.lastUsedAt.map { m(.factorsLastUsed, ["date": .init(date($0))]) }
      ?? m(.factorsNeverUsed)
  }

  /// A factor's type, by the key its type names (`factors.types.<type>`).
  private func factorType(_ factor: AccountFactor) -> String {
    words.get(raw: "authHosted.mfaManage.factors.types.\(factor.type.rawValue)")
  }
}
