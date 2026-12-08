import Foundation

/// Where a sign-in stands after a call that answers one. Times are as the API sends them: ISO 8601
/// strings in UTC.
public enum SignInStep: Sendable, Equatable {
  /// A session is open.
  ///
  /// - `mfaEnrollmentPending`: the end of the grace period, while the Environment requires a
  ///   second factor the person has not enrolled yet; else `nil`.
  /// - `recoveryCodes`: the recovery codes of a first factor enrolled on the way; show them once.
  /// - `deviceRemembered`: the answer to a challenge that asked to remember the device.
  case signedIn(
    identity: DirectIdentity,
    mfaEnrollmentPending: String?,
    recoveryCodes: [String]?,
    deviceRemembered: Bool?
  )

  /// The credentials were right and a second factor is due. `factors` names the ones the person
  /// has (`totp`, `email_otp`, `recovery_code`, `webauthn`); answer one with `challengeToken`
  /// before `expiresAt`, a code through `verifyMfaCode` and a security key or passkey through
  /// `verifyMfaWebAuthn`. No session yet.
  case mfaRequired(
    challengeToken: String,
    factors: [String],
    expiresAt: String,
    identity: DirectIdentity
  )

  /// A second factor is required and the person has none: enrol one of `factors` with
  /// `enrollmentToken`. `totp` carries the authenticator app's secret when one is offered; finish
  /// with `enrollTotp`, or with `enrollWebAuthn` for a new security key or passkey. No session
  /// yet.
  case mfaEnrollmentRequired(
    enrollmentToken: String,
    factors: [String],
    totp: MfaEnrollmentTotp?,
    identity: DirectIdentity
  )

  /// Every factor has cleared, but the person owes answers to the required sign-up `fields`:
  /// send them with `completionToken` before `expiresAt`, through `completeProfile`. No session
  /// yet. `recoveryCodes` are those of a first factor enrolled on the way.
  case profileCompletionRequired(
    completionToken: String,
    fields: [SignupField],
    expiresAt: String,
    identity: DirectIdentity,
    recoveryCodes: [String]?
  )

  /// The address is not verified yet: ask the person to follow the link or enter the code the
  /// verification email carries, then sign in again. `email` is the address the call named. Also
  /// what a sign-up the API accepts answers.
  case verifyEmail(email: String?)
}

/// What `start(url:)` and the single sign-on, social sign-in and account link conveniences end
/// in.
public enum DirectSignInResult: Sendable, Equatable {
  /// A sign-in step: signed in, or the next step it asks for.
  case step(SignInStep)
  /// Nobody is signed in.
  case signedOut
  /// The social account a link started is now linked to the signed-in person.
  case linked(LinkedAccount)
  /// The return signed nobody in, or linked nothing: the provider or Canopy refused it, or its
  /// `state` answers no sign-in this client started (the code `state_mismatch`). The session is
  /// as it was.
  case error(CanopyError)
}

/// A code that answers a second-factor challenge.
public enum MfaCodeFactor: String, Sendable {
  /// The code the authenticator app shows.
  case totp
  /// One of the person's recovery codes.
  case recoveryCode = "recovery_code"
  /// The code `sendMfaEmailCode` emailed.
  case emailOTP = "email_otp"
}

/// The kind of an organization's single sign-on connection, as `resolveSso` names it.
public enum SsoType: String, Sendable {
  /// A SAML identity provider.
  case saml
  /// An OpenID Connect identity provider.
  case oidc
}

/// An embedded form, by the name the API reads its words under.
public struct EmbeddedForm: RawRepresentable, Sendable, Hashable {
  /// Signing in and signing up.
  public static let signIn = EmbeddedForm(rawValue: "sign-in")
  /// The signed-in person's own account.
  public static let account = EmbeddedForm(rawValue: "account")

  /// The form's name as the API reads it.
  public let rawValue: String

  /// A form by the name the API reads it under.
  public init(rawValue: String) {
    self.rawValue = rawValue
  }
}

/// A step-up proof the client now holds: the person proved themselves again, so the calls that
/// ask for it (changing the password or the address, enrolling or removing a factor, recovery
/// codes, linking and unlinking a social account) go through until `expiresAt`.
public struct StepUpHeld: Sendable, Equatable {
  /// When the proof expires, as the API sent it.
  public let expiresAt: String
}

/// One page of the signed-in person's sessions.
public struct AccountSessionPage: Sendable, Equatable {
  /// The sessions on this page.
  public let sessions: [AccountSession]
  /// Where the page sits in the whole list.
  public let pagination: PageInfo
}
