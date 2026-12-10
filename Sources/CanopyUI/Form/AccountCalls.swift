import Canopy
import Foundation

/// The client calls the account form makes, each one the web account form makes.
/// `CanopyDirectClient` answers every one; the form reads only through this protocol, so a test
/// can stand in front of a real client.
protocol AccountCalls: Sendable {
  func getConfig() async throws -> DirectAuthConfig
  func getText(language: String?, form: EmbeddedForm?) async throws -> DirectAuthText
  func getTheme() async throws -> DirectAuthTheme

  /// The session the client holds now, read without a request.
  func getSnapshot() async -> SessionSnapshot
  /// Restore the session, or finish a social link that came back, once.
  func start(url: URL?) async throws -> DirectSignInResult
  /// Yields each time the session changes, until the stream is dropped.
  func changes() async -> AsyncStream<Void>

  // Reading
  func getProfile() async throws -> AccountProfile
  func getSecurity() async throws -> AccountSecurity
  func listMfaFactors() async throws -> [AccountFactor]
  func listTrustedDevices() async throws -> [TrustedDevice]
  func listSessions(page: Int?, take: Int?) async throws -> AccountSessionPage
  func listLinkedAccounts() async throws -> [LinkedAccount]

  // The profile, the password and the address
  func updateProfile(
    firstName: String?, lastName: String?, profile: [String: SignupAnswer?]?, version: Int
  ) async throws -> AccountProfile
  func changePassword(currentPassword: String, newPassword: String) async throws
  func setPassword(_ newPassword: String) async throws
  func requestEmailChange(newEmail: String, currentPassword: String?, language: String?)
    async throws
  func confirmEmailChange(code: String) async throws

  // Proving who you are again
  func stepUpWithTotp(_ code: String) async throws -> StepUpHeld
  func stepUpWithRecoveryCode(_ code: String) async throws -> StepUpHeld
  func stepUpWithPassword(_ password: String) async throws -> StepUpHeld
  func sendStepUpEmailCode(language: String?) async throws
  func stepUpWithEmailCode(_ code: String) async throws -> StepUpHeld
  func stepUpWithPasskey() async throws -> StepUpHeld
  /// Drop the step-up proof the client holds.
  func clearStepUp() async

  // Second factors and passkeys
  func startTotpEnrollment() async throws -> TotpEnrollmentStart
  func verifyTotpEnrollment(enrollmentToken: String, code: String, label: String, language: String?)
    async throws -> FactorEnrolled
  func addSecurityKey(label: String, language: String?) async throws -> KeyEnrolled
  func addSignInPasskey(label: String, language: String?) async throws -> KeyEnrolled
  func removeMfaFactor(id: String, language: String?) async throws
  func regenerateRecoveryCodes(language: String?) async throws -> RecoveryCodes

  // Sessions and trusted devices
  func revokeSession(id: String) async throws
  func revokeOtherSessions() async throws -> Int
  func revokeAllSessions() async throws
  func revokeTrustedDevice(id: String) async throws
  func revokeAllTrustedDevices() async throws

  // Linked sign-in accounts
  func linkSocialAccount(provider: String, returnURL: URL, currentPassword: String?) async throws
    -> DirectSignInResult
  func unlinkSocialAccount(id: String, currentPassword: String?) async throws
}

extension CanopyDirectClient: AccountCalls {}
