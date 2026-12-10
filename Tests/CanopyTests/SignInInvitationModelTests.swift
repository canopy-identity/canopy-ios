import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// What the model does with an invitation link: reading it, accepting it every way, and
/// following the client's session while the form is shown, and no longer.
@MainActor
@Suite("Invitation model")
struct SignInInvitationModelTests {
  private static let link =
    (URL(string: "https://app.example.test/accept-invite?token=invite") ?? URL(fileURLWithPath: "/"))

  private static func refused(
    _ code: String, status: Int = 400, details: RefusalDetails? = nil
  ) -> CanopyError {
    .refused(code: code, description: nil, status: status, retryAfterSeconds: nil, details: details)
  }

  private static func signedIn(_ email: String) -> SessionSnapshot {
    SessionSnapshot(
      status: .signedIn, claims: nil,
      identity: DirectIdentity(id: "1", email: email, firstName: "", lastName: ""), error: nil)
  }

  /// A form opened on the invitation link, with `invitation` to read.
  private static func opened(
    _ invitation: InvitationInfo?, _ calls: StubCalls = StubCalls(), at start: URL = link
  ) async -> (SignInModel, StubCalls) {
    calls.invitation.withLock { $0 = invitation }

    let model = SignInModel(
      calls: calls, start: .link(start), platform: FormPlatform(passkeys: false, webAuthn: true),
      deviceLanguages: ["en"])

    await model.load()
    await model.followingSettled()

    return (model, calls)
  }

  private static func page(_ model: SignInModel) -> AcceptInvitePage? {
    guard case .acceptInvite(let page)? = model.state?.page else {
      return nil
    }

    return page
  }

  private static func grant(
    _ change: @escaping (inout [String: Any]) -> Void = { _ in }
  ) throws -> InvitationInfo {
    try FormFixtures.invitation {
      $0["intent"] = "grant"
      $0["organization_name"] = "Initrode"
      $0["role_name"] = "Member"
      $0["proof_methods"] = ["password", "session"]
      $0["signup_fields"] = NSNull()
      change(&$0)
    }
  }

  // MARK: - Reading

  @Test("invitation link: read on opening, with who was signed in, the names filled in")
  func readsOnOpening() async throws {
    let invite = try FormFixtures.invitation()
    let (model, calls) = await Self.opened(invite)

    #expect(
      model.state == SignInState(.acceptInvite(AcceptInvitePage(token: "invite", invite: invite))))
    #expect(calls.invitationReads.current == 1)
    #expect(model.fields.firstName == "Grace")
    #expect(model.fields.lastName == "Hopper")
  }

  @Test("invitation shown: the read-only email holds the invited address, for every intent")
  func showsInvitedAddress() async throws {
    let activate = try FormFixtures.invitation()
    let (opened, _) = await Self.opened(activate)

    #expect(opened.fields.email == "grace@example.test")

    let grant = try Self.grant { $0["email"] = "ada@example.test" }
    let addToApp = try Self.grant {
      $0["intent"] = "add_to_app"
      $0["email"] = "alan@example.test"
    }

    for invite in [grant, addToApp] {
      let (model, _) = await Self.opened(invite)

      #expect(model.fields.email == invite.email)
    }
  }

  @Test("a re-read for another invitation shows that invitation's address")
  func rereadShowsItsAddress() async throws {
    let calls = StubCalls()

    calls.snapshot.withLock { $0 = Self.signedIn("someone@example.test") }

    let (model, _) = await Self.opened(
      try Self.grant { $0["signed_in_as_invitee"] = false }, calls)

    #expect(model.fields.email == "grace@example.test")

    calls.invitation.withLock { $0 = try? Self.grant { $0["email"] = "ada@example.test" } }
    await model.signOutForInvitation()

    #expect(calls.invitationReads.current == 2)
    #expect(model.fields.email == "ada@example.test")
  }

  @Test("invitation link while the session is still restored: read once it settles, as its person")
  func waitsForRestore() async throws {
    let invite = try FormFixtures.invitation()
    let calls = StubCalls()

    calls.invitation.withLock { $0 = invite }
    calls.holdRestore.withLock { $0 = true }
    calls.snapshot.withLock {
      $0 = SessionSnapshot(status: .loading, claims: nil, identity: nil, error: nil)
    }

    let model = SignInModel(
      calls: calls, start: .link(Self.link),
      platform: FormPlatform(passkeys: false, webAuthn: true),
      deviceLanguages: ["en"])
    let loading = Task { await model.load() }

    for _ in 0..<10_000 where calls.restoreWaits.current == 0 {
      await Task.yield()
    }

    #expect(calls.restoreWaits.current == 1)
    #expect(calls.invitationReads.current == 0)

    await calls.settleRestore(Self.signedIn("ada@example.test"))
    await loading.value
    await model.followingSettled()

    #expect(Self.page(model)?.readAs == "ada@example.test")
    #expect(calls.invitationReads.current == 1)
    #expect(calls.restoreWaits.current == 1)
  }

  @Test("invitation link with the session settled: read at once, no restore waited for")
  func noRestoreToWaitFor() async throws {
    let (_, calls) = await Self.opened(try FormFixtures.invitation())

    #expect(calls.restoreWaits.current == 0)
    #expect(calls.invitationReads.current == 1)
  }

  @Test("invitation link with no token: not valid, nothing asked")
  func noToken() async throws {
    let (model, calls) = await Self.opened(
      nil, at: (URL(string: "https://app.example.test/accept-invite") ?? URL(fileURLWithPath: "/")))

    #expect(Self.page(model)?.refusal == .invalid)
    #expect(calls.invitationReads.current == 0)
  }

  @Test("invitation refused on reading: each reason, any other refusal not valid")
  func readRefused() async throws {
    for (code, refusal) in [
      ("invite.expired", InviteRefusal.expired), ("invite.superseded", .superseded),
      ("invite.identity_inactive", .inactive), ("request.rate_limited", .invalid),
    ] {
      let calls = StubCalls()

      calls.invitationError.withLock { $0 = Self.refused(code) }

      let (model, _) = await Self.opened(nil, calls)

      #expect(Self.page(model) == AcceptInvitePage(token: "invite", refusal: refusal), "\(code)")
    }
  }

  @Test("invitation's window ended: the day it ended, from the refusal")
  func windowEnded() async throws {
    let calls = StubCalls()

    calls.invitationError.withLock {
      $0 = Self.refused(
        "invite.window_ended",
        details: RefusalDetails(signupFields: [], effectiveTo: "2020-01-01T00:00:00.000Z"))
    }

    let (model, _) = await Self.opened(nil, calls)

    #expect(Self.page(model)?.endedAt == "2020-01-01T00:00:00.000Z")
  }

  @Test("invitation that could not be read at all: the form's failure")
  func unreadable() async throws {
    let calls = StubCalls()

    calls.invitationError.withLock { $0 = StubCalls.unreachable }

    let (model, _) = await Self.opened(nil, calls)

    guard case .failed = model.phase else {
      Issue.record("loaded on \(String(describing: model.state))")

      return
    }
  }

  // MARK: - A new person

  @Test("activate: the names and the password sent, then accepted")
  func activate() async throws {
    let (model, calls) = await Self.opened(try FormFixtures.invitation())

    model.fields.password = "Analytical-Engine-1843"
    model.fields.confirmPassword = "Analytical-Engine-1843"
    await model.acceptInvitation()

    #expect(calls.acceptances.current == ["invite Grace Hopper [-] Analytical-Engine-1843"])
    #expect(Self.page(model)?.accepted == (try FormFixtures.accepted()))
  }

  @Test("activate, password empty: both marked, the first focused, nothing sent")
  func activatePasswordEmpty() async throws {
    let (model, calls) = await Self.opened(try FormFixtures.invitation())

    await model.acceptInvitation()

    #expect(calls.acceptances.current.isEmpty)
    #expect(model.state?.invalid.map(\.key) == [.password, .confirmPassword])
    #expect(model.content?.focus == .field(.password))
  }

  @Test("activate, first name emptied: marked, nothing sent")
  func activateNameEmpty() async throws {
    let (model, calls) = await Self.opened(try FormFixtures.invitation())

    model.fields.firstName = ""
    model.fields.password = "Analytical-Engine-1843"
    model.fields.confirmPassword = "Analytical-Engine-1843"
    await model.acceptInvitation()

    #expect(calls.acceptances.current.isEmpty)
    #expect(model.state?.invalid.map(\.key) == [.firstName])
  }

  @Test("activate, passwords not the same: the second marked, nothing sent")
  func activateMismatch() async throws {
    let (model, calls) = await Self.opened(try FormFixtures.invitation())

    model.fields.password = "Analytical-Engine-1843"
    model.fields.confirmPassword = "Analytical-Engine-1844"
    await model.acceptInvitation()

    #expect(calls.acceptances.current.isEmpty)
    #expect(Self.page(model)?.errorField == .confirmPassword)
    #expect(model.state?.alert?.text == model.words?.get(.acceptInviteMismatch))
    #expect(model.fields.password.isEmpty)
  }

  @Test("activate, the customer's fields: answers sent with the names they ask for")
  func activateCustomerFields() async throws {
    let invite = try FormFixtures.invitation {
      $0["signup_fields"] = [
        ["key": "first_name", "type": "built_in", "required": true],
        ["key": "email", "type": "built_in", "required": true],
        [
          "key": "company", "type": "short_text", "required": true, "label": "Company",
          "person_can_see": true, "person_can_edit": true,
        ],
      ]
    }
    let (model, calls) = await Self.opened(invite)

    model.fields.profile = ["company": "Analytical Engines"]
    model.fields.password = "Analytical-Engine-1843"
    model.fields.confirmPassword = "Analytical-Engine-1843"
    await model.acceptInvitation()

    #expect(calls.acceptances.current == ["invite Grace - [company] Analytical-Engine-1843"])
  }

  @Test("activate, fields refused: each marked, no alert, the password form kept")
  func activateFieldsRefused() async throws {
    let (model, calls) = await Self.opened(try FormFixtures.invitation())

    calls.acceptError.withLock {
      $0 = Self.refused(
        "auth.signup_fields_invalid",
        details: RefusalDetails(
          signupFields: [
            SignupFieldProblem(
              key: "first_name", code: .required, maxLength: nil, min: nil, max: nil, message: "")
          ]))
    }
    model.fields.password = "Analytical-Engine-1843"
    model.fields.confirmPassword = "Analytical-Engine-1843"
    await model.acceptInvitation()

    #expect(Self.page(model)?.problems.map(\.key) == ["first_name"])
    #expect(model.state?.alert == nil)
  }

  @Test("activate, password refused: beside the password, the refusal above")
  func activatePasswordRefused() async throws {
    let (model, calls) = await Self.opened(try FormFixtures.invitation())

    calls.acceptError.withLock { $0 = Self.refused("auth.password_breached") }
    model.fields.password = "password123"
    model.fields.confirmPassword = "password123"
    await model.acceptInvitation()

    #expect(Self.page(model)?.errorField == .password)
    #expect(model.state?.alert == model.flow?.refusal(Self.refused("auth.password_breached")))
  }

  @Test("accepting refused as expired: the refusal screen, the invitation kept")
  func acceptRefusedExpired() async throws {
    let invite = try FormFixtures.invitation()
    let (model, calls) = await Self.opened(invite)

    calls.acceptError.withLock { $0 = Self.refused("invite.expired") }
    model.fields.password = "Analytical-Engine-1843"
    model.fields.confirmPassword = "Analytical-Engine-1843"
    await model.acceptInvitation()

    #expect(
      Self.page(model) == AcceptInvitePage(token: "invite", invite: invite, refusal: .expired))
  }

  // MARK: - A password reset

  @Test("password reset: the new password only")
  func passwordReset() async throws {
    let (model, calls) = await Self.opened(
      try FormFixtures.invitation { $0["intent"] = "password_reset" })

    model.fields.password = "Analytical-Engine-1843"
    model.fields.confirmPassword = "Analytical-Engine-1843"
    await model.acceptInvitation()

    #expect(calls.acceptances.current == ["invite - - [-] Analytical-Engine-1843"])
  }

  // MARK: - Someone who holds an account

  @Test("grant, signed in as the invitee: accepted with the session, no password")
  func grantWithSession() async throws {
    let calls = StubCalls()

    calls.snapshot.withLock { $0 = Self.signedIn("grace@example.test") }

    let (model, _) = await Self.opened(
      try Self.grant { $0["signed_in_as_invitee"] = true }, calls)

    #expect(Self.page(model)?.readAs == "grace@example.test")
    await model.acceptInvitation()
    #expect(calls.acceptances.current == ["invite - - [-] -"])
  }

  @Test("grant, own password: empty is marked; typed, it is sent")
  func grantPassword() async throws {
    let (model, calls) = await Self.opened(try Self.grant())

    await model.acceptInvitation()
    #expect(model.state?.invalid.map(\.key) == [.password])
    #expect(calls.acceptances.current.isEmpty)

    model.fields.password = "Lovelace-1815"
    await model.acceptInvitation()
    #expect(calls.acceptances.current == ["invite - - [-] Lovelace-1815"])
  }

  @Test("grant, password refused: beside it, the password form kept")
  func grantPasswordRefused() async throws {
    let (model, calls) = await Self.opened(try Self.grant())

    calls.acceptError.withLock { $0 = Self.refused("invite.grant_password_mismatch", status: 409) }
    model.fields.password = "Not-Lovelace"
    await model.acceptInvitation()

    #expect(Self.page(model)?.errorField == .password)
    #expect(Self.page(model)?.preferPassword == true)
  }

  @Test("grant, signed in as someone else: nothing to accept; Sign out reads it again")
  func grantSignOut() async throws {
    let calls = StubCalls()

    calls.snapshot.withLock { $0 = Self.signedIn("ada@example.test") }

    let (model, _) = await Self.opened(
      try Self.grant { $0["signed_in_as_invitee"] = false }, calls)

    await model.acceptInvitation()
    #expect(calls.acceptances.current.isEmpty)

    calls.invitation.withLock { $0 = try? Self.grant() }
    await model.signOutForInvitation()

    #expect(calls.signOuts.current == 1)
    #expect(calls.invitationReads.current == 2)
    #expect(Self.page(model)?.readAs == nil)
    #expect(Self.page(model)?.invite?.signedInAsInvitee == nil)
  }

  @Test("grant, signed in as someone else: the password form instead")
  func usePassword() async throws {
    let (model, _) = await Self.opened(try Self.grant { $0["signed_in_as_invitee"] = false })

    model.useInvitePassword()

    #expect(Self.page(model)?.preferPassword == true)
  }

  @Test("accepted, or a way that asks to sign in first: signing in, with the address in")
  func signInFromInvitation() async throws {
    let (model, _) = await Self.opened(try Self.grant { $0["proof_methods"] = ["session"] })

    model.signInFromInvitation()

    #expect(model.state?.screen == .login)
    #expect(model.fields.email == "grace@example.test")
  }

  // MARK: - Following the session

  @Test("following: a session for someone else read again; the same session not")
  func followsSession() async throws {
    let (model, calls) = await Self.opened(try Self.grant())

    model.startFollowingSession()
    await Self.settle { calls.changeStreams.current.count == 1 }

    calls.sessionChanged()
    await Self.settle { false }
    #expect(calls.invitationReads.current == 1)

    calls.invitation.withLock { $0 = try? Self.grant { $0["signed_in_as_invitee"] = true } }
    calls.snapshot.withLock { $0 = Self.signedIn("grace@example.test") }
    calls.sessionChanged()
    await Self.settle { calls.invitationReads.current == 2 }

    #expect(Self.page(model)?.readAs == "grace@example.test")
    #expect(Self.page(model)?.invite?.signedInAsInvitee == true)
    #expect(model.signedInEmail == "grace@example.test")

    model.stopFollowingSession()
  }

  @Test("following: a new person's invitation is never read again")
  func newPersonNotFollowed() async throws {
    let (model, calls) = await Self.opened(try FormFixtures.invitation())

    model.startFollowingSession()
    await Self.settle { calls.changeStreams.current.count == 1 }
    calls.snapshot.withLock { $0 = Self.signedIn("grace@example.test") }
    calls.sessionChanged()
    await Self.settle { false }

    #expect(calls.invitationReads.current == 1)
    model.stopFollowingSession()
  }

  @Test("following: a session that changed before the screen was drawn is caught after it")
  func checkedAfterDraw() async throws {
    let calls = StubCalls()

    calls.invitation.withLock { $0 = try? Self.grant() }

    let model = SignInModel(
      calls: calls, start: .link(Self.link),
      platform: FormPlatform(passkeys: false, webAuthn: true),
      deviceLanguages: ["en"])

    await model.load()
    calls.snapshot.withLock { $0 = Self.signedIn("grace@example.test") }
    model.useInvitePassword()
    await model.followingSettled()

    #expect(calls.invitationReads.current == 2)
  }

  @Test("following stops when the view disappears: the stream ends")
  func stopsOnDisappear() async throws {
    let (model, calls) = await Self.opened(try Self.grant())

    model.startFollowingSession()
    await Self.settle { calls.changeStreams.current.count == 1 }
    model.stopFollowingSession()
    await Self.settle { calls.endedStreams.current == 1 }

    #expect(calls.endedStreams.current == 1)
    #expect(!model.following.followingSession)
  }

  @Test("following stops when the form goes away: the stream ends, no task left")
  func stopsOnDeinit() async throws {
    let calls = StubCalls()
    weak var released: SignInModel?

    do {
      let (model, _) = await Self.opened(try Self.grant(), calls)

      model.startFollowingSession()
      await Self.settle { calls.changeStreams.current.count == 1 }
      released = model
    }

    await Self.settle { calls.endedStreams.current == 1 }

    #expect(released == nil)
    #expect(calls.endedStreams.current == 1)
  }

  /// Let the main actor and the follower run until `done` holds, or a while.
  private static func settle(_ done: () -> Bool) async {
    for _ in 0..<200 where !done() {
      await Task.yield()
      try? await Task.sleep(nanoseconds: 1_000_000)
    }
  }
}
