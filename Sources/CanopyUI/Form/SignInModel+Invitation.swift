import Canopy
import Foundation

/// Accepting an invitation from its emailed link: reading it with the session held now, every
/// way it is accepted, and following the client's session so an invitation read for one person
/// is read again when another is signed in, as the web form's `#followSession`.
extension SignInModel {
  /// The token of the invitation `state` shows, if it shows one.
  static func inviteToken(_ state: SignInState?) -> String? {
    guard case .acceptInvite(let page)? = state?.page else {
      return nil
    }

    return page.token
  }

  /// The invitation, read with the session held now, and who that was, as `#readInvitation`.
  /// A refusal names why it can no longer be accepted, `invalid` when it names no reason of its
  /// own; an invitation that could not be read at all is thrown.
  func readInvitation(_ token: String) async throws -> SignInState {
    // A session still being restored as the form opens decides who the invitation is read as:
    // wait for it, without starting another.
    if await calls.getSnapshot().status == .loading {
      await calls.restoreSettled()
    }

    let readAs = await heldEmail()

    signedInEmail = readAs

    do {
      let invite = try await calls.getInvitation(token: token)

      return SignInState(
        .acceptInvite(AcceptInvitePage(token: token, invite: invite, readAs: readAs)))
    } catch let refused as CanopyError where refused.code != nil {
      return Self.invitationRefused(
        token, nil, SignInFlow.inviteRefusals[refused.code ?? ""] ?? .invalid, refused)
    }
  }

  /// An invitation refused, with the day its access ended when that is the reason, from the
  /// date the refusal carries.
  static func invitationRefused(
    _ token: String, _ invite: InvitationInfo?, _ refusal: InviteRefusal, _ error: CanopyError
  ) -> SignInState {
    var ended: String?

    if refusal == .windowEnded, case .refused(_, _, _, _, let details?) = error {
      ended = details.effectiveTo
    }

    return SignInState(
      .acceptInvite(
        AcceptInvitePage(token: token, invite: invite, refusal: refusal, endedAt: ended)))
  }

  // MARK: - Accepting

  /// Accept the invitation with what its screen holds: nothing while signed in here as the
  /// invited address, the person's own password, or a new person's names, answers and new
  /// password typed twice, which are compared before anything is sent.
  func acceptInvitation() async {
    guard case .acceptInvite(let page)? = state?.page, page.refusal == nil, page.accepted == nil,
      let invite = page.invite, let words
    else {
      return
    }

    let typed = fields
    var password: String?
    var firstName: String?
    var lastName: String?
    var profile: [String: SignupAnswer]?

    switch invite.intent {
    case .grant, .addToApp:
      let invitee = page.preferPassword ? nil : invite.signedInAsInvitee

      if invitee != true {
        // Signed in as someone else, or with no password to give: the screen has no Accept.
        guard invitee == nil, invite.proofMethods.contains(.password),
          inputsPass(.acceptInvitation, [InputRule(key: .password, value: typed.password)])
        else {
          return
        }

        password = typed.password
      }
    default:
      let list = invite.intent == .activate ? invite.signupFields ?? [] : []

      guard inputsPass(.acceptInvitation, Self.newPasswordRules(list, typed)) else {
        return
      }

      if typed.password != typed.confirmPassword {
        var mismatched = page

        mismatched.errorField = .confirmPassword
        go(
          SignInState(
            .acceptInvite(mismatched),
            alert: FormMessage(tone: .error, text: words.get(.acceptInviteMismatch))),
          redrawn: false)
        fields.forgetSecrets()

        return
      }

      let asks = { (key: String) in list.contains { $0.key == key } }

      password = typed.password
      firstName = asks("first_name") ? typed.firstName : nil
      lastName = asks("last_name") ? typed.lastName : nil
      profile =
        list.contains { $0.type != .builtIn } ? signupAnswers(list, typed: typed.profile) : nil
    }

    let sent = password

    await act(.acceptInvitation) {
      guard let flow else {
        return
      }

      do {
        let accepted = try await calls.acceptInvitation(
          token: page.token, firstName: firstName, lastName: lastName, profile: profile,
          password: sent, language: language)

        go(
          SignInState(
            .acceptInvite(AcceptInvitePage(token: page.token, invite: invite, accepted: accepted))))
      } catch {
        let refused = error as? CanopyError
        let code = refused?.code ?? ""

        if let refused, let refusal = SignInFlow.inviteRefusals[code] {
          go(Self.invitationRefused(page.token, invite, refusal, refused))

          return
        }

        let problems = refused?.signupFieldProblems ?? []

        // A password that came in was the person choosing it: the password form stays in
        // front of them. Refused fields say so beside each.
        go(
          SignInState(
            .acceptInvite(
              AcceptInvitePage(
                token: page.token, invite: invite, readAs: page.readAs,
                preferPassword: sent != nil,
                errorField: SignInFlow.invitePasswordRefusals.contains(code) ? .password : nil,
                problems: problems)),
            alert: problems.isEmpty ? flow.refusal(error) : nil),
          redrawn: false)
      }
    }
  }

  /// A new person's inputs in the form's order, or a reset's: each name and answer the
  /// Environment asks where its list places them (the address is shown, not typed), and the new
  /// password twice where the list places the password, else last.
  static func newPasswordRules(_ list: [SignupField], _ typed: SignInFields) -> [InputRule] {
    let passwords = [
      InputRule(key: .password, value: typed.password),
      InputRule(key: .confirmPassword, value: typed.confirmPassword),
    ]
    var rules: [InputRule] = []
    var placed = false

    for rule in signUpRules(list, typed) where rule.key != .email {
      if rule.key == .password {
        rules += passwords
        placed = true
      } else {
        rules.append(rule)
      }
    }

    return placed ? rules : rules + passwords
  }

  /// "Use my password instead": the password form, despite the session held.
  func useInvitePassword() {
    guard !busy, case .acceptInvite(var page)? = state?.page, page.invite != nil else {
      return
    }

    page.preferPassword = true
    go(SignInState(.acceptInvite(page)))
  }

  /// End the session of someone other than the invited person, and read the invitation again
  /// with nobody signed in, as reopening the hosted page does.
  func signOutForInvitation() async {
    guard case .acceptInvite(let page)? = state?.page, page.invite != nil else {
      return
    }

    await act(.signOutForInvitation) {
      try await calls.signOut()
      go(try await readInvitation(page.token))
    }
  }

  /// Signing in, with the invited address filled in: accepting opens no session.
  func signInFromInvitation() {
    guard !busy, case .acceptInvite(let page)? = state?.page, let flow else {
      return
    }

    go(flow.opening(.signIn))

    if let invite = page.invite {
      fields.email = invite.email
    }
  }

  // MARK: - Following the session

  /// Follow the client's session while the form is shown: each change reads an invitation
  /// again when it was read for someone else. The view starts this when it appears.
  func startFollowingSession() {
    let calls = calls

    following.replaceSession(
      Task { [weak self] in
        for await _ in await calls.changes() {
          guard let self else {
            return
          }

          await self.followSession()
        }
      })
  }

  /// Stop following the session: the view stops it when it disappears, and the form stops it
  /// when it goes away.
  func stopFollowingSession() {
    following.cancelAll()
  }

  /// Wait for the check made after an invitation screen was drawn, if one is out.
  func followingSettled() async {
    while let task = following.takeCheck() {
      await task.value
    }
  }

  /// Each invitation screen drawn asks whether it was read for the session held now.
  func checkSessionAfterDraw() {
    guard !rereading else {
      return
    }

    following.replaceCheck(
      Task { [weak self] in
        await self?.followSession()
      })
  }

  /// An invitation read for one session while another is held now is read again, once, and
  /// shown, as `#followSession`; a session that changes while it is read leads to one more
  /// read, and none is dropped. Only an invitation for someone who already holds an account
  /// asks who is signed in, and nothing is read while the session is still being restored.
  func followSession() async {
    guard let asked = state, case .acceptInvite(let page) = asked.page, page.refusal == nil,
      page.accepted == nil, let invite = page.invite,
      invite.intent == .grant || invite.intent == .addToApp, !busy, !rereading
    else {
      return
    }

    let snapshot = await calls.getSnapshot()

    guard snapshot.status != .loading, !Task.isCancelled else {
      return
    }

    let held = snapshot.status == .signedIn ? snapshot.identity?.email : nil

    guard held != page.readAs else {
      return
    }

    rereading = true

    let next = try? await readInvitation(page.token)

    rereading = false

    guard let next, !Task.isCancelled else {
      return
    }

    if state == asked, !busy {
      go(next)

      return
    }

    // The screen moved on while this was read: ask again of what it shows now.
    await followSession()
  }
}

/// The tasks that follow the session for the invitation screen, and the passkey offer from the
/// email field, held where the form's deinit can cancel them.
final class FollowingTasks: @unchecked Sendable {
  private let lock = NSLock()
  private var session: Task<Void, Never>?
  private var check: Task<Void, Never>?
  private var autoFill: Task<Void, Never>?

  /// Whether a passkey offer from the email field waits.
  var offeringAutoFill: Bool {
    lock.withLock { autoFill != nil }
  }

  func replaceAutoFill(_ task: Task<Void, Never>?) {
    lock.withLock {
      autoFill?.cancel()
      autoFill = task
    }
  }

  /// Whether the session is being followed.
  var followingSession: Bool {
    lock.withLock { session != nil }
  }

  func replaceSession(_ task: Task<Void, Never>) {
    lock.withLock {
      session?.cancel()
      session = task
    }
  }

  func replaceCheck(_ task: Task<Void, Never>) {
    lock.withLock {
      check?.cancel()
      check = task
    }
  }

  func takeCheck() -> Task<Void, Never>? {
    lock.withLock {
      defer {
        check = nil
      }

      return check
    }
  }

  func cancelAll() {
    lock.withLock {
      session?.cancel()
      check?.cancel()
      autoFill?.cancel()
      session = nil
      check = nil
      autoFill = nil
    }
  }
}
