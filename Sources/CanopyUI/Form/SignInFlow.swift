import Canopy
import Foundation

/// What the device and the app let the form offer, beyond what the Environment turns on.
struct FormPlatform: Equatable, Sendable {
  /// The device can sign in with a passkey saved in iCloud Keychain (iOS 16 and later).
  var passkeys: Bool
  /// The device can answer a second factor with a security key or passkey.
  var webAuthn: Bool
  /// The keyboard of the email field can offer the person's passkeys (iOS 16 and later).
  var passkeyAutoFill = false

  /// What this device can do.
  static var current: FormPlatform {
    if #available(iOS 16, macOS 13, *) {
      #if os(iOS)
        return FormPlatform(passkeys: true, webAuthn: true, passkeyAutoFill: true)
      #else
        return FormPlatform(passkeys: true, webAuthn: true)
      #endif
    }

    // A security key answers a second factor on iOS 15; a passkey in iCloud Keychain does not.
    return FormPlatform(passkeys: false, webAuthn: true)
  }

  /// What the form may offer in the Environment `config` describes: no passkey or security key
  /// prompt while it cannot run one for a phone app, as every such call is then refused.
  func allowing(_ config: DirectAuthConfig) -> FormPlatform {
    config.nativePasskeysAvailable ? self : FormPlatform(passkeys: false, webAuthn: false)
  }
}

/// The ways in the sign-in screen can offer on this device, for this app.
struct SignInWays: Equatable, Sendable {
  var password: Bool
  var emailCode: Bool
  var passkey: Bool
  /// Single sign-on, which needs the app's return address.
  var sso: Bool
  /// Social sign-in, which needs the app's return address.
  var social: Bool

  /// Nothing to sign in with.
  var none: Bool {
    !password && !emailCode && !passkey && !sso && !social
  }
}

/// What the model does besides moving to the next state.
enum FlowEffect: Equatable, Sendable {
  case none
  /// Email a fresh verification code to the address before showing the screen that takes it.
  case resendVerification(email: String)
  /// The person is signed in: tell the app.
  case reportSignedIn(SignedInStep)
}

/// Where the form goes next, and what it does on the way.
struct FlowStep: Equatable, Sendable {
  var state: SignInState
  var effect: FlowEffect = .none
}

/// The form's rules as pure functions over the Environment's configuration, its words and what
/// the device and the app allow: which screen opens, where each sign-in step leads, and how each
/// refusal is shown. No client and no view.
struct SignInFlow: Sendable {
  /// The second factors, in the order the hosted challenge lists them.
  static let factorOrder: [MfaFactor] = [.webauthn, .totp, .emailOtp, .recoveryCode]

  /// The email verification link refusals, by the API's code.
  static let verifyRefusals: [String: VerifyEmailPage.Outcome] = [
    "auth.invalid_verification_token": .invalid,
    "auth.verification_token_expired": .expired,
    "auth.verification_token_replaced": .replaced,
  ]

  /// The password reset link refusals, by the API's code.
  static let resetRefusals: [String: LinkRefusal] = [
    "auth.invalid_reset_token": .invalid,
    "auth.reset_token_expired": .expired,
    "auth.reset_token_used": .used,
    "auth.reset_token_replaced": .replaced,
  ]

  /// The refusal each invitation error answers with, as the hosted page maps them.
  static let inviteRefusals: [String: InviteRefusal] = [
    "invite.invalid": .invalid,
    "invite.expired": .expired,
    "invite.revoked": .revoked,
    "invite.accepted": .accepted,
    "invite.superseded": .superseded,
    "invite.window_ended": .windowEnded,
    "invite.role_not_assignable": .unavailable,
    "invite.sender_unauthorized": .unavailable,
    "invite.identity_inactive": .inactive,
  ]

  /// The refusals an invitation's password field answers for.
  static let invitePasswordRefusals: Set<String> = [
    "auth.password_length",
    "auth.password_breached",
    "invite.add_to_app_password_mismatch",
    "invite.grant_password_mismatch",
  ]

  let config: DirectAuthConfig
  let words: Words
  let platform: FormPlatform
  /// Whether the app gave a return address, which social and single sign-on need.
  let hasReturnURL: Bool

  init(config: DirectAuthConfig, words: Words, platform: FormPlatform, hasReturnURL: Bool) {
    self.config = config
    self.words = words
    self.platform = platform.allowing(config)
    self.hasReturnURL = hasReturnURL
  }

  // MARK: - What is offered

  /// Whether the sign-in screen offers a passkey: the Environment signs in with passkeys, its
  /// relying party names this app, and the device can use one.
  var passkeyOffered: Bool {
    config.passkeyLoginEnabled && platform.passkeys
  }

  /// The ways in this device and app can offer.
  var ways: SignInWays {
    SignInWays(
      password: config.passwordLoginEnabled,
      emailCode: config.emailOtpLoginEnabled,
      passkey: passkeyOffered,
      sso: config.ssoLoginEnabled && hasReturnURL,
      social: !config.socialProviders.isEmpty && hasReturnURL
    )
  }

  // MARK: - Opening

  /// The opening screen for signing in or signing up.
  func opening(_ start: CanopySignInStart) -> SignInState {
    let passwordless = !config.passwordLoginEnabled

    if start == .signUp {
      if !config.allowSelfSignup {
        return SignInState(.register(RegisterPage(unavailable: true)))
      }

      if passwordless && config.emailOtpLoginEnabled {
        return SignInState(.login(LoginPage(view: .code, signupView: true)))
      }

      if !passwordless {
        return SignInState(.register(RegisterPage()))
      }
    }

    return SignInState(.login(LoginPage(view: openingView())))
  }

  /// The way in the sign-in screen opens on, as the hosted page picks it.
  func openingView() -> LoginView {
    let ways = ways

    if ways.password {
      return .password
    }

    if ways.emailCode {
      return .code
    }

    if !ways.sso && (ways.social || ways.passkey) {
      return .providers
    }

    return .sso
  }

  // MARK: - After a step

  /// The screen a sign-in step leads to, and what to do on the way.
  ///
  /// - Parameters:
  ///   - email: the address the step was answered for, where the step does not name one.
  ///   - fromSignUp: the step answers a sign-up.
  ///   - verifyShown: this sign-in has shown a second-factor or setup screen (`verifyShown(_:)`).
  func afterStep(
    _ step: SignInStep, email: String?, fromSignUp: Bool, verifyShown: Bool
  ) -> FlowStep {
    switch step {
    case .signedIn(let identity, let pending, let codes, let remembered):
      let signedIn = SignedInStep(
        identity: identity, mfaEnrollmentPending: pending, recoveryCodes: codes,
        deviceRemembered: remembered)

      if let codes, !codes.isEmpty {
        return FlowStep(
          state: SignInState(
            .mfaEnrollmentCodes(
              MfaEnrollmentCodesPage(next: .signedIn(signedIn), verify: verifyShown))))
      }

      return FlowStep(
        state: SignInState(.signedIn(identity: identity)), effect: .reportSignedIn(signedIn))
    case .mfaRequired(let token, let offered, _, _):
      let factors = Self.factorOrder.filter { factor in
        offered.contains(factor.rawValue) && (factor != .webauthn || platform.webAuthn)
      }
      let active = factors.first { $0 != .webauthn } ?? factors.first ?? .totp

      return FlowStep(
        state: SignInState(
          .mfaChallenge(MfaChallengePage(challengeToken: token, factors: factors, active: active))
        ))
    case .profileCompletionRequired(let token, let fields, let expiresAt, let identity, let codes):
      let hold = ProfileHold(
        completionToken: token, fields: fields, expiresAt: expiresAt, identity: identity,
        recoveryCodes: codes)

      // The codes of a factor enrolled on the way here are shown once, so before the answers
      // are asked, while the person still has them.
      if let codes, !codes.isEmpty {
        return FlowStep(
          state: SignInState(
            .mfaEnrollmentCodes(MfaEnrollmentCodesPage(next: .profile(hold), verify: verifyShown))
          ))
      }

      return FlowStep(
        state: SignInState(.finishProfile(FinishProfilePage(hold: hold, verify: verifyShown))))
    case .mfaEnrollmentRequired(let token, let offered, let totp, _):
      let known = offered.compactMap(MfaEnrollmentFactor.init(rawValue:))
      let usable = known.filter { $0 != .webauthn || platform.webAuthn }
      let factors = usable.isEmpty ? known : usable

      return FlowStep(
        state: SignInState(
          .mfaEnroll(
            MfaEnrollPage(
              enrollmentToken: token, factors: factors, totp: totp,
              active: usable.contains(.totp) ? .totp : .webauthn))))
    case .verifyEmail(let named):
      guard let address = named ?? email else {
        return FlowStep(state: withAlert(opening(.signIn), refusal(nil)))
      }

      let page = VerifyFirstPage(email: address, reason: fromSignUp ? .signUp : .signIn)

      // An unverified sign-in lands where the hosted page sends a fresh link; through the Direct
      // API that is a fresh code for the screen to take.
      return FlowStep(
        state: SignInState(.verifyFirst(page)),
        effect: fromSignUp ? .none : .resendVerification(email: address))
    }
  }

  /// The screen an answer from a social or single sign-on return, or a restored session, leads
  /// to. A return the person closed without finishing throws `CancellationError` instead, and
  /// they stay where they were.
  func afterResult(_ result: DirectSignInResult, verifyShown: Bool) -> FlowStep {
    switch result {
    case .step(let step):
      return afterStep(step, email: nil, fromSignUp: false, verifyShown: verifyShown)
    case .error(let error):
      return FlowStep(state: withAlert(opening(.signIn), refusal(error)))
    case .signedOut, .linked:
      return FlowStep(state: opening(.signIn))
    }
  }

  /// Whether the sign-in standing at `state` has shown a second-factor or setup screen: it is on
  /// one, or came from one to the screen it is on.
  static func verifyShown(_ state: SignInState?) -> Bool {
    switch state?.page {
    case .mfaChallenge, .mfaEnroll:
      return true
    case .mfaEnrollmentCodes(let page):
      return page.verify
    case .finishProfile(let page):
      return page.verify
    default:
      return false
    }
  }

  // MARK: - Refusals

  /// What the form says for `error`: a request that got no answer says the person is offline;
  /// anything else as `Words.refusal` words it, and no error at all is the generic sentence.
  func refusal(_ error: (any Error)?) -> FormMessage {
    guard let error else {
      return FormMessage(tone: .error, text: words.get(.commonGenericError))
    }

    if case .unreachable = error as? CanopyError {
      return FormMessage(tone: .error, text: words.get(.commonOffline))
    }

    return words.refusal(error)
  }

  /// The sign-in screen after a refusal: on the single sign-on step with the address when its
  /// organization requires single sign-on, else where it was with the refusal's sentence.
  func loginRefused(_ error: any Error, email: String, view: LoginView) -> SignInState {
    if (error as? CanopyError)?.code == "organization.sso_required" {
      return SignInState(.login(LoginPage(view: .sso, ssoEmail: email)))
    }

    return SignInState(.login(LoginPage(view: view)), alert: refusal(error))
  }

  /// The sign-in screen after a refused passkey, as the hosted page words it.
  func passkeyRefused(_ error: any Error) -> SignInState {
    let code = (error as? CanopyError)?.code
    let alert =
      code == "auth.invalid_credentials" || code == "passkey_cancelled"
      ? FormMessage(tone: .error, text: words.get(.refusalsPasskeyFailed))
      : refusal(error)

    return SignInState(.login(LoginPage(view: openingView())), alert: alert)
  }

  /// The challenge after a refusal that ends it: locked, or expired. `nil` for any other
  /// refusal, which leaves the challenge open.
  func challengeEnded(_ error: any Error, on page: MfaChallengePage) -> SignInState? {
    var ended = page

    ended.ended = true

    switch (error as? CanopyError)?.code {
    case "mfa.challenge_locked":
      return SignInState(
        .mfaChallenge(ended), alert: FormMessage(tone: .error, text: words.get(.mfaChallengeLocked))
      )
    case "mfa.challenge_invalid":
      return SignInState(
        .mfaChallenge(ended),
        alert: FormMessage(tone: .error, text: words.get(.mfaChallengeExpired)))
    default:
      return nil
    }
  }

  private func withAlert(_ state: SignInState, _ alert: FormMessage) -> SignInState {
    var state = state

    state.alert = alert

    return state
  }
}
