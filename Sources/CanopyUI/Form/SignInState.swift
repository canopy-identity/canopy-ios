import Canopy
import Foundation

/// Where the form stands: the screen, what that screen is showing, and the message in its alert
/// slot.
struct SignInState: Equatable, Sendable {
  var page: SignInPage
  var alert: FormMessage?
  /// The inputs that stopped the last action before anything was sent, as the browser's own
  /// checks stop a form.
  var invalid: [InvalidInput] = []

  init(_ page: SignInPage, alert: FormMessage? = nil) {
    self.page = page
    self.alert = alert
  }

  /// The screen the app is told about.
  var screen: CanopySignInScreen {
    page.screen
  }
}

/// The way in the sign-in screen shows.
enum LoginView: String, Equatable, Sendable {
  case password
  case code
  case sso
  case providers
}

/// Why an emailed link can no longer be used, as the hosted pages name it.
enum LinkRefusal: String, Equatable, Sendable {
  case invalid
  case expired
  case used
  case replaced
}

/// Why an invitation can no longer be accepted, as the hosted page names it.
enum InviteRefusal: String, Equatable, Sendable {
  case invalid
  case expired
  case revoked
  case accepted
  case superseded
  case windowEnded
  case unavailable
  case inactive
}

/// A second factor a challenge can be answered with.
enum MfaFactor: String, Equatable, Sendable, CaseIterable {
  case webauthn
  case totp
  case emailOtp = "email_otp"
  case recoveryCode = "recovery_code"
}

/// A second factor a person can set up.
enum MfaEnrollmentFactor: String, Equatable, Sendable {
  case totp
  case webauthn
}

/// The password field a refusal or a mismatch is shown beside.
enum PasswordField: Equatable, Sendable {
  case password
  case confirmPassword
}

/// A session that is open: what `SignInStep.signedIn` carries.
struct SignedInStep: Equatable, Sendable {
  let identity: DirectIdentity
  let mfaEnrollmentPending: String?
  let recoveryCodes: [String]?
  let deviceRemembered: Bool?
}

/// A sign-in held for the required sign-up fields the person still owes: what
/// `SignInStep.profileCompletionRequired` carries.
struct ProfileHold: Equatable, Sendable {
  let completionToken: String
  let fields: [SignupField]
  let expiresAt: String
  let identity: DirectIdentity
  let recoveryCodes: [String]?
}

/// What follows the recovery codes of a factor set up on the way: the session, or the answers
/// the person still owes.
enum AfterCodes: Equatable, Sendable {
  case signedIn(SignedInStep)
  case profile(ProfileHold)
}

/// The sign-in screen.
struct LoginPage: Equatable, Sendable {
  var view: LoginView
  /// The emailed code was sent: the screen takes the code.
  var otpSent = false
  /// The passwordless sign-up the sign-in screen stands in for.
  var signupView = false
  /// The address whose organization requires single sign-on.
  var ssoEmail: String?
  var ssoNotFound = false
  var ssoRecoveryOpen = false
  /// The ways the typed address's organization allows, once the lookup answered.
  var narrowing: Narrowing?
}

/// The sign-up screen.
struct RegisterPage: Equatable, Sendable {
  /// Sign-up is not offered.
  var unavailable = false
  /// The fields the last sign-up was refused for.
  var problems: [SignupFieldProblem] = []
}

/// The screen that takes the code emailed to verify an address.
struct VerifyFirstPage: Equatable, Sendable {
  /// Why the address is being verified.
  enum Reason: String, Equatable, Sendable {
    case signIn = "sign_in"
    case signUp = "sign_up"
  }

  var email: String
  var reason: Reason
}

/// An email verification link the app was opened with.
struct VerifyEmailPage: Equatable, Sendable {
  /// What became of the link.
  enum Outcome: String, Equatable, Sendable {
    case verified
    case already
    case resent
    case invalid
    case expired
    case replaced
  }

  var token: String
  var outcome: Outcome?
}

/// A password reset link the app was opened with.
struct ResetPasswordPage: Equatable, Sendable {
  /// What became of the link.
  enum Outcome: Equatable, Sendable {
    case updated
    case refused(LinkRefusal)
  }

  var token: String
  var outcome: Outcome?
  var errorField: PasswordField?
}

/// A password reset by the code emailed to `email`: the code and the new password, twice.
struct ResetPasswordCodePage: Equatable, Sendable {
  /// The field a refusal or a mismatch is shown beside.
  enum ErrorField: Equatable, Sendable {
    case code
    case password
    case confirmPassword
  }

  var email: String
  /// The password was changed.
  var updated = false
  var errorField: ErrorField?
}

/// A second-factor challenge.
struct MfaChallengePage: Equatable, Sendable {
  var challengeToken: String
  /// The factors offered, in `SignInFlow.factorOrder`.
  var factors: [MfaFactor]
  var active: MfaFactor
  var emailOtpSent = false
  var fieldError = false
  var webauthnFailed = false
  /// The challenge is locked or has expired: only the way back to sign in is left.
  var ended = false
}

/// Setting up a second factor the Environment requires.
struct MfaEnrollPage: Equatable, Sendable {
  var enrollmentToken: String
  var factors: [MfaEnrollmentFactor]
  var totp: MfaEnrollmentTotp?
  var active: MfaEnrollmentFactor
  var webauthnFailed = false
  var expired = false
  /// The device opened no app for the authenticator link: the screen says so.
  var appNotOpened = false
}

/// The recovery codes of a factor just set up, shown once.
struct MfaEnrollmentCodesPage: Equatable, Sendable {
  /// What follows the codes.
  var next: AfterCodes
  /// The person continued without ticking the acknowledgement.
  var ackError = false
  /// Whether this sign-in showed a second-factor or setup screen.
  var verify: Bool
}

/// The required sign-up fields the person still owes.
struct FinishProfilePage: Equatable, Sendable {
  var hold: ProfileHold
  /// Whether this sign-in showed a second-factor or setup screen on the way here, which the step
  /// indicator names between signing in and this screen.
  var verify: Bool
  /// The fields the last answers were refused for.
  var problems: [SignupFieldProblem] = []
}

/// An invitation link the app was opened with.
struct AcceptInvitePage: Equatable, Sendable {
  var token: String
  /// What the invitation offers; `nil` when it was refused on opening.
  var invite: InvitationInfo?
  var refusal: InviteRefusal?
  /// When the access ended, for `windowEnded`, as the refusal says it.
  var endedAt: String?
  /// Who was signed in here when the invitation was read.
  var readAs: String?
  /// What accepting did, once it is accepted.
  var accepted: AcceptedInvitation?
  /// "Use my password instead": the password form despite a session.
  var preferPassword = false
  var errorField: PasswordField?
  /// The fields the last acceptance was refused for.
  var problems: [SignupFieldProblem] = []
}

/// Every screen the form can show, with what each is showing.
enum SignInPage: Equatable, Sendable {
  case login(LoginPage)
  case register(RegisterPage)
  case verifyFirst(VerifyFirstPage)
  case verifyEmail(VerifyEmailPage)
  case forgotPassword
  case resetPassword(ResetPasswordPage)
  case resetPasswordCode(ResetPasswordCodePage)
  case mfaChallenge(MfaChallengePage)
  case mfaEnroll(MfaEnrollPage)
  case mfaEnrollmentCodes(MfaEnrollmentCodesPage)
  case finishProfile(FinishProfilePage)
  case acceptInvite(AcceptInvitePage)
  /// Signed in, from the last step until the app moves on.
  case signedIn(identity: DirectIdentity)

  /// The screen the app is told about.
  var screen: CanopySignInScreen {
    switch self {
    case .login:
      return .login
    case .register:
      return .register
    case .verifyFirst:
      return .verifyFirst
    case .verifyEmail:
      return .verifyEmail
    case .forgotPassword:
      return .forgotPassword
    case .resetPassword, .resetPasswordCode:
      return .resetPassword
    case .mfaChallenge:
      return .mfaChallenge
    case .mfaEnroll:
      return .mfaEnroll
    case .mfaEnrollmentCodes:
      return .mfaEnrollmentCodes
    case .finishProfile:
      return .finishProfile
    case .acceptInvite:
      return .acceptInvite
    case .signedIn:
      return .signedIn
    }
  }
}
