#if DEBUG
  import Foundation

  extension FormCatalog {
    /// A state's name as the catalog groups it, `<group>/<state>`: the screen, then what that
    /// screen shows (its view, outcome, refusal or factor), whom the API said the invitation was
    /// read as where it said (`as-invitee`, `as-other`: the answer that decides the invitation
    /// screen), then the message in its alert slot and whether the input checks stopped it. Two
    /// states with the same name draw the same screen with different words or values.
    static func stateName(_ state: SignInState) -> String {
      var parts = pageParts(state.page)

      if case .acceptInvite(let page) = state.page, page.refusal == nil, page.accepted == nil,
        let invitee = page.invite?.signedInAsInvitee
      {
        parts.append(invitee ? "as-invitee" : "as-other")
      }

      if let alert = state.alert {
        parts.append("alert-\(alert.tone.rawValue)")
      }

      if !state.invalid.isEmpty {
        parts.append("invalid")
      }

      return "\(group(state.page))/\(parts.joined(separator: "-"))"
    }

    /// The group a page's states are listed under.
    static func group(_ page: SignInPage) -> String {
      switch page {
      case .login:
        return "sign-in"
      case .register:
        return "sign-up"
      case .verifyFirst, .verifyEmail:
        return "verify"
      case .forgotPassword, .resetPassword, .resetPasswordCode:
        return "reset"
      case .mfaChallenge:
        return "second-factor"
      case .mfaEnroll, .mfaEnrollmentCodes:
        return "set-up"
      case .finishProfile:
        return "profile"
      case .acceptInvite:
        return "invitation"
      case .signedIn:
        return "signed-in"
      }
    }

    private static func pageParts(_ page: SignInPage) -> [String] {
      switch page {
      case .login(let login):
        return ["login", login.view.rawValue]
          + flag(login.otpSent, "sent") + flag(login.signupView, "signup")
          + flag(login.ssoEmail != nil, "required") + flag(login.ssoNotFound, "not-found")
          + flag(login.ssoRecoveryOpen, "recovery") + flag(login.narrowing != nil, "narrowed")
          + flag(login.narrowing?.ruledOutShown == true, "ruled-out")
      case .register(let register):
        return ["register"] + flag(register.unavailable, "unavailable")
          + flag(register.problems.count == 1, "problem")
          + flag(register.problems.count > 1, "problems")
      case .verifyFirst(let verify):
        return ["code", verify.reason.rawValue]
      case .verifyEmail(let verify):
        return ["link", verify.outcome?.rawValue ?? "valid"]
      case .forgotPassword:
        return ["forgot"]
      case .resetPassword(let reset):
        let outcome: String

        switch reset.outcome {
        case .updated?:
          outcome = "updated"
        case .refused(let refusal)?:
          outcome = refusal.rawValue
        case nil:
          outcome = "valid"
        }

        return ["link", outcome] + flag(reset.errorField != nil, "field-error")
      case .resetPasswordCode(let reset):
        return ["code"] + flag(reset.updated, "updated")
          + flag(reset.errorField != nil, "field-error")
      case .mfaChallenge(let challenge):
        return [challenge.active.rawValue] + flag(challenge.factors.count > 1, "choice")
          + flag(challenge.emailOtpSent, "sent") + flag(challenge.fieldError, "refused")
          + flag(challenge.webauthnFailed, "failed") + flag(challenge.ended, "ended")
      case .mfaEnroll(let enroll):
        return ["enroll", enroll.active.rawValue] + flag(enroll.factors.count > 1, "choice")
          + flag(enroll.active == .totp && enroll.totp == nil, "no-secret")
          + flag(enroll.webauthnFailed, "failed") + flag(enroll.expired, "expired")
          + flag(enroll.appNotOpened, "app-not-opened")
      case .mfaEnrollmentCodes(let codes):
        let next: String

        switch codes.next {
        case .signedIn:
          next = "then-signed-in"
        case .profile:
          next = "then-profile"
        }

        return ["codes", next] + flag(codes.verify, "verified") + flag(codes.ackError, "unticked")
      case .finishProfile(let profile):
        return ["finish"] + flag(profile.verify, "verified")
          + flag(!profile.problems.isEmpty, "problems")
      case .acceptInvite(let invite):
        return inviteParts(invite)
      case .signedIn:
        return ["done"]
      }
    }

    private static func inviteParts(_ page: AcceptInvitePage) -> [String] {
      if let refusal = page.refusal {
        return ["refused", refusal.rawValue]
      }

      guard let invite = page.invite else {
        return ["unread"]
      }

      if page.accepted != nil {
        return ["accepted", invite.intent.rawValue]
      }

      let proofs = invite.proofMethods.map(\.rawValue).sorted().joined(separator: "+")

      return [invite.intent.rawValue, proofs]
        + flag(page.preferPassword, "password")
        + flag(page.errorField != nil, "field-error") + flag(!page.problems.isEmpty, "problems")
    }

    private static func flag(_ on: Bool, _ name: String) -> [String] {
      on ? [name] : []
    }
  }
#endif
