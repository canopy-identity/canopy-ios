import Foundation

extension CanopyDirectClient {
  // MARK: - The account

  /// The signed-in person's profile. Throws `login_required`, sending nothing, when nobody is
  /// signed in; every account call does.
  public func getProfile() async throws -> AccountProfile {
    let profile = try await own("GET", "me", answer: AccountProfile.self)

    await session.follow(Self.identity(of: profile))

    return profile
  }

  /// Change the person's names or their answers to the Environment's own fields (`nil` in
  /// `profile` clears an answer; a field not named stays as it is). `version` is the profile's
  /// `version` as read: a save made since is refused with `409` and the code `version_mismatch`,
  /// so read the profile again and reapply the change.
  public func updateProfile(
    firstName: String? = nil,
    lastName: String? = nil,
    profile: [String: SignupAnswer?]? = nil,
    version: Int
  ) async throws -> AccountProfile {
    let updated = try await own(
      "PATCH",
      "me",
      body: IdentityUpdateProfile(firstName: firstName, lastName: lastName, profile: profile),
      ifMatch: String(version),
      answer: AccountProfile.self
    )

    await session.follow(Self.identity(of: updated))

    return updated
  }

  /// What the person's account security allows now: second factors, passkeys, the password and
  /// the address, and the step-up proofs each change asks for.
  public func getSecurity() async throws -> AccountSecurity {
    try await own("GET", "me/security", answer: AccountSecurity.self)
  }

  /// Change the password. Needs a step-up proof when the Environment asks for one.
  public func changePassword(currentPassword: String, newPassword: String) async throws {
    try await own(
      "POST",
      "change-password",
      body: IdentityChangePassword(currentPassword: currentPassword, newPassword: newPassword),
      stepUp: true
    )
  }

  /// Set a password for a person who has none (one who signs in by code, passkey or a provider).
  /// Needs a step-up proof.
  public func setPassword(_ newPassword: String) async throws {
    try await own(
      "POST", "set-password", body: IdentitySetPassword(newPassword: newPassword), stepUp: true)
  }

  /// Ask to change the address: a code goes to `newEmail`, which `confirmEmailChange` takes.
  public func requestEmailChange(
    newEmail: String, currentPassword: String? = nil, language: String? = nil
  ) async throws {
    try await own(
      "POST",
      "change-email",
      body: IdentityRequestEmailChange(
        newEmail: newEmail, currentPassword: currentPassword, language: language),
      stepUp: true
    )
  }

  /// Finish an address change with the code sent to the new address.
  public func confirmEmailChange(code: String) async throws {
    try await own("POST", "change-email/confirm", body: IdentityConfirmEmailChange(code: code))
  }

  /// One page of the person's sessions in this Environment, on every device.
  public func listSessions(page: Int? = nil, take: Int? = nil) async throws -> AccountSessionPage {
    var query: [(String, String)] = []

    if let page {
      query.append(("page", String(page)))
    }

    if let take {
      query.append(("take", String(take)))
    }

    let response = try await own("GET", "sessions", query: query)
    let answer = try HTTPReading.decode(
      PageEnvelope<AccountSession>.self, from: response, url: configuration.url("sessions"))

    return AccountSessionPage(sessions: answer.items, pagination: answer.pagination)
  }

  /// End one of the person's sessions, by its `id`.
  public func revokeSession(id: String) async throws {
    try await own("DELETE", "sessions/\(Self.segment(id))")
  }

  /// End every session of the person in this Environment but this one. Returns how many ended.
  public func revokeOtherSessions() async throws -> Int {
    try await own(
      "POST", "sessions/revoke-others", body: EmptyBody(),
      answer: IdentityRevokeOtherSessionsResponse.self
    ).revokedCount
  }

  /// End every session of the person in this Environment, this one with them. Their sessions in
  /// the Account's other Environments go on. Once Canopy accepts it the session here ends too,
  /// and `onSessionEnd` is called with the code `session_revoked`.
  public func revokeAllSessions() async throws {
    try await own("POST", "sessions/revoke-all", body: EmptyBody())

    await session.endOnItsOwn(
      .clientRefusal(
        "session_revoked", "Every session in this Environment was ended, this one with them."))
  }

  // MARK: - Second factors

  /// The person's second factors and passkeys.
  public func listMfaFactors() async throws -> [AccountFactor] {
    try await ownItems("mfa/factors", AccountFactor.self)
  }

  /// Begin adding an authenticator app: show its secret, then `verifyTotpEnrollment`. Needs a
  /// step-up proof.
  public func startTotpEnrollment() async throws -> TotpEnrollmentStart {
    try await own(
      "POST", "mfa/totp/enroll/start", body: EmptyBody(), stepUp: true,
      answer: TotpEnrollmentStart.self)
  }

  /// Finish adding an authenticator app with the code it shows. Returns the factor and, for a
  /// first factor, its recovery codes; show them once.
  public func verifyTotpEnrollment(
    enrollmentToken: String, code: String, label: String, language: String? = nil
  ) async throws -> FactorEnrolled {
    try await own(
      "POST",
      "mfa/totp/enroll/verify",
      body: IdentityMfaTotpEnrollVerify(
        enrollmentToken: enrollmentToken, code: code, label: label, language: language),
      answer: FactorEnrolled.self
    )
  }

  /// Remove a second factor or passkey, by its `id`. Needs a step-up proof.
  public func removeMfaFactor(id: String, language: String? = nil) async throws {
    // A body only when there is something to say: a bare DELETE stays bare.
    try await own(
      "DELETE",
      "mfa/factors/\(Self.segment(id))",
      body: language.map { EmailLanguage(language: $0) },
      stepUp: true
    )
  }

  /// Replace the person's recovery codes; the old ones stop working. Needs a step-up proof.
  public func regenerateRecoveryCodes(language: String? = nil) async throws -> RecoveryCodes {
    try await own(
      "POST",
      "mfa/recovery-codes/regenerate",
      body: EmailLanguage(language: language),
      stepUp: true,
      answer: RecoveryCodes.self
    )
  }

  /// Add a security key or passkey as a second factor: the system's prompt asks the person to
  /// create one, and `label` names it in their list of factors. Returns the factor and, for a
  /// first factor, its recovery codes; show them once. Needs a step-up proof. The person
  /// dismissing the prompt throws `passkey_cancelled`; a device that cannot run it throws
  /// `passkey_failed`.
  public func addSecurityKey(label: String, language: String? = nil) async throws -> KeyEnrolled {
    try await addKey(use: .secondFactor, label: label, language: language)
  }

  /// Add a passkey to sign in with (`signInWithPasskey`), which is not a second factor: it is
  /// accepted wherever the Environment has passkey sign-in on. The system's prompt asks the
  /// person to create one, and `label` names it. Needs a step-up proof. The person dismissing
  /// the prompt throws `passkey_cancelled`; a device that cannot run it throws `passkey_failed`.
  public func addSignInPasskey(label: String, language: String? = nil) async throws
    -> KeyEnrolled
  {
    try await addKey(use: .signIn, label: label, language: language)
  }

  private func addKey(
    use: IdentityMfaWebAuthnEnrollOptions.Use, label: String, language: String?
  ) async throws -> KeyEnrolled {
    let options = try await own(
      "POST",
      "mfa/webauthn/enroll/options",
      body: IdentityMfaWebAuthnEnrollOptions(use: use),
      stepUp: true,
      answer: MfaWebAuthnEnrollOptionsResponse.self
    )
    let registration = try await register(
      PasskeyCodec.registrationRequest(
        options.options, from: configuration.url("mfa/webauthn/enroll/options")))

    return try await own(
      "POST",
      "mfa/webauthn/enroll/verify",
      body: IdentityMfaWebAuthnEnrollVerify(
        enrollmentToken: options.enrollmentToken,
        response: PasskeyCodec.credential(registration),
        label: label,
        language: language
      ),
      answer: KeyEnrolled.self
    )
  }

  /// The devices that skip the second factor in this Environment.
  public func listTrustedDevices() async throws -> [TrustedDevice] {
    try await ownItems("mfa/trusted-devices", TrustedDevice.self)
  }

  /// Stop one device skipping the second factor, by its `id`. The remembered device this client
  /// keeps is kept, even when `id` names it: Canopy refuses it at the next sign-in, which asks
  /// for the second factor.
  public func revokeTrustedDevice(id: String) async throws {
    try await own("DELETE", "mfa/trusted-devices/\(Self.segment(id))")
  }

  /// Stop every device skipping the second factor in this Environment, this one with them. Once
  /// Canopy accepts it, the client forgets the remembered device it keeps, so its next sign-in
  /// asks for the second factor; a refusal forgets nothing. The session is not touched.
  public func revokeAllTrustedDevices() async throws {
    try await own("DELETE", "mfa/trusted-devices")
    await device.forget()
  }

  // MARK: - Step-up

  /// Prove the person again with the authenticator app's code, for the calls that ask for it.
  public func stepUpWithTotp(_ code: String) async throws -> StepUpHeld {
    try await stepUp(IdentityMfaStepUp(factor: .totp, code: code, password: nil))
  }

  /// Prove the person again with one of their recovery codes.
  public func stepUpWithRecoveryCode(_ code: String) async throws -> StepUpHeld {
    try await stepUp(IdentityMfaStepUp(factor: .recoveryCode, code: code, password: nil))
  }

  /// Prove the person again with their password.
  public func stepUpWithPassword(_ password: String) async throws -> StepUpHeld {
    try await stepUp(IdentityMfaStepUp(factor: .password, code: nil, password: password))
  }

  /// Email a code that `stepUpWithEmailCode` takes.
  public func sendStepUpEmailCode(language: String? = nil) async throws {
    try await own("POST", "mfa/step-up/email", body: EmailLanguage(language: language))
  }

  /// Prove the person again with the code `sendStepUpEmailCode` emailed.
  public func stepUpWithEmailCode(_ code: String) async throws -> StepUpHeld {
    try await stepUp(IdentityMfaStepUp(factor: .emailCode, code: code, password: nil))
  }

  /// Prove the person again with a security key or passkey: the system's prompt asks for one of
  /// the keys Canopy names. The person dismissing the prompt throws `passkey_cancelled`; a device
  /// that cannot run it throws `passkey_failed`.
  public func stepUpWithPasskey() async throws -> StepUpHeld {
    let mark = await session.mark
    let route = "mfa/step-up/webauthn/options"
    let options = try await own(
      "POST", route, answer: MfaStepUpWebAuthnOptionsResponse.self)
    let assertion = try await assert(
      PasskeyCodec.assertionRequest(options.options, from: configuration.url(route)))
    let answer = try await own(
      "POST",
      "mfa/step-up/webauthn/verify",
      body: MfaStepUpWebAuthnVerify(
        transitToken: options.transitToken, response: PasskeyCodec.credential(assertion)),
      answer: MfaStepUpResponse.self
    )

    return try await hold(answer, ifMark: mark, from: "mfa/step-up/webauthn/verify")
  }

  /// Whether a step-up proof is held now. It is held in memory only, until it expires, the
  /// person signs out or the session ends.
  public func hasStepUp() async -> Bool {
    await session.holdsStepUp
  }

  /// Forget the step-up proof held.
  public func clearStepUp() async {
    await session.clearStepUp()
  }

  private func stepUp(_ body: IdentityMfaStepUp) async throws -> StepUpHeld {
    let mark = await session.mark
    let answer = try await own(
      "POST", "mfa/step-up", body: body, answer: MfaStepUpResponse.self)

    return try await hold(answer, ifMark: mark, from: "mfa/step-up")
  }

  /// Hold the step-up proof an answer gave, unless the session changed since `mark`.
  private func hold(_ answer: MfaStepUpResponse, ifMark mark: Int, from route: String)
    async throws -> StepUpHeld
  {
    guard let expiresAt = Self.date(answer.expiresAt) else {
      throw CanopyError.unreachable(
        url: configuration.url(route),
        reason: "The response could not be read: its expires_at is not a time."
      )
    }

    try await session.holdStepUp(
      StepUpToken(token: answer.stepUpToken, expiresAt: expiresAt), ifMark: mark)

    return StepUpHeld(expiresAt: answer.expiresAt)
  }

  // MARK: - Linked social accounts

  /// The social accounts linked to the person.
  public func listLinkedAccounts() async throws -> [LinkedAccount] {
    try await ownItems("social-links", LinkedAccount.self)
  }

  /// Unlink a social account, by its `id`. A person with a password sends it; one without gives
  /// a step-up first. The last way in is never removed.
  public func unlinkSocialAccount(id: String, currentPassword: String? = nil) async throws {
    try await own(
      "DELETE",
      "social-links/\(Self.segment(id))",
      body: IdentitySocialUnlink(currentPassword: currentPassword),
      stepUp: true
    )
  }

  // MARK: - Internals

  static func identity(of profile: AccountProfile) -> DirectIdentity {
    DirectIdentity(
      id: profile.id, email: profile.email, firstName: profile.firstName,
      lastName: profile.lastName)
  }

  /// An ISO 8601 time as the API writes it, with or without milliseconds.
  static func date(_ text: String) -> Date? {
    let formatter = ISO8601DateFormatter()

    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

    if let date = formatter.date(from: text) {
      return date
    }

    formatter.formatOptions = [.withInternetDateTime]

    return formatter.date(from: text)
  }
}

/// `{}`, for a call whose route takes a JSON body with nothing in it.
struct EmptyBody: Encodable, Sendable {}
