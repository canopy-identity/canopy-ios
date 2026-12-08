import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// What `standInText` answers for `key`, with `values` filled in.
private func said(_ key: WordingKey, _ values: String...) -> String {
  ([FormFixtures.said(key)] + values).joined(separator: " ")
}

/// What the invitation screen draws, state by state: every refusal, every way an invitation is
/// accepted, and what accepting did. Built on stand-in words, as `SignInScreensTests` is.
@Suite("Invitation screens")
struct SignInInvitationScreensTests {
  /// The moment the screens are drawn at, so a start date is to come or past.
  private static let now = Date(timeIntervalSince1970: 1_800_000_000)
  private static let later = "2030-01-01T00:00:00.000Z"
  private static let earlier = "2020-01-01T00:00:00.000Z"

  private static func flow() throws -> SignInFlow {
    let config = try FormFixtures.config()

    return SignInFlow(
      config: config, words: Words(try FormFixtures.standInText()),
      platform: FormPlatform(passkeys: false, webAuthn: true), hasReturnURL: true)
  }

  private static func draw(
    _ page: AcceptInvitePage, alert: FormMessage? = nil, signedIn: String? = nil,
    activity: FormAction? = nil
  ) throws -> ScreenContent {
    Screens(
      flow: try flow(), fields: SignInFields(), activity: activity.map { Activity(action: $0) },
      signedInEmail: signedIn, now: now
    ).describe(SignInState(.acceptInvite(page), alert: alert).inCatalog())
  }

  private static func page(
    _ change: (inout [String: Any]) -> Void = { _ in },
    edit: (inout AcceptInvitePage) -> Void = { _ in }
  ) throws -> AcceptInvitePage {
    var page = AcceptInvitePage(token: "invite", invite: try FormFixtures.invitation(change))

    edit(&page)

    return page
  }

  /// An invitation for someone who holds an account, into an organization.
  private static func joining(
    _ intent: String, _ change: @escaping (inout [String: Any]) -> Void = { _ in }
  )
    -> (inout [String: Any]) -> Void
  {
    { json in
      json["intent"] = intent
      json["organization_name"] = "Initrode"
      json["role_name"] = "Member"
      json["proof_methods"] = ["password", "session"]
      json["signup_fields"] = NSNull()
      change(&json)
    }
  }

  private static func fields(_ content: ScreenContent) -> [FieldBlock] {
    content.blocks.compactMap {
      if case .field(let field) = $0 {
        return field
      }

      return nil
    }
  }

  private static func buttons(_ content: ScreenContent) -> [ButtonBlock] {
    content.blocks.compactMap {
      if case .button(let button) = $0 {
        return button
      }

      return nil
    }
  }

  private static func links(_ content: ScreenContent) -> [LinkBlock] {
    content.blocks.flatMap { block -> [LinkBlock] in
      if case .links(let links) = block {
        return links
      }

      return []
    }
  }

  private static func whoLines(_ content: ScreenContent) -> [WhoLineBlock] {
    content.blocks.compactMap {
      if case .whoLine(let line) = $0 {
        return line
      }

      return nil
    }
  }

  private static func summary(_ content: ScreenContent) -> SummaryBlock? {
    content.blocks.lazy.compactMap {
      if case .summary(let summary) = $0 {
        return summary
      }

      return nil
    }.first
  }

  private static func signupKeys(_ content: ScreenContent) -> [FieldKey] {
    content.blocks.flatMap { block -> [FieldKey] in
      switch block {
      case .signupField(let field):
        return [field.key]
      case .pair(let first, let second):
        return [first.key, second.key]
      case .field(let field):
        return [field.key]
      default:
        return []
      }
    }
  }

  // MARK: - Refused

  @Test(
    "refused: each reason in its own words, with its mark",
    arguments: [
      (
        InviteRefusal.invalid, WordingKey.acceptInviteInvalidTitle,
        WordingKey.acceptInviteInvalidBody
      ),
      (.expired, .acceptInviteExpiredTitle, .acceptInviteExpiredBody),
      (.revoked, .acceptInviteRevokedTitle, .acceptInviteRevokedBody),
      (.superseded, .acceptInviteSupersededTitle, .acceptInviteSupersededBody),
      (.unavailable, .acceptInviteUnavailableTitle, .acceptInviteUnavailableBody),
      (.inactive, .acceptInviteUnavailableTitle, .acceptInviteInactiveBody),
    ])
  func refused(_ refusal: InviteRefusal, _ title: WordingKey, _ body: WordingKey) throws {
    let content = try Self.draw(AcceptInvitePage(token: "invite", refusal: refusal))

    #expect(content.heading == said(title))
    #expect(content.subtitle == said(body))
    #expect(content.mark == Screens.inviteRefusalMark(refusal))
    #expect(content.blocks.isEmpty)
  }

  @Test("refused, the marks: a clock for time, a letter for a newer one, a lock for the rest")
  func refusalMarks() {
    #expect(Screens.inviteRefusalMark(.expired) == ScreenMark(icon: .clock, tone: .quiet))
    #expect(Screens.inviteRefusalMark(.windowEnded) == ScreenMark(icon: .clock, tone: .quiet))
    #expect(Screens.inviteRefusalMark(.superseded) == ScreenMark(icon: .mail, tone: .quiet))
    #expect(Screens.inviteRefusalMark(.accepted) == ScreenMark(icon: .success, tone: .success))

    for refusal in [InviteRefusal.invalid, .revoked, .unavailable, .inactive] {
      #expect(Screens.inviteRefusalMark(refusal) == ScreenMark(icon: .lock, tone: .quiet))
    }
  }

  @Test("refused, already accepted: says so, with Sign in")
  func refusedAccepted() throws {
    let content = try Self.draw(AcceptInvitePage(token: "invite", refusal: .accepted))

    #expect(content.heading == said(.acceptInviteAcceptedTitle))
    #expect(Self.links(content).map(\.action) == [.signInFromInvitation])
    #expect(Self.links(content).first?.label == said(.commonSignIn))
  }

  @Test("refused, window ended: the day it ended")
  func windowEnded() throws {
    let content = try Self.draw(
      AcceptInvitePage(token: "invite", refusal: .windowEnded, endedAt: Self.earlier))

    #expect(content.heading == said(.acceptInviteWindowEndedTitle))
    #expect(content.subtitle == said(.acceptInviteWindowEndedBody, "1 January 2020"))
  }

  @Test("refused, window ended with no day named: the access is unavailable")
  func windowEndedNoDay() throws {
    let content = try Self.draw(AcceptInvitePage(token: "invite", refusal: .windowEnded))

    #expect(content.subtitle == said(.acceptInviteUnavailableBody))
  }

  @Test("refused on opening, with no invitation and no reason: not valid")
  func noInvitation() throws {
    let content = try Self.draw(AcceptInvitePage(token: ""))

    #expect(content.heading == said(.acceptInviteInvalidTitle))
  }

  // MARK: - A new person

  @Test("activate: the names, the address shown, the password twice, focus on the first name")
  func activate() throws {
    let content = try Self.draw(try Self.page())
    let email = try #require(Self.fields(content).first { $0.key == .email })
    let confirm = try #require(Self.fields(content).first { $0.key == .confirmPassword })

    #expect(content.heading == said(.acceptInviteTitle))
    #expect(content.subtitle == said(.acceptInviteSubtitleActivate))
    #expect(content.context == said(.acceptInviteInvitedTo, "Analytical Engine"))
    #expect(
      Self.signupKeys(content) == [.firstName, .lastName, .email, .password, .confirmPassword])
    #expect(email.readOnly)
    #expect(
      confirm.note
        == said(
          .acceptInvitePolicyHint, "\(try Self.flow().config.passwordPolicy.minLength)",
          "\(try Self.flow().config.passwordPolicy.maxLength)"))
    #expect(content.focus == .field(.firstName))
    #expect(Self.buttons(content).map(\.action) == [.acceptInvitation])
    #expect(Self.buttons(content).first?.label == said(.acceptInviteSubmit))
    #expect(Self.summary(content) == nil)
  }

  @Test("activate, the customer's fields: asked where the list places them, passwords last")
  func activateCustomerFields() throws {
    let content = try Self.draw(
      try Self.page {
        $0["signup_fields"] = [
          ["key": "first_name", "type": "built_in", "required": true],
          ["key": "email", "type": "built_in", "required": true],
          [
            "key": "company", "type": "short_text", "required": true, "label": "Company",
            "person_can_see": true, "person_can_edit": true,
          ],
        ]
      })

    #expect(
      Self.signupKeys(content) == [
        .firstName, .email, .profile("company"), .password, .confirmPassword,
      ])
  }

  @Test("activate, fields refused: each beside its field, the list first, focused")
  func activateRefused() throws {
    let content = try Self.draw(
      try Self.page {
        $0["signup_fields"] = [
          ["key": "first_name", "type": "built_in", "required": true],
          ["key": "email", "type": "built_in", "required": true],
          [
            "key": "company", "type": "short_text", "required": true, "label": "Company",
            "person_can_see": true, "person_can_edit": true,
          ],
          ["key": "password", "type": "built_in", "required": true],
        ]
      } edit: {
        $0.problems = [
          SignupFieldProblem(
            key: "first_name", code: .required, maxLength: nil, min: nil, max: nil, message: ""),
          SignupFieldProblem(
            key: "company", code: .required, maxLength: nil, min: nil, max: nil, message: ""),
        ]
      })

    #expect(content.focus == .errorSummary)
    guard case .errorSummary? = content.blocks.first else {
      Issue.record("no list of refused fields first")

      return
    }
  }

  @Test("activate, a refusal naming no field drawn: the general sentence")
  func activateStray() throws {
    let content = try Self.draw(
      try Self.page { _ in
      } edit: {
        $0.problems = [
          SignupFieldProblem(
            key: "nickname", code: .required, maxLength: nil, min: nil, max: nil, message: "")
        ]
      })

    #expect(content.alert == FormMessage(tone: .error, text: said(.commonGenericError)))
  }

  @Test("activate, passwords not the same: the second marked and focused, the sentence above")
  func activateMismatch() throws {
    let alert = FormMessage(tone: .error, text: said(.acceptInviteMismatch))
    let content = try Self.draw(
      try Self.page { _ in
      } edit: {
        $0.errorField = .confirmPassword
      }, alert: alert)

    #expect(
      Self.fields(content).first { $0.key == .confirmPassword }?.error
        == said(.acceptInviteEnterSameTwice))
    #expect(content.focus == .field(.confirmPassword))
    #expect(content.alert == alert)
  }

  @Test("activate, password refused: choose a different one, focused")
  func activatePasswordRefused() throws {
    let content = try Self.draw(
      try Self.page { _ in
      } edit: {
        $0.errorField = .password
      })

    #expect(
      Self.fields(content).first { $0.key == .password }?.error
        == said(.acceptInviteChooseDifferent))
    #expect(content.focus == .field(.password))
  }

  @Test("activate into an organization: the summary above the fields")
  func activateSummary() throws {
    let content = try Self.draw(
      try Self.page {
        $0["organization_name"] = "Initrode"
        $0["role_name"] = "Member"
      })

    #expect(
      Self.summary(content)?.items.map(\.term)
        == [said(.acceptInviteSummaryOrganization), said(.acceptInviteSummaryAccess)])
  }

  @Test("activate, Accept pressed: busy, nothing else pressable")
  func activateBusy() throws {
    let content = try Self.draw(try Self.page(), activity: .acceptInvitation)
    let accept = try #require(Self.buttons(content).first)

    #expect(accept.busy)
    #expect(Self.fields(content).allSatisfy { $0.disabled })
  }

  // MARK: - A password reset

  @Test("password reset: the password twice, its own heading and button, no invitation line")
  func passwordReset() throws {
    let content = try Self.draw(try Self.page { $0["intent"] = "password_reset" })

    #expect(content.heading == said(.acceptInviteResetTitle))
    #expect(content.subtitle == said(.acceptInviteSubtitlePasswordReset))
    #expect(content.context == nil)
    #expect(Self.signupKeys(content) == [.password, .confirmPassword])
    #expect(content.focus == .field(.password))
    #expect(Self.buttons(content).first?.label == said(.acceptInviteResetSubmit))
  }

  // MARK: - Someone who holds an account

  @Test("grant, signed in as the invitee: nothing to type, who is signed in, consent, Accept")
  func grantSignedInAsInvitee() throws {
    let content = try Self.draw(
      try Self.page(Self.joining("grant") { $0["signed_in_as_invitee"] = true }))

    #expect(content.subtitle == said(.acceptInviteSubtitleGrantSession, "grace@example.test"))
    #expect(Self.fields(content).map(\.key) == [.email])
    #expect(
      Self.whoLines(content) == [
        WhoLineBlock(
          text: said(.acceptInviteSignedInAs, "grace@example.test"), icon: .user, ok: true)
      ])
    #expect(content.blocks.contains(.consent(said(.acceptInviteConsent, "Initrode"))))
    #expect(Self.buttons(content).map(\.action) == [.acceptInvitation])
  }

  @Test("grant, signed in as someone else: who, Sign out, and the password instead")
  func grantSignedInAsOther() throws {
    let content = try Self.draw(
      try Self.page(Self.joining("grant") { $0["signed_in_as_invitee"] = false }),
      signedIn: "ada@example.test")

    #expect(content.subtitle == said(.acceptInviteSubtitleGrant))
    #expect(
      Self.whoLines(content).first?.text
        == said(.acceptInviteSignedInAsOther, "ada@example.test", "grace@example.test"))
    #expect(Self.buttons(content).map(\.action) == [.signOutForInvitation])
    #expect(Self.buttons(content).first?.icon == .signOut)
    #expect(Self.buttons(content).first?.style == .secondary)
    #expect(Self.links(content).map(\.action) == [.useInvitePassword])
    #expect(Self.fields(content).isEmpty)
  }

  @Test("grant, signed in as someone the client cannot name: no line saying who")
  func grantSignedInAsUnnamed() throws {
    let content = try Self.draw(
      try Self.page(Self.joining("grant") { $0["signed_in_as_invitee"] = false }))

    #expect(Self.whoLines(content).isEmpty)
  }

  @Test("grant, signed in as someone else, no password taken: sign out, then open the link again")
  func grantSignedInAsOtherNoPassword() throws {
    let content = try Self.draw(
      try Self.page(
        Self.joining("grant") {
          $0["signed_in_as_invitee"] = false
          $0["proof_methods"] = ["session"]
        }), signedIn: "ada@example.test")

    #expect(
      content.blocks.last == .paragraph(said(.acceptInviteSignOutThenReopen, "grace@example.test")))
    #expect(Self.links(content).isEmpty)
  }

  @Test("grant, signed out, no password taken: sign in first, single sign-on named")
  func grantSignInRequiredSso() throws {
    let content = try Self.draw(
      try Self.page(
        Self.joining("grant") {
          $0["proof_methods"] = ["session"]
          $0["requires_sso"] = true
        }))

    #expect(
      Self.whoLines(content) == [
        WhoLineBlock(text: said(.acceptInviteSignInRequiredSso, "Initrode"), icon: .sso, ok: false)
      ])
    #expect(Self.buttons(content).map(\.action) == [.signInFromInvitation])
    #expect(Self.buttons(content).first?.label == said(.acceptInviteSignInToAccept))
    #expect(content.blocks.last == .paragraph(said(.acceptInviteSignInThenReopen)))
    #expect(Self.fields(content).isEmpty)
  }

  @Test("add to app, signed out, no password taken: sign in first")
  func addToAppSignInRequired() throws {
    let content = try Self.draw(
      try Self.page(Self.joining("add_to_app") { $0["proof_methods"] = ["session"] }))

    #expect(Self.whoLines(content).first?.text == said(.acceptInviteSignInRequired))
    #expect(!content.blocks.contains { if case .consent = $0 { true } else { false } })
  }

  @Test("grant, signed out: the person's own password, its hint, consent, focused")
  func grantPassword() throws {
    let content = try Self.draw(try Self.page(Self.joining("grant")))
    let password = try #require(Self.fields(content).first { $0.key == .password })

    #expect(password.role == .currentPassword)
    #expect(password.note == said(.acceptInviteExistingPasswordHint))
    #expect(content.focus == .field(.password))
    #expect(content.blocks.contains(.consent(said(.acceptInviteConsent, "Initrode"))))
  }

  @Test("add to app, signed out: the password, no hint, its own subtitle")
  func addToAppPassword() throws {
    let content = try Self.draw(
      try Self.page(Self.joining("add_to_app") { $0["organization_name"] = NSNull() }))
    let password = try #require(Self.fields(content).first { $0.key == .password })

    #expect(content.subtitle == said(.acceptInviteSubtitleAddToApp))
    #expect(password.note == nil)
    #expect(Self.summary(content) == nil)
  }

  @Test("password refused: check it, beside the field")
  func passwordRefused() throws {
    let content = try Self.draw(try Self.page(Self.joining("grant")) { $0.errorField = .password })

    #expect(
      Self.fields(content).first { $0.key == .password }?.error
        == said(.acceptInviteCheckPassword))
  }

  @Test("use my password instead: the password form despite the session")
  func preferPassword() throws {
    let content = try Self.draw(
      try Self.page(Self.joining("grant") { $0["signed_in_as_invitee"] = false }) {
        $0.preferPassword = true
      }, signedIn: "ada@example.test")

    #expect(Self.fields(content).map(\.key) == [.email, .password])
  }

  @Test("the summary: organization, access at its place, when it starts and ends, who sent it")
  func summary() throws {
    let content = try Self.draw(
      try Self.page(
        Self.joining("grant") {
          $0["node_name"] = "EU Office"
          $0["effective_from"] = Self.later
          $0["effective_to"] = Self.later
          $0["inviter_name"] = "Ada Lovelace"
        }))
    let items = try #require(Self.summary(content)).items

    #expect(
      items.map(\.value) == [
        "Initrode", said(.acceptInviteAccessAt, "Member", "EU Office"),
        "\(said(.acceptInviteStarts, "1 January 2030")) · \(said(.acceptInviteEnds, "1 January 2030"))",
        "Ada Lovelace",
      ])
  }

  @Test("the summary: a start already past is not said, and no role is the plain access")
  func summaryStarted() throws {
    let content = try Self.draw(
      try Self.page(
        Self.joining("grant") {
          $0["role_name"] = NSNull()
          $0["effective_from"] = Self.earlier
        }))
    let items = try #require(Self.summary(content)).items

    #expect(items.map(\.value) == ["Initrode", said(.acceptInviteAccessNoRole)])
  }

  // MARK: - Accepted

  private static func accepted(_ change: (inout [String: Any]) -> Void = { _ in }) throws
    -> ScreenContent
  {
    try draw(
      try page { _ in
      } edit: {
        $0.accepted = try? FormFixtures.accepted(change)
      })
  }

  @Test("accepted: done, with Sign in")
  func accepted() throws {
    let content = try Self.accepted()

    #expect(content.heading == said(.acceptInviteTitle))
    #expect(content.alert == FormMessage(tone: .success, text: said(.acceptInviteSuccess)))
    #expect(Self.links(content).map(\.action) == [.signInFromInvitation])
  }

  @Test("accepted, a password reset: its own heading")
  func acceptedReset() throws {
    let content = try Self.accepted { $0["intent"] = "password_reset" }

    #expect(content.heading == said(.acceptInviteResetTitle))
  }

  @Test("accepted into no application: done, with nowhere to sign in yet")
  func acceptedDirectoryOnly() throws {
    let content = try Self.accepted { $0["app_name"] = NSNull() }

    #expect(
      content.alert == FormMessage(tone: .success, text: said(.acceptInviteSuccessDirectoryOnly)))
    #expect(content.blocks.isEmpty)
  }

  @Test("accepted, already a member: the access added, and Continue")
  func alreadyMember() throws {
    let content = try Self.accepted {
      $0["intent"] = "grant"
      $0["organization_name"] = "Initrode"
      $0["role_name"] = "Member"
      $0["already_member"] = true
    }
    let access = said(.acceptInviteAccessAt, "Member", "Initrode")

    #expect(content.heading == said(.acceptInviteAlreadyMemberTitle, "Initrode"))
    #expect(content.subtitle == said(.acceptInviteAlreadyMemberAccess, access))
    #expect(content.mark == ScreenMark(icon: .success, tone: .success))
    #expect(Self.buttons(content).map(\.action) == [.signInFromInvitation])
    #expect(Self.buttons(content).first?.label == said(.acceptInviteContinue))
  }

  @Test("accepted, already a member with no role: no access line")
  func alreadyMemberNoRole() throws {
    let content = try Self.accepted {
      $0["organization_name"] = "Initrode"
      $0["already_member"] = true
    }

    #expect(content.subtitle == nil)
  }

  @Test("accepted, joined by a grant: the access, and other organizations unchanged")
  func joinedGrant() throws {
    let content = try Self.accepted {
      $0["intent"] = "grant"
      $0["organization_name"] = "Initrode"
      $0["role_name"] = "Member"
    }
    let access = said(.acceptInviteAccessAt, "Member", "Initrode")

    #expect(content.heading == said(.acceptInviteJoinedTitle, "Initrode"))
    #expect(
      content.subtitle
        == "\(said(.acceptInviteJoinedAccess, access)) \(said(.acceptInviteJoinedOthersUnchanged))")
  }

  @Test("accepted, joined with access to come: the day it starts")
  func joinedStarts() throws {
    let content = try Self.accepted {
      $0["intent"] = "add_to_app"
      $0["organization_name"] = "Initrode"
      $0["role_name"] = "Member"
      $0["effective_from"] = Self.later
    }
    let access = said(.acceptInviteAccessAt, "Member", "Initrode")

    #expect(content.subtitle == said(.acceptInviteJoinedStarts, access, "1 January 2030"))
  }
}
