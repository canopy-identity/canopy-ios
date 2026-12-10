import Canopy
import Foundation

extension Screens {
  /// "Accept your invitation", as `#acceptInvite`, chosen by the invitation: `activate` asks
  /// for the names, the Environment's sign-up fields and a new password twice; `password_reset`
  /// for a new password twice; `add_to_app` and `grant` for the person's own password, or for
  /// nothing while they are signed in here as the invited address. Accept is never drawn where
  /// the API would refuse it.
  func acceptInvite(_ page: AcceptInvitePage, alert: FormMessage?) -> ScreenContent {
    guard page.refusal == nil, let invite = page.invite else {
      return inviteRefusal(page.refusal ?? .invalid, endedAt: page.endedAt)
    }

    if let accepted = page.accepted {
      return inviteAccepted(accepted)
    }

    let intent = invite.intent
    let isReset = intent == .passwordReset
    let heading = t(isReset ? .acceptInviteResetTitle : .acceptInviteTitle)
    let context =
      !isReset && !invite.appName.isEmpty
      ? t(.acceptInviteInvitedTo, ["app": .init(invite.appName)]) : nil
    let summary = offerSummary(invite)
    let consent: Block? =
      intent == .grant
      ? invite.organizationName.map { .consent(t(.acceptInviteConsent, ["org": .init($0)])) }
      : nil
    // Shown, not sent: the invitation already names the address.
    let readOnlyEmail = field(
      .email, .email, label: t(.acceptInviteEmailLabel), readOnly: true)
    let submit = Block.button(button(t(.acceptInviteSubmit), .acceptInvitation))

    if intent == .grant || intent == .addToApp {
      return proveItIsYou(
        page, invite, alert: alert,
        shared: (heading, context, summary, consent, readOnlyEmail, submit))
    }

    let password = field(
      .password, .newPassword, label: t(.acceptInvitePasswordLabel),
      error: page.errorField == .password ? t(.acceptInviteChooseDifferent) : nil,
      submit: .acceptInvitation)
    let confirm = field(
      .confirmPassword, .newPassword, label: t(.acceptInviteConfirmLabel),
      note: t(
        .acceptInvitePolicyHint,
        [
          "min": .init(config.passwordPolicy.minLength),
          "max": .init(config.passwordPolicy.maxLength),
        ]),
      error: page.errorField == .confirmPassword ? t(.acceptInviteEnterSameTwice) : nil,
      submit: .acceptInvitation)

    // A new person is asked what the invitation's Environment asks at sign-up, the address
    // shown and not typed; a reset asks a password. Where the list places the password, both
    // password fields go there; a list without one, and a reset, ask them last.
    let asked =
      intent == .activate
      ? askFields(
        invite.signupFields ?? [],
        problems: page.problems,
        nameLabels: (t(.acceptInviteFirstNameLabel), t(.acceptInviteLastNameLabel)),
        email: readOnlyEmail,
        password: password,
        confirm: confirm) : nil
    let placed = asked?.blocks.contains { $0 == .field(password) } ?? false
    var blocks: [Block] = asked?.summary.map { [.errorSummary($0)] } ?? []

    if asked != nil, let summary {
      blocks.append(summary)
    }

    blocks += asked?.blocks ?? []
    blocks += placed ? [] : [.field(password), .field(confirm)]
    blocks.append(
      .button(
        button(t(isReset ? .acceptInviteResetSubmit : .acceptInviteSubmit), .acceptInvitation)))

    let focus: FocusTarget =
      switch page.errorField {
      case .confirmPassword:
        .field(.confirmPassword)
      case .password:
        .field(.password)
      case nil:
        asked?.summary != nil
          ? .errorSummary
          : .field(asked?.refused.first ?? asked?.opening ?? .password)
      }

    return ScreenContent(
      heading: heading,
      subtitle: t(isReset ? .acceptInviteSubtitlePasswordReset : .acceptInviteSubtitleActivate),
      context: context,
      alert: asked?.stray == true
        ? FormMessage(tone: .error, text: t(.commonGenericError)) : alert,
      focus: focus,
      sections: [blocks]
    )
  }

  /// Someone already holding an account proves it is them. Which way is open to them decides
  /// what the screen draws: nothing to type while signed in here as the invited address; Sign
  /// out while signed in as someone else; their password; or, where the invitation takes no
  /// password, signing in first.
  private func proveItIsYou(
    _ page: AcceptInvitePage, _ invite: InvitationInfo, alert: FormMessage?,
    shared: (
      heading: String, context: String?, summary: Block?, consent: Block?, email: FieldBlock,
      submit: Block
    )
  ) -> ScreenContent {
    let email = invite.email
    let isGrant = invite.intent == .grant
    // The API says whether the person signed in here is the invitee, from the token the
    // invitation was read with; absent, nobody is.
    let invitee = page.preferPassword ? nil : invite.signedInAsInvitee
    let passwordAllowed = invite.proofMethods.contains(.password)
    let optional = { (block: Block?) in block.map { [$0] } ?? [] }

    if invitee == true {
      return ScreenContent(
        heading: shared.heading,
        subtitle: t(.acceptInviteSubtitleGrantSession, ["email": .init(email)]),
        context: shared.context,
        alert: alert,
        sections: [
          optional(shared.summary) + [
            .field(shared.email),
            .whoLine(
              WhoLineBlock(
                text: t(.acceptInviteSignedInAs, ["email": .init(email)]), icon: .user, ok: true)),
          ] + optional(shared.consent) + [shared.submit]
        ]
      )
    }

    if invitee == false {
      // The API never names who is signed in; the client knows it when the session is its own.
      let who = signedInEmail.map {
        Block.whoLine(
          WhoLineBlock(
            text: t(
              .acceptInviteSignedInAsOther, ["signedIn": .init($0), "email": .init(email)]),
            icon: .user, ok: false))
      }

      return ScreenContent(
        heading: shared.heading,
        subtitle: t(.acceptInviteSubtitleGrant),
        context: shared.context,
        alert: alert,
        sections: [
          optional(shared.summary) + optional(who) + [
            .button(
              button(
                t(.acceptInviteSignOut), .signOutForInvitation, style: .secondary, isMain: false,
                icon: .signOut)),
            passwordAllowed
              ? .links([link(t(.acceptInviteUsePassword), .useInvitePassword)])
              : .paragraph(t(.acceptInviteSignOutThenReopen, ["email": .init(email)])),
          ]
        ]
      )
    }

    if !passwordAllowed {
      let required =
        invite.requiresSso
        ? invite.organizationName.map { t(.acceptInviteSignInRequiredSso, ["org": .init($0)]) }
        : nil

      return ScreenContent(
        heading: shared.heading,
        subtitle: t(.acceptInviteSubtitleGrant),
        context: shared.context,
        alert: alert,
        sections: [
          optional(shared.summary) + [
            .whoLine(
              WhoLineBlock(text: required ?? t(.acceptInviteSignInRequired), icon: .sso, ok: false))
          ] + optional(shared.consent) + [
            .button(button(t(.acceptInviteSignInToAccept), .signInFromInvitation)),
            .paragraph(t(.acceptInviteSignInThenReopen)),
          ]
        ]
      )
    }

    let password = field(
      .password, .currentPassword, label: t(.acceptInvitePasswordLabel),
      note: isGrant ? t(.acceptInviteExistingPasswordHint) : nil,
      error: page.errorField == .password ? t(.acceptInviteCheckPassword) : nil,
      submit: .acceptInvitation)

    return ScreenContent(
      heading: shared.heading,
      subtitle: t(isGrant ? .acceptInviteSubtitleGrant : .acceptInviteSubtitleAddToApp),
      context: shared.context,
      alert: alert,
      focus: .field(.password),
      sections: [
        optional(shared.summary) + [.field(shared.email), .field(password)]
          + optional(shared.consent) + [shared.submit]
      ]
    )
  }

  /// What the invitation offers in an organization: the organization, the access, when it
  /// starts and ends, and who sent it.
  private func offerSummary(_ invite: InvitationInfo) -> Block? {
    guard let organization = invite.organizationName else {
      return nil
    }

    let formats = Formats(language: words.text.language)
    let when = [
      startsLater(invite.effectiveFrom).map {
        t(.acceptInviteStarts, ["date": .init(formats.inviteDate($0))])
      },
      invite.effectiveTo.map { t(.acceptInviteEnds, ["date": .init(formats.inviteDate($0))]) },
    ].compactMap { $0 }.joined(separator: " · ")
    var items = [
      SummaryBlock.Item(term: t(.acceptInviteSummaryOrganization), value: organization),
      SummaryBlock.Item(
        term: t(.acceptInviteSummaryAccess),
        value: accessLine(
          organization: organization, node: invite.nodeName, role: invite.roleName)),
    ]

    if !when.isEmpty {
      items.append(SummaryBlock.Item(term: t(.acceptInviteSummaryWhen), value: when))
    }

    if let inviter = invite.inviterName {
      items.append(SummaryBlock.Item(term: t(.acceptInviteSummaryFrom), value: inviter))
    }

    return .summary(SummaryBlock(items: items, accessibilityLabel: t(.acceptInviteSummaryLabel)))
  }

  /// "Agent at EU Office", "Agent at Acme", or the access with no role, as `#accessLine`.
  func accessLine(organization: String?, node: String?, role: String?) -> String {
    guard let role else {
      return t(.acceptInviteAccessNoRole)
    }

    return t(
      .acceptInviteAccessAt, ["role": .init(role), "place": .init(node ?? organization ?? "")])
  }

  /// `value` when it is a time still to come.
  private func startsLater(_ value: String?) -> String? {
    guard let value, let date = Formats.parse(value), date > now else {
      return nil
    }

    return value
  }

  /// Why the invitation can no longer be accepted, each reason in its own words, as
  /// `#inviteRefusal`. Signing in is the way on for someone who now holds an account.
  func inviteRefusal(_ refusal: InviteRefusal, endedAt: String?) -> ScreenContent {
    let mark = Self.inviteRefusalMark(refusal)

    switch refusal {
    case .windowEnded:
      return ScreenContent(
        heading: t(.acceptInviteWindowEndedTitle),
        subtitle: endedAt.map {
          t(
            .acceptInviteWindowEndedBody,
            ["date": .init(Formats(language: words.text.language).inviteDate($0))])
        } ?? t(.acceptInviteUnavailableBody),
        mark: mark)
    case .unavailable, .inactive:
      return ScreenContent(
        heading: t(.acceptInviteUnavailableTitle),
        subtitle: t(
          refusal == .inactive ? .acceptInviteInactiveBody : .acceptInviteUnavailableBody),
        mark: mark)
    case .invalid, .expired, .revoked, .accepted, .superseded:
      let (title, body): (WordingKey, WordingKey) =
        switch refusal {
        case .expired:
          (.acceptInviteExpiredTitle, .acceptInviteExpiredBody)
        case .revoked:
          (.acceptInviteRevokedTitle, .acceptInviteRevokedBody)
        case .accepted:
          (.acceptInviteAcceptedTitle, .acceptInviteAcceptedBody)
        case .superseded:
          (.acceptInviteSupersededTitle, .acceptInviteSupersededBody)
        default:
          (.acceptInviteInvalidTitle, .acceptInviteInvalidBody)
        }

      return ScreenContent(
        heading: t(title),
        subtitle: t(body),
        mark: mark,
        sections: [
          refusal == .accepted
            ? [.links([link(t(.commonSignIn), .signInFromInvitation)])] : []
        ])
    }
  }

  /// The mark each refused invitation wears.
  static func inviteRefusalMark(_ refusal: InviteRefusal) -> ScreenMark {
    switch refusal {
    case .expired, .windowEnded:
      return ScreenMark(icon: .clock, tone: .quiet)
    case .accepted:
      return ScreenMark(icon: .success, tone: .success)
    case .superseded:
      return ScreenMark(icon: .mail, tone: .quiet)
    case .invalid, .revoked, .unavailable, .inactive:
      return ScreenMark(icon: .lock, tone: .quiet)
    }
  }

  /// The invitation accepted, said from what accepting did, with the way on, as
  /// `#inviteAccepted`. Accepting opens no session: signing in follows, with the address in.
  func inviteAccepted(_ accepted: AcceptedInvitation) -> ScreenContent {
    let isReset = accepted.intent == .passwordReset

    guard let organization = accepted.organizationName else {
      // An Account invitation into no Environment names no application, and leaves nowhere to
      // sign in yet.
      if accepted.appName == nil, !isReset {
        return ScreenContent(
          heading: t(.acceptInviteTitle),
          alert: FormMessage(tone: .success, text: t(.acceptInviteSuccessDirectoryOnly)))
      }

      return ScreenContent(
        heading: t(isReset ? .acceptInviteResetTitle : .acceptInviteTitle),
        alert: FormMessage(tone: .success, text: t(.acceptInviteSuccess)),
        sections: [[.links([link(t(.commonSignIn), .signInFromInvitation)])]])
    }

    let access = accessLine(
      organization: organization, node: accepted.nodeName, role: accepted.roleName)
    let exit = Block.button(button(t(.acceptInviteContinue), .signInFromInvitation))
    let mark = ScreenMark(icon: .success, tone: .success)

    if accepted.alreadyMember {
      return ScreenContent(
        heading: t(.acceptInviteAlreadyMemberTitle, ["org": .init(organization)]),
        subtitle: accepted.roleName == nil
          ? nil : t(.acceptInviteAlreadyMemberAccess, ["access": .init(access)]),
        mark: mark,
        sections: [[exit]])
    }

    let line =
      startsLater(accepted.effectiveFrom).map {
        t(
          .acceptInviteJoinedStarts,
          [
            "access": .init(access),
            "date": .init(Formats(language: words.text.language).inviteDate($0)),
          ])
      } ?? t(.acceptInviteJoinedAccess, ["access": .init(access)])

    return ScreenContent(
      heading: t(.acceptInviteJoinedTitle, ["org": .init(organization)]),
      subtitle: accepted.intent == .grant
        ? "\(line) \(t(.acceptInviteJoinedOthersUnchanged))" : line,
      mark: mark,
      sections: [[exit]])
  }
}
