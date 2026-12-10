import Canopy
import Foundation

/// The client calls the form makes. `CanopyDirectClient` answers every one; the form reads only
/// through this protocol, so a test can stand in front of a real client.
protocol SignInCalls: Sendable {
  func getConfig() async throws -> DirectAuthConfig
  func getText(language: String?, form: EmbeddedForm?) async throws -> DirectAuthText
  func getTheme() async throws -> DirectAuthTheme
  func solveCaptcha() async throws -> String

  func signInWithPassword(
    email: String, password: String, captchaToken: String?, organization: String?
  ) async throws -> SignInStep

  func signUp(
    email: String,
    password: String,
    firstName: String?,
    lastName: String?,
    profile: [String: SignupAnswer]?,
    captchaToken: String?,
    language: String?
  ) async throws -> SignInStep

  func requestEmailCode(email: String, captchaToken: String?, language: String?) async throws
  func signInWithEmailCode(email: String, code: String, organization: String?) async throws
    -> SignInStep

  func verifyEmailCode(email: String, code: String) async throws
  func resendVerificationEmail(email: String, language: String?) async throws

  func requestPasswordResetCode(email: String, language: String?) async throws
  func resetPasswordWithCode(email: String, code: String, password: String) async throws

  func resolveSso(email: String) async throws -> SsoRoute
  func signInWithSso(
    connectionID: String, type: SsoType, returnURL: URL, organization: String?, language: String?,
    anchor: PresentationAnchor?
  ) async throws -> DirectSignInResult
  func signInWithSocial(
    provider: String, returnURL: URL, organization: String?, language: String?,
    anchor: PresentationAnchor?
  ) async throws -> DirectSignInResult

  func signInWithPasskey(organization: String?, anchor: PresentationAnchor?) async throws
    -> SignInStep
  /// Waits for a passkey picked from the email field's keyboard, until one is or the task is
  /// cancelled.
  func signInWithPasskeyFromAutoFill(organization: String?, anchor: PresentationAnchor?)
    async throws -> SignInStep
  func signInWithSsoRecoveryCode(email: String, code: String) async throws -> SignInStep

  func checkEmailVerificationLink(token: String) async throws -> EmailVerificationLink
  func verifyEmail(token: String) async throws
  func resendVerificationLink(token: String, language: String?) async throws

  func checkPasswordResetLink(token: String) async throws -> PasswordResetLink
  func resetPassword(token: String, password: String) async throws

  func verifyMfaCode(
    challengeToken: String, factor: MfaCodeFactor, code: String, rememberDevice: Bool?
  ) async throws -> SignInStep
  func verifyMfaWebAuthn(
    challengeToken: String, rememberDevice: Bool?, anchor: PresentationAnchor?
  ) async throws -> SignInStep
  func sendMfaEmailCode(challengeToken: String, language: String?) async throws
  func enrollTotp(enrollmentToken: String, code: String, label: String?) async throws
    -> SignInStep
  func enrollWebAuthn(enrollmentToken: String, label: String?, anchor: PresentationAnchor?)
    async throws -> SignInStep
  func completeProfile(
    completionToken: String, firstName: String?, lastName: String?,
    profile: [String: SignupAnswer]?
  ) async throws -> SignInStep

  func getInvitation(token: String) async throws -> InvitationInfo
  func acceptInvitation(
    token: String, firstName: String?, lastName: String?, profile: [String: SignupAnswer]?,
    password: String?, language: String?
  ) async throws -> AcceptedInvitation
  /// End the session held, for an invitation meant for someone else.
  func signOut() async throws

  /// The session the client holds now, read without a request.
  func getSnapshot() async -> SessionSnapshot
  /// Wait for a session restore already in flight to settle; starts none.
  func restoreSettled() async
  /// Yields each time the session changes, until the stream is dropped.
  func changes() async -> AsyncStream<Void>
}

extension CanopyDirectClient: SignInCalls {}
