import Canopy
import Foundation

/// What follows a first sign-in step: answering the second-factor challenge, setting up a second
/// factor, the recovery codes of one just set up, and the sign-up answers the person still owes.
extension SignInModel {
  // MARK: - The second factor

  /// The name a factor set up with `factor` is given unless the person changes it.
  func defaultFactorLabel(_ factor: MfaEnrollmentFactor) -> String {
    words?.get(factor == .totp ? .mfaEnrollTotpDefaultName : .mfaEnrollWebauthnDefaultName) ?? ""
  }

  /// Show another factor's panel on the challenge, or another way to set one up.
  func chooseFactor(_ factor: MfaFactor) {
    guard !busy, case .mfaChallenge(var page)? = state?.page, page.factors.contains(factor) else {
      return
    }

    page.active = factor
    page.fieldError = false
    page.webauthnFailed = false
    fields.code = ""
    go(SignInState(.mfaChallenge(page)), redrawn: false)
  }

  /// The challenge refused, as `#mfaChallenge` shows it: locked or expired ends it; otherwise
  /// `refused` with the refusal in the alert.
  private func challengeRefused(
    _ error: any Error, _ page: MfaChallengePage, _ refused: MfaChallengePage,
    alert: Bool = true
  ) {
    guard let flow else {
      return
    }

    go(
      flow.challengeEnded(error, on: page)
        ?? SignInState(.mfaChallenge(refused), alert: alert ? flow.refusal(error) : nil))
  }

  /// Answer the challenge with the code typed for the factor shown: the authenticator app's,
  /// a recovery code, or the emailed one.
  func verifyMfaCode() async {
    guard case .mfaChallenge(let page)? = state?.page, !page.ended else {
      return
    }

    let factor: MfaCodeFactor
    let code = fields.code
    let remember = fields.rememberDevice

    switch page.active {
    case .totp:
      factor = .totp
    case .recoveryCode:
      factor = .recoveryCode
    case .emailOtp where page.emailOtpSent:
      factor = .emailOTP
    default:
      return
    }

    guard inputsPass(.verifyMfaCode, [InputRule(key: .code, value: code)]) else {
      return
    }

    await act(.verifyMfaCode) {
      do {
        let step = try await calls.verifyMfaCode(
          challengeToken: page.challengeToken, factor: factor, code: code,
          rememberDevice: remember ? true : nil)

        if let next = afterStep(step, email: nil, fromSignUp: false) {
          try await apply(next)
        }
      } catch {
        var refused = page

        refused.fieldError = true
        challengeRefused(error, page, refused)
      }
    }
  }

  /// Email a code for the challenge, or again.
  func sendMfaEmailCode() async {
    guard case .mfaChallenge(var page)? = state?.page, !page.ended, page.active == .emailOtp
    else {
      return
    }

    let before = page

    await act(page.emailOtpSent ? .resendMfaEmailCode : .sendMfaEmailCode) {
      do {
        try await calls.sendMfaEmailCode(challengeToken: page.challengeToken, language: language)
        page.emailOtpSent = true
        page.fieldError = false
        go(SignInState(.mfaChallenge(page)), redrawn: false)
      } catch {
        challengeRefused(error, before, before)
      }
    }
  }

  /// Answer the challenge with a security key or passkey: the system asks for one.
  func verifyMfaWebAuthn() async {
    guard case .mfaChallenge(let page)? = state?.page, !page.ended, page.active == .webauthn
    else {
      return
    }

    let remember = fields.rememberDevice

    await act(.verifyMfaWebAuthn) {
      do {
        let step = try await calls.verifyMfaWebAuthn(
          challengeToken: page.challengeToken, rememberDevice: remember ? true : nil,
          anchor: anchor)

        if let next = afterStep(step, email: nil, fromSignUp: false) {
          try await apply(next)
        }
      } catch {
        if withdrawPasskeysIfUnavailable(error) {
          challengeKeyWithdrawn(error, from: page)

          return
        }

        var refused = page

        refused.webauthnFailed = true
        challengeRefused(error, page, refused, alert: false)
      }
    }
  }

  // MARK: - Setting up a second factor

  /// Show the other way to set up a factor.
  func chooseEnrollFactor(_ factor: MfaEnrollmentFactor) {
    guard !busy, case .mfaEnroll(var page)? = state?.page, page.factors.contains(factor) else {
      return
    }

    page.active = factor
    page.webauthnFailed = false
    fields.factorLabel = defaultFactorLabel(factor)
    fields.code = ""
    go(SignInState(.mfaEnroll(page)), redrawn: false)
  }

  /// The view tried the authenticator link: when no app opened it, the screen says so.
  func authenticatorOpened(_ opened: Bool) {
    guard case .mfaEnroll(var page)? = state?.page, let state, page.appNotOpened == opened else {
      return
    }

    page.appNotOpened = !opened
    go(SignInState(.mfaEnroll(page), alert: state.alert), redrawn: false)
  }

  /// The setup refused, as `#mfaEnroll` shows it: an expired setup ends it; a refused key says
  /// so in its panel; a refused code shows the refusal and keeps the same key.
  private func enrollRefused(_ error: any Error, _ page: MfaEnrollPage, key: Bool) {
    guard let flow else {
      return
    }

    var refused = page

    if (error as? CanopyError)?.code == "mfa.enrollment_token_invalid" {
      refused.expired = true
      go(SignInState(.mfaEnroll(refused)))
    } else if key {
      refused.webauthnFailed = true
      go(SignInState(.mfaEnroll(refused)), redrawn: false)
    } else {
      go(SignInState(.mfaEnroll(refused), alert: flow.refusal(error)), redrawn: false)
    }
  }

  /// Set up the authenticator app with the first code it shows.
  func enrollTotp() async {
    guard case .mfaEnroll(let page)? = state?.page, !page.expired, page.totp != nil else {
      return
    }

    let label = fields.factorLabel
    let code = fields.code

    guard
      inputsPass(
        .enrollTotp,
        [InputRule(key: .factorLabel, value: label), InputRule(key: .code, value: code)])
    else {
      return
    }

    await act(.enrollTotp) {
      do {
        let step = try await calls.enrollTotp(
          enrollmentToken: page.enrollmentToken, code: code, label: Self.nonEmpty(label))

        if let next = afterStep(step, email: nil, fromSignUp: false) {
          try await apply(next)
        }
      } catch {
        enrollRefused(error, page, key: false)
      }
    }
  }

  /// Set up a security key or passkey: the system asks the person to create one.
  func enrollWebAuthn() async {
    guard case .mfaEnroll(let page)? = state?.page, !page.expired, page.factors.contains(.webauthn)
    else {
      return
    }

    let label = Self.nonEmpty(fields.factorLabel) ?? defaultFactorLabel(.webauthn)

    await act(.enrollWebAuthn) {
      do {
        let step = try await calls.enrollWebAuthn(
          enrollmentToken: page.enrollmentToken, label: Self.nonEmpty(label), anchor: anchor)

        if let next = afterStep(step, email: nil, fromSignUp: false) {
          try await apply(next)
        }
      } catch {
        if withdrawPasskeysIfUnavailable(error) {
          enrollKeyWithdrawn(error, from: page)

          return
        }

        enrollRefused(error, page, key: true)
      }
    }
  }

  // MARK: - Recovery codes

  /// Continue past the recovery codes: only once the box says they were saved; then the
  /// answers still owed, or signed in.
  func acknowledgeRecoveryCodes() async {
    guard !busy, case .mfaEnrollmentCodes(var page)? = state?.page else {
      return
    }

    guard fields.acknowledged else {
      page.ackError = true
      go(SignInState(.mfaEnrollmentCodes(page)), redrawn: false)

      return
    }

    switch page.next {
    case .profile(let hold):
      let owed = ProfileHold(
        completionToken: hold.completionToken, fields: hold.fields, expiresAt: hold.expiresAt,
        identity: hold.identity, recoveryCodes: nil)

      go(SignInState(.finishProfile(FinishProfilePage(hold: owed, verify: page.verify))))
    case .signedIn(let signedIn):
      try? await apply(
        FlowStep(
          state: SignInState(.signedIn(identity: signedIn.identity)),
          effect: .reportSignedIn(signedIn)))
    }
  }

  // MARK: - Finishing the profile

  /// Send the answers the held sign-in owes.
  func completeProfile() async {
    guard case .finishProfile(let page)? = state?.page else {
      return
    }

    let hold = page.hold
    let typed = fields
    let asks = { (key: String) in hold.fields.contains { $0.key == key } }
    let answers = signupAnswers(hold.fields, typed: typed.profile)

    guard inputsPass(.completeProfile, Self.signUpRules(hold.fields, typed)) else {
      return
    }

    await act(.completeProfile) {
      guard let flow, let words else {
        return
      }

      do {
        let step = try await calls.completeProfile(
          completionToken: hold.completionToken,
          firstName: asks("first_name") ? Self.nonEmpty(typed.firstName) : nil,
          lastName: asks("last_name") ? Self.nonEmpty(typed.lastName) : nil,
          profile: answers.isEmpty ? nil : answers)

        if let next = afterStep(step, email: hold.identity.email, fromSignUp: false) {
          try await apply(next)
        }
      } catch {
        let code = (error as? CanopyError)?.code
        let problems = (error as? CanopyError)?.signupFieldProblems ?? []
        var kept = page

        if !problems.isEmpty {
          kept.problems = problems
          go(SignInState(.finishProfile(kept)), redrawn: false)

          return
        }

        // The hold expired, was used, or its person can no longer sign in: signing in again
        // is the way on.
        if code == "auth.profile_completion_invalid" || code == "auth.account_deactivated" {
          var opening = flow.opening(.signIn)

          opening.alert =
            code == "auth.account_deactivated"
            ? flow.refusal(error) : FormMessage(tone: .error, text: words.get(.mfaChallengeExpired))
          go(opening)
          fields.email = hold.identity.email

          return
        }

        kept.problems = []
        go(
          SignInState(
            .finishProfile(kept),
            alert: code == "version_mismatch"
              ? FormMessage(tone: .error, text: words.get(.profileChanged)) : flow.refusal(error)),
          redrawn: false)
      }
    }
  }

  /// Leave the held sign-in to lapse and sign in again, with the address filled in.
  func signOutOfProfile() {
    guard !busy, case .finishProfile(let page)? = state?.page, let flow else {
      return
    }

    go(flow.opening(.signIn))
    fields.email = page.hold.identity.email
  }
}
