import Canopy
import Foundation

/// A second factor a step-up can be given with, in the order the hosted page offers them.
enum SecondProof: String, CaseIterable, Equatable, Sendable {
  case webauthn
  case totp
  case recoveryCode = "recovery_code"
}

/// How the person proves it's them before a change, from `step_up_proofs`.
enum AccountProof: Equatable, Sendable {
  case factors([SecondProof])
  case password
  case emailCode
  case none
}

/// What a "Verify it's you" is in front of.
enum AccountPurpose: Equatable, Sendable {
  case add
  case addPasskey
  case remove(id: String, label: String, passkey: Bool)
  case regenerate
}

/// The field a refusal belongs to, so its message sits under it.
enum AccountField: String, Equatable, Sendable {
  case currentPassword = "current_password"
  case newPassword = "new_password"
  case confirmPassword = "confirm_password"
  case newEmail = "new_email"
  case code
}

/// What a change form remembers between drawings of itself.
struct ChangeForm: Equatable, Sendable {
  var errorField: AccountField?
  var selected: SecondProof?
  var codeSent = false
  var webauthnFailed = false
}

/// Everything the security settings show, as last read.
struct AccountOverview: Equatable, Sendable {
  var security: AccountSecurity
  var profile: AccountProfile
  var factors: [AccountFactor]
  var devices: [TrustedDevice]
  /// The sessions on the first page, and how many there are in all.
  var sessions: [AccountSession]
  var sessionsTotal: Int
  var links: [LinkedAccount]
}

/// The profile, as read, with what a refused save left in it.
struct ProfilePage: Equatable, Sendable {
  var profile: AccountProfile
  /// The fields the refused save was refused for.
  var problems: [SignupFieldProblem] = []
  /// The changes were just saved.
  var saved = false
  /// The person has edited a field since the page was drawn, so the save bar says where the
  /// changes stand now rather than what was last done.
  var edited = false
}

/// Changing the address.
struct EmailPage: Equatable, Sendable {
  var form = ChangeForm()
  var newEmail: String?
  var ssoManaged = false
}

/// Linking or unlinking a social account.
struct LinkedPage: Equatable, Sendable {
  enum Action: String, Equatable, Sendable {
    case link
    case unlink
  }

  var action: Action
  /// The provider's slug to link, or the linked account's id to unlink.
  var id: String
  var name: String
  var form = ChangeForm()
}

/// "Verify it's you" with a second factor, in front of `purpose`.
struct StepUpPage: Equatable, Sendable {
  var purpose: AccountPurpose
  var active: SecondProof?
  var fieldError = false
  var webauthnFailed = false
}

/// The first proof of a person with no second factor, in front of `purpose`.
struct FirstProofPage: Equatable, Sendable {
  var purpose: AccountPurpose
  var codeSent = false
  var errorField: AccountField?
}

/// Setting up an authenticator app.
struct TotpSetupPage: Equatable, Sendable {
  var enrollment: TotpEnrollmentStart
  var label: String?
  var codeRejected = false
  var expired = false
  /// Open authenticator app was pressed and no app opened.
  var appNotOpened = false
}

/// The recovery codes, shown once.
struct CodesPage: Equatable, Sendable {
  var codes: [String]
  /// What the security settings say once the codes are put away.
  var done: FormMessage?
  var ackError = false
}

/// A change that asks to be confirmed.
enum ConfirmKind: String, Equatable, Sendable {
  case signOutEverywhere = "sign_out_everywhere"
  case revokeAllDevices = "revoke_all_devices"
}

/// Each screen of the account form, as the web form's `State` names them.
enum AccountPage: Equatable, Sendable {
  case security(AccountOverview)
  case profile(ProfilePage)
  case password(ChangeForm)
  case email(EmailPage)
  case emailCode(email: String)
  case linked(LinkedPage)
  case stepUp(StepUpPage)
  case firstProof(FirstProofPage)
  case addMethod
  case addTotp(TotpSetupPage)
  case addWebAuthn(passkey: Bool, failed: Bool)
  case codes(CodesPage)
  case confirm(ConfirmKind)
  case ended
  case signedOut
}

/// Where the account form stands: the screen, what it shows, and the message in its alert slot.
struct AccountState: Equatable, Sendable {
  var page: AccountPage
  var alert: FormMessage?
  /// The inputs the browser's own checks stopped the last action for, marked until edited.
  var invalid: [InvalidInput] = []

  init(_ page: AccountPage, alert: FormMessage? = nil) {
    self.page = page
    self.alert = alert
  }

  /// The screen's name, as the web form's `#screenName` gives it: a password screen sets one
  /// when the person may not change one.
  func screen(settingPassword: Bool) -> CanopyAccountScreen {
    switch page {
    case .security:
      return .security
    case .profile:
      return .profile
    case .password:
      return settingPassword ? .setPassword : .changePassword
    case .email:
      return .changeEmail
    case .emailCode:
      return .confirmEmail
    case .linked(let linked):
      return linked.action == .link ? .linkAccount : .unlinkAccount
    case .stepUp(let step):
      return Self.screen(of: step.purpose)
    case .firstProof(let proof):
      return Self.screen(of: proof.purpose)
    case .addMethod:
      return .addMethod
    case .addTotp:
      return .addAuthenticator
    case .addWebAuthn(let passkey, _):
      return passkey ? .addPasskey : .addSecurityKey
    case .codes:
      return .recoveryCodes
    case .confirm(let kind):
      return kind == .signOutEverywhere ? .signOutEverywhere : .stopTrustingDevices
    case .ended:
      return .sessionEnded
    case .signedOut:
      return .signedOutEverywhere
    }
  }

  private static func screen(of purpose: AccountPurpose) -> CanopyAccountScreen {
    switch purpose {
    case .remove:
      return .removeMethod
    case .regenerate:
      return .regenerateCodes
    case .add, .addPasskey:
      return .verify
    }
  }
}
