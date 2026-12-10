import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// The form's rules over the Environment's configuration: where it opens and where each sign-in
/// step leads, as the web form decides them.
@Suite("Sign-in flow")
struct SignInFlowTests {
  private static let identity = DirectIdentity(
    id: "00000000-0000-4000-8000-000000000001", email: "ada@example.test", firstName: "Ada",
    lastName: "Lovelace")

  private static func flow(
    platform: FormPlatform = FormPlatform(passkeys: true, webAuthn: true),
    returnURL: Bool = true,
    _ change: (inout [String: Any]) -> Void = { _ in }
  ) throws -> SignInFlow {
    SignInFlow(
      config: try FormFixtures.config {
        // An Environment that runs passkeys for this app, unless the test says otherwise.
        $0["native_passkeys_available"] = true
        change(&$0)
      }, words: Words(try FormFixtures.text()),
      platform: platform, hasReturnURL: returnURL)
  }

  /// A configuration offering only what `ways` names.
  private static func offering(
    password: Bool = false, code: Bool = false, passkey: Bool = false, sso: Bool = false,
    social: Bool = false
  ) -> (inout [String: Any]) -> Void {
    { config in
      config["password_login_enabled"] = password
      config["email_otp_login_enabled"] = code
      config["passkey_login_enabled"] = passkey
      config["native_passkeys_available"] = passkey
      config["sso_login_enabled"] = sso
      config["social_providers"] =
        social ? [["slug": "google", "kind": "google", "display_name": "Google"]] : []
    }
  }

  private static func next(_ step: SignInStep, verifyShown: Bool = false, fromSignUp: Bool = false)
    throws -> FlowStep
  {
    try flow().afterStep(
      step, email: "typed@example.test", fromSignUp: fromSignUp, verifyShown: verifyShown)
  }

  // MARK: - After each step

  @Test("signed in with no codes: the signed-in screen, reported to the app")
  func signedIn() throws {
    let step = try Self.next(
      .signedIn(
        identity: Self.identity, mfaEnrollmentPending: "2026-12-31T00:00:00Z", recoveryCodes: nil,
        deviceRemembered: nil))
    let signedIn = SignedInStep(
      identity: Self.identity, mfaEnrollmentPending: "2026-12-31T00:00:00Z", recoveryCodes: nil,
      deviceRemembered: nil)

    #expect(step.state == SignInState(.signedIn(identity: Self.identity)))
    #expect(step.effect == .reportSignedIn(signedIn))
  }

  @Test("signed in with recovery codes: the codes first, reported only after them")
  func signedInWithCodes() throws {
    let step = try Self.next(
      .signedIn(
        identity: Self.identity, mfaEnrollmentPending: nil, recoveryCodes: ["a1", "b2"],
        deviceRemembered: nil), verifyShown: true)
    let signedIn = SignedInStep(
      identity: Self.identity, mfaEnrollmentPending: nil, recoveryCodes: ["a1", "b2"],
      deviceRemembered: nil)

    #expect(
      step.state
        == SignInState(
          .mfaEnrollmentCodes(MfaEnrollmentCodesPage(next: .signedIn(signedIn), verify: true))))
    #expect(step.effect == .none)
  }

  @Test("a challenge lists its factors in the hosted order, the first that is not a key active")
  func mfaRequired() throws {
    let step = try Self.next(
      .mfaRequired(
        challengeToken: "challenge",
        factors: ["recovery_code", "totp", "webauthn", "email_otp", "sms"],
        expiresAt: "2026-12-08T00:10:00Z", identity: Self.identity))

    #expect(
      step.state
        == SignInState(
          .mfaChallenge(
            MfaChallengePage(
              challengeToken: "challenge", factors: [.webauthn, .totp, .emailOtp, .recoveryCode],
              active: .totp))))
  }

  @Test("a challenge drops the security key on a device that cannot use one")
  func mfaRequiredWithoutWebAuthn() throws {
    let flow = try Self.flow(platform: FormPlatform(passkeys: false, webAuthn: false))
    let step = flow.afterStep(
      .mfaRequired(
        challengeToken: "challenge", factors: ["webauthn", "email_otp"], expiresAt: "",
        identity: Self.identity), email: nil, fromSignUp: false, verifyShown: false)
    let onlyKey = try Self.next(
      .mfaRequired(
        challengeToken: "challenge", factors: ["webauthn"], expiresAt: "", identity: Self.identity))

    #expect(
      step.state
        == SignInState(
          .mfaChallenge(
            MfaChallengePage(challengeToken: "challenge", factors: [.emailOtp], active: .emailOtp)))
    )
    #expect(
      onlyKey.state
        == SignInState(
          .mfaChallenge(
            MfaChallengePage(challengeToken: "challenge", factors: [.webauthn], active: .webauthn)))
    )
  }

  @Test("an enrolment opens on the authenticator app when offered, else the security key")
  func mfaEnrollmentRequired() throws {
    let totp = MfaEnrollmentTotp(otpauthURI: "otpauth://totp/x", manualEntryKey: "KEY")
    let both = try Self.next(
      .mfaEnrollmentRequired(
        enrollmentToken: "enrol", factors: ["totp", "webauthn"], totp: totp,
        identity: Self.identity))
    let keyOnly = try Self.next(
      .mfaEnrollmentRequired(
        enrollmentToken: "enrol", factors: ["webauthn"], totp: nil, identity: Self.identity))

    #expect(
      both.state
        == SignInState(
          .mfaEnroll(
            MfaEnrollPage(
              enrollmentToken: "enrol", factors: [.totp, .webauthn], totp: totp, active: .totp))))
    #expect(
      keyOnly.state
        == SignInState(
          .mfaEnroll(
            MfaEnrollPage(
              enrollmentToken: "enrol", factors: [.webauthn], totp: nil, active: .webauthn))))
  }

  @Test("a profile owed: the fields, or the recovery codes first when it carries them")
  func profileCompletionRequired() throws {
    let plain = try Self.next(
      .profileCompletionRequired(
        completionToken: "hold", fields: [], expiresAt: "", identity: Self.identity,
        recoveryCodes: nil))
    let withCodes = try Self.next(
      .profileCompletionRequired(
        completionToken: "hold", fields: [], expiresAt: "", identity: Self.identity,
        recoveryCodes: ["c3"]), verifyShown: true)
    let hold = ProfileHold(
      completionToken: "hold", fields: [], expiresAt: "", identity: Self.identity,
      recoveryCodes: nil)

    #expect(
      plain.state == SignInState(.finishProfile(FinishProfilePage(hold: hold, verify: false))))

    guard case .mfaEnrollmentCodes(let page) = withCodes.state.page,
      case .profile(let held) = page.next
    else {
      Issue.record("expected the recovery codes, got \(withCodes.state)")

      return
    }

    #expect(held.completionToken == "hold")
    #expect(page.verify)
  }

  @Test("an unverified sign-in emails a fresh code; a sign-up does not")
  func verifyEmail() throws {
    let signIn = try Self.next(.verifyEmail(email: "unverified@example.test"))
    let signUp = try Self.next(.verifyEmail(email: nil), fromSignUp: true)

    #expect(
      signIn.state
        == SignInState(
          .verifyFirst(VerifyFirstPage(email: "unverified@example.test", reason: .signIn))))
    #expect(signIn.effect == .resendVerification(email: "unverified@example.test"))
    #expect(
      signUp.state
        == SignInState(.verifyFirst(VerifyFirstPage(email: "typed@example.test", reason: .signUp))))
    #expect(signUp.effect == .none)
  }

  @Test("an unverified answer with no address opens sign-in with the generic error")
  func verifyEmailWithoutAddress() throws {
    let flow = try Self.flow()
    let step = flow.afterStep(
      .verifyEmail(email: nil), email: nil, fromSignUp: false, verifyShown: false)

    #expect(step.state.page == .login(LoginPage(view: .password)))
    #expect(step.state.alert?.text == "Something went wrong. Please try again.")
  }

  @Test("a return's error opens sign-in with its refusal; signed out or linked opens sign-in")
  func results() throws {
    let flow = try Self.flow()
    let refused = CanopyError.refused(
      code: "auth.invalid_credentials", description: nil, status: 401, retryAfterSeconds: nil,
      details: nil)

    #expect(
      flow.afterResult(.error(refused), verifyShown: false).state
        == SignInState(
          .login(LoginPage(view: .password)),
          alert: FormMessage(tone: .error, text: "That email or password is incorrect.")))
    #expect(
      flow.afterResult(.signedOut, verifyShown: false).state
        == SignInState(.login(LoginPage(view: .password))))
  }

  // MARK: - Opening

  @Test("the opening view for each combination of ways")
  func openingViews() throws {
    #expect(
      try Self.flow(Self.offering(password: true, code: true, sso: true)).openingView() == .password
    )
    #expect(try Self.flow(Self.offering(code: true, sso: true)).openingView() == .code)
    #expect(try Self.flow(Self.offering(sso: true)).openingView() == .sso)
    #expect(try Self.flow(Self.offering(social: true)).openingView() == .providers)
    #expect(try Self.flow(Self.offering(passkey: true)).openingView() == .providers)
    #expect(try Self.flow(Self.offering(sso: true, social: true)).openingView() == .sso)

    let nothing = try Self.flow(Self.offering())

    #expect(nothing.ways.none)
    #expect(nothing.openingView() == .sso)
  }

  @Test("social and single sign-on need the app's return address")
  func returnAddress() throws {
    let flow = try Self.flow(returnURL: false, Self.offering(sso: true, social: true))

    #expect(flow.ways.none)
    #expect(!flow.ways.sso)
    #expect(!flow.ways.social)
  }

  @Test("a passkey is offered only when the Environment, its relying party and the device allow")
  func passkeyOffered() throws {
    let on = Self.offering(password: true, passkey: true)

    #expect(try Self.flow(on).passkeyOffered)
    #expect(
      try !Self.flow(platform: FormPlatform(passkeys: false, webAuthn: true), on).passkeyOffered)
    #expect(
      try !Self.flow {
        on(&$0)
        $0["native_passkeys_available"] = false
      }.passkeyOffered)
    #expect(try !Self.flow(Self.offering(password: true)).passkeyOffered)
    #expect(
      try Self.flow(
        platform: FormPlatform(passkeys: false, webAuthn: true), Self.offering(passkey: true)
      )
      .ways.none)
  }

  @Test("signing up opens the sign-up screen, the code screen when passwordless, or unavailable")
  func openingSignUp() throws {
    let open = { (password: Bool, code: Bool, signup: Bool) in
      try Self.flow {
        Self.offering(password: password, code: code)(&$0)
        $0["allow_self_signup"] = signup
      }.opening(.signUp)
    }

    #expect(try open(true, false, true) == SignInState(.register(RegisterPage())))
    #expect(
      try open(false, true, true) == SignInState(.login(LoginPage(view: .code, signupView: true))))
    #expect(try open(true, true, false) == SignInState(.register(RegisterPage(unavailable: true))))
    #expect(try open(true, false, true).screen == .register)
  }

  // MARK: - Refusals

  @Test("a sign-in refused because single sign-on is required moves to it with the address")
  func ssoRequired() throws {
    let flow = try Self.flow()
    let refused = CanopyError.refused(
      code: "organization.sso_required", description: nil, status: 403, retryAfterSeconds: nil,
      details: nil)

    #expect(
      flow.loginRefused(refused, email: "a@b.test", view: .password)
        == SignInState(.login(LoginPage(view: .sso, ssoEmail: "a@b.test"))))
  }

  @Test("a refused or cancelled passkey reads the passkey sentence")
  func passkeyRefused() throws {
    let flow = try Self.flow(Self.offering(password: true, passkey: true))
    let cancelled = flow.passkeyRefused(CanopyError.clientRefusal("passkey_cancelled", ""))

    #expect(cancelled.page == .login(LoginPage(view: .password)))
    #expect(cancelled.alert?.text == flow.words.get(.refusalsPasskeyFailed))
  }

  @Test("a locked or expired challenge ends; any other refusal leaves it open")
  func challengeEnded() throws {
    let flow = try Self.flow()
    let page = MfaChallengePage(challengeToken: "t", factors: [.totp], active: .totp)
    let locked = flow.challengeEnded(
      CanopyError.clientRefusal("mfa.challenge_locked", ""), on: page)
    let expired = flow.challengeEnded(
      CanopyError.clientRefusal("mfa.challenge_invalid", ""), on: page)

    #expect(locked?.alert?.text == flow.words.get(.mfaChallengeLocked))
    #expect(expired?.alert?.text == flow.words.get(.mfaChallengeExpired))

    if case .mfaChallenge(let ended)? = locked?.page {
      #expect(ended.ended)
    } else {
      Issue.record("expected the challenge, ended")
    }

    #expect(
      flow.challengeEnded(CanopyError.clientRefusal("mfa.totp_code_invalid", ""), on: page) == nil)
  }

  @Test("a request that got no answer says the person is offline")
  func offline() throws {
    let flow = try Self.flow()
    let unreachable = CanopyError.unreachable(
      url: try #require(URL(string: "https://auth.example.test")), reason: "offline")

    #expect(
      flow.refusal(unreachable) == FormMessage(tone: .error, text: flow.words.get(.commonOffline)))
  }
}
