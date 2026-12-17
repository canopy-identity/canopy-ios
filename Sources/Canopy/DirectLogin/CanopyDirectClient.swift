import AuthenticationServices
import Foundation

/// A client for a native app that draws its own sign-in form and signs people in through Canopy's
/// Direct API (`/v1/identity/auth/*`), with a publishable key marked native.
///
/// The app sends what the person types; Canopy answers each step, and the client keeps the
/// session one opens. The refresh token is kept in the Keychain by default, so the session
/// survives the app quitting: call `start()` when the app launches, which trades it for a new
/// access token. The access token is refreshed when it is about to expire, and the session ends
/// on its own only when Canopy refuses a refresh or says the session is over. Every method may be
/// called from any task.
public final class CanopyDirectClient: Sendable {
  let configuration: DirectConfiguration
  let api: DirectAPI
  let session: Session
  let pending: PendingReturns
  let reads = PublicReads()
  let authenticator: any WebAuthenticator
  let passkeys: any PasskeyAuthenticator
  let device: RememberedDevice
  let random: RandomSource
  let clock: SessionClock

  /// A client for the Environment whose publishable key is `publishableKey`.
  ///
  /// - Parameters:
  ///   - publishableKey: The Environment's publishable key (`pk_…`) marked native. It is not a
  ///     secret.
  ///   - baseURL: Where the Direct API is: `https://auth.canopy-io.com`, or your custom auth
  ///     domain.
  ///   - tokenStore: Where the refresh token is kept between launches. The client takes it over.
  ///     Defaults to the Keychain, under the service `com.canopy-io.session` and an account naming
  ///     the base URL and the publishable key. The `state` of a single sign-on or social sign-in
  ///     waiting for its return, and the remembered device (`verifyMfaCode`'s
  ///     `rememberDevice`), are each kept in a Keychain item of their own beside it.
  ///   - presentationAnchor: The window the browser sheet of a single sign-on, social sign-in or
  ///     account link, and the passkey prompt, are presented over. Defaults to the app's key
  ///     window.
  ///   - onSessionEnd: Called once when the session ends on its own: Canopy refused a refresh,
  ///     the person ended every session in the Environment (`session_revoked`), or Canopy refused
  ///     a call because the session is over. A refresh that could not finish (no answer, a server
  ///     fault, a rate limit) ends nothing.
  public convenience init(
    publishableKey: String,
    baseURL: URL,
    tokenStore: sending (any TokenStore)? = nil,
    presentationAnchor: (@MainActor @Sendable () -> ASPresentationAnchor)? = nil,
    onSessionEnd: (@Sendable (CanopyError) -> Void)? = nil
  ) {
    let configuration = DirectConfiguration(baseURL: baseURL, publishableKey: publishableKey)

    let account = "direct \(configuration.baseURL) \(publishableKey)"

    self.init(
      configuration: configuration,
      store: tokenStore ?? KeychainTokenStore(service: "com.canopy-io.session", account: account),
      pendingWipe: FilePendingWipe(name: account),
      pendingStore: KeychainTokenStore(
        service: "com.canopy-io.session",
        account: "direct-pending \(configuration.baseURL) \(publishableKey)"
      ),
      deviceStore: KeychainTokenStore(
        service: "com.canopy-io.session",
        account: "direct-device \(configuration.baseURL) \(publishableKey)"
      ),
      transport: URLSessionTransport(),
      authenticator: SystemWebAuthenticator(presentationAnchor: presentationAnchor),
      passkeys: SystemPasskeyAuthenticator(presentationAnchor: presentationAnchor),
      clock: .system,
      random: .system,
      onSessionEnd: onSessionEnd
    )
  }

  init(
    configuration: DirectConfiguration,
    store: sending any TokenStore,
    pendingWipe: any PendingWipe = MemoryPendingWipe(),
    pendingStore: sending any TokenStore,
    deviceStore: sending any TokenStore,
    transport: any HTTPTransport,
    authenticator: any WebAuthenticator,
    passkeys: any PasskeyAuthenticator,
    clock: SessionClock,
    random: RandomSource,
    onSessionEnd: (@Sendable (CanopyError) -> Void)?
  ) {
    let api = DirectAPI(configuration: configuration, transport: transport)

    self.configuration = configuration
    self.api = api
    session = Session(
      apiOrigin: configuration.baseURL,
      store: store,
      pendingWipe: pendingWipe,
      refresher: DirectRefresher(api: api),
      persistence: .refreshToken,
      transport: transport,
      clock: clock,
      onSessionEnd: onSessionEnd
    )
    pending = PendingReturns(store: pendingStore, clock: clock)
    device = RememberedDevice(store: deviceStore, clock: clock)
    self.authenticator = authenticator
    self.passkeys = passkeys
    self.random = random
    self.clock = clock
  }

  // MARK: - Starting

  /// Restore the session when the app starts, and finish a single sign-on, social sign-in or
  /// account link the app was opened from.
  ///
  /// Given no `url`, or one carrying no return: the refresh token kept from an earlier launch is
  /// traded once. The result is `.step(.signedIn)` with the person, or `.signedOut` when nothing
  /// was kept or Canopy refused it, which ends nothing, as no session was open.
  ///
  /// Given the address a return came back to (its query carries `state`, and `sso_token`,
  /// `link_code` or `error`): the `state` is checked against the one kept when the person left,
  /// and forgotten. A sign-in's `sso_token` is redeemed, which can still ask for a second factor;
  /// a link's `link_code` is claimed for the person signed in. A sign-in's return is redeemed
  /// with the PKCE `code_verifier` kept with its `state`. A refusal, or a `state` this client did
  /// not keep or kept with no verifier (`state_mismatch`, sending nothing), is `.error`, not a
  /// thrown error; after a mismatch the session is restored as on any start.
  ///
  /// Throws when a restore could not finish (no answer, a server fault, a rate limit), settling
  /// nothing, so the next call tries again; and the store's error when it cannot be read, for
  /// example before the device's first unlock.
  public func start(url: URL? = nil) async throws -> DirectSignInResult {
    try await session.receiveCall()

    guard let url else {
      return try await restore()
    }

    let parameters = HostedLogin.queryParameters(of: url)

    guard
      parameters["state"] != nil || parameters["sso_token"] != nil
        || parameters["link_code"] != nil
    else {
      return try await restore()
    }

    let pending = await pending.take(parameters["state"] ?? "")
    let isLink = pending?.kind == .link

    // A return answers only the kind of request it was started as: a sign-in's `state` never
    // accepts a `link_code`, a link's never an `sso_token`. A sign-in kept with no PKCE verifier
    // is not one this client could redeem, so it is a state the client does not know.
    guard let pending,
      !(parameters["link_code"] != nil && !isLink),
      !(parameters["sso_token"] != nil && isLink),
      isLink || pending.codeVerifier != nil
    else {
      let mismatch = CanopyError.clientRefusal(
        "state_mismatch", "The return does not answer a sign-in or link this client started.")

      _ = try await restore()

      return .error(mismatch)
    }

    if let error = parameters["error"] {
      let refusal = CanopyError.refused(
        code: error,
        description: parameters["error_description"],
        status: nil,
        retryAfterSeconds: nil,
        details: nil
      )

      if isLink {
        _ = try await restore()
      }

      return .error(refusal)
    }

    if isLink {
      return try await finishLink(parameters["link_code"] ?? "")
    }

    do {
      let step = try await signIn(
        "sso/authenticate",
        AuthenticateIdentitySso(
          publishableKey: configuration.publishableKey,
          ssoToken: parameters["sso_token"] ?? "",
          trustedDeviceToken: await device.token(),
          organization: pending.organization,
          codeVerifier: pending.codeVerifier
        ),
        email: nil
      )

      return .step(step)
    } catch let error as CanopyError {
      return .error(error)
    }
  }

  /// Wait for a session restore already in flight to settle, so a read that depends on who is
  /// signed in sees its outcome. Starts no restore of its own.
  package func restoreSettled() async {
    await session.refreshSettled()
  }

  private func restore() async throws -> DirectSignInResult {
    guard let identity = try await session.resume() else {
      return .signedOut
    }

    return .step(
      .signedIn(
        identity: identity, mfaEnrollmentPending: nil, recoveryCodes: nil, deviceRemembered: nil)
    )
  }

  // MARK: - The Environment's configuration

  /// The Environment's sign-in methods, branding, sign-up fields and languages. Read once and
  /// held; a read that failed is asked again by the next call.
  public func getConfig() async throws -> DirectAuthConfig {
    let api = api
    let key = configuration.publishableKey

    return try await reads.config {
      let request = try api.request("GET", "config", query: [("publishable_key", key)])
      let response = try await api.send(request)

      return try DirectAPI.data(DirectAuthConfig.self, of: response, url: request.url)
    }
  }

  /// The words of an embedded form in `language` (the Environment's default when `nil`), with
  /// the Environment's own wording laid over Canopy's. Held with its `ETag`, one copy for each
  /// language and form, and asked for again with it: an unchanged answer returns the copy held.
  public func getText(language: String? = nil, form: EmbeddedForm? = nil) async throws
    -> DirectAuthText
  {
    var query = [("publishable_key", configuration.publishableKey)]

    if let language {
      query.append(("language", language))
    }

    if let form {
      query.append(("form", form.rawValue))
    }

    let key = "\(language ?? "")\u{0}\(form?.rawValue ?? "")"
    let held = await reads.text(for: key)
    let answer = try await conditional("config/text", query: query, held: held)

    await reads.hold(answer, for: key)

    return answer.value
  }

  /// The embedded form's look as values (colors, fonts, sizes, the logo) for drawing it with the
  /// platform's own views. Held with its `ETag` and asked for again with it, as `getText` is.
  public func getTheme() async throws -> DirectAuthTheme {
    let held = await reads.heldTheme()
    let answer = try await conditional(
      "config/theme", query: [("publishable_key", configuration.publishableKey)], held: held)

    await reads.hold(answer)

    return answer.value
  }

  private func conditional<T: Decodable & Sendable>(
    _ route: String, query: [(String, String)], held: PublicReads.Tagged<T>?
  ) async throws -> PublicReads.Tagged<T> {
    var request = try api.request("GET", route, query: query)

    if let etag = held?.etag {
      request.headers["If-None-Match"] = etag
    }

    let response = try await api.send(request)

    if response.status == 304 {
      guard let held else {
        throw CanopyError.refused(
          code: "server_error",
          description: "The API answered 304 to a read that sent no tag.",
          status: 304,
          retryAfterSeconds: nil,
          details: nil
        )
      }

      return held
    }

    return PublicReads.Tagged(
      etag: response.header("ETag"),
      value: try DirectAPI.data(T.self, of: response, url: request.url)
    )
  }

  /// Solve a CAPTCHA challenge for a call that takes `captchaToken`: read one from Canopy and
  /// work out its answer on this device. Needed when the configuration's `requireCaptchaLogin`
  /// (signing in, emailed codes) or `requireCaptchaSignup` (signing up) is on. The work takes a
  /// moment, off the main actor; cancelling the task stops it.
  public func solveCaptcha() async throws -> String {
    let request = try api.request("GET", "captcha/challenge")
    let response = try await api.send(request)
    let challenge = try DirectAPI.data(JSONValue.self, of: response, url: request.url)

    return try CaptchaSolver.token(answering: challenge)
  }

  // MARK: - Signing in

  /// Sign in with an email address and password. `captchaToken` is `solveCaptcha()`'s answer,
  /// when the Environment requires one; `organization` (its id) starts the session inside that
  /// organization. An unverified address is `.verifyEmail`, not an error.
  public func signInWithPassword(
    email: String,
    password: String,
    captchaToken: String? = nil,
    organization: String? = nil
  ) async throws -> SignInStep {
    try await signIn(
      "login",
      IdentityLogin(
        publishableKey: configuration.publishableKey,
        email: email,
        password: password,
        captchaToken: captchaToken,
        organization: organization,
        trustedDeviceToken: await device.token()
      ),
      email: email
    )
  }

  /// Sign an organization's administrator in with one of its SSO recovery codes, while its
  /// identity provider is unavailable.
  public func signInWithSsoRecoveryCode(email: String, code: String) async throws -> SignInStep {
    try await signIn(
      "login/sso-recovery",
      IdentityLoginSsoRecovery(
        publishableKey: configuration.publishableKey, email: email, code: code),
      email: email
    )
  }

  /// Register a new person. `profile` answers the Environment's own sign-up fields, by key. The
  /// person confirms their address before they can sign in, and Canopy answers the same whether
  /// or not the address already had an account, so the result of an accepted sign-up is always
  /// `.verifyEmail` with the address given. `language` is the language the form is shown in: the
  /// person keeps it, and their emails are written in it.
  public func signUp(
    email: String,
    password: String,
    firstName: String? = nil,
    lastName: String? = nil,
    profile: [String: SignupAnswer]? = nil,
    captchaToken: String? = nil,
    language: String? = nil
  ) async throws -> SignInStep {
    try await api.post(
      "register",
      IdentityRegister(
        publishableKey: configuration.publishableKey,
        email: email,
        password: password,
        firstName: firstName,
        lastName: lastName,
        profile: profile?.json,
        captchaToken: captchaToken,
        language: language
      )
    )

    return .verifyEmail(email: email)
  }

  /// Email a sign-in code to `email`; finish with `signInWithEmailCode`. Canopy answers the same
  /// whether or not a code was sent.
  public func requestEmailCode(
    email: String, captchaToken: String? = nil, language: String? = nil
  ) async throws {
    try await api.post(
      "login/email-otp/start",
      IdentityEmailOtpStart(
        publishableKey: configuration.publishableKey,
        email: email,
        captchaToken: captchaToken,
        language: language
      )
    )
  }

  /// Sign in with the code `requestEmailCode` emailed.
  public func signInWithEmailCode(email: String, code: String, organization: String? = nil)
    async throws -> SignInStep
  {
    try await signIn(
      "login/email-otp/verify",
      IdentityEmailOtpVerify(
        publishableKey: configuration.publishableKey,
        email: email,
        code: code,
        organization: organization,
        trustedDeviceToken: await device.token()
      ),
      email: email
    )
  }

  /// Answer an `.mfaRequired` step with a code: the authenticator app's, a recovery code, or the
  /// one `sendMfaEmailCode` emailed.
  ///
  /// `rememberDevice` asks Canopy to skip the second factor on this device for the
  /// Environment's trusted-device days. The client keeps the remembered device for the app, in
  /// the Keychain apart from the session, and sends it with every password, emailed-code,
  /// passkey and single sign-on sign-in, whoever signs in. Signing out, the session ending and
  /// the app quitting leave it. It is forgotten when its time runs out, when another remembered
  /// device replaces it, and when `revokeAllTrustedDevices()` succeeds.
  public func verifyMfaCode(
    challengeToken: String,
    factor: MfaCodeFactor,
    code: String,
    rememberDevice: Bool? = nil
  ) async throws -> SignInStep {
    switch factor {
    case .totp:
      return try await signIn(
        "mfa/challenge/totp",
        MfaChallengeTotp(
          challengeToken: challengeToken, code: code, rememberDevice: rememberDevice),
        email: nil
      )
    case .recoveryCode:
      return try await signIn(
        "mfa/challenge/recovery-code",
        MfaChallengeRecoveryCode(
          challengeToken: challengeToken, code: code, rememberDevice: rememberDevice),
        email: nil
      )
    case .emailOTP:
      return try await signIn(
        "mfa/challenge/email-otp/verify",
        MfaChallengeEmailOtpVerify(
          challengeToken: challengeToken, code: code, rememberDevice: rememberDevice),
        email: nil
      )
    }
  }

  /// Answer an `.mfaRequired` step that offers `webauthn` with a security key or passkey: the
  /// system's prompt asks the person for one of the keys Canopy names. `rememberDevice` asks
  /// Canopy to skip the second factor on this device for the Environment's trusted-device days;
  /// the client keeps the remembered device as `verifyMfaCode` describes.
  /// The person dismissing the prompt, or holding no key that answers, throws
  /// `passkey_cancelled`; a device that cannot run it throws `passkey_failed`.
  public func verifyMfaWebAuthn(challengeToken: String, rememberDevice: Bool? = nil)
    async throws -> SignInStep
  {
    try await verifyMfaWebAuthn(
      challengeToken: challengeToken, rememberDevice: rememberDevice, anchor: nil)
  }

  /// `verifyMfaWebAuthn`, the prompt presented over `anchor`'s window, or the client's when
  /// `nil`.
  package func verifyMfaWebAuthn(
    challengeToken: String, rememberDevice: Bool?, anchor: PresentationAnchor?
  ) async throws -> SignInStep {
    let request = try api.request(
      "POST", "mfa/challenge/webauthn/options",
      body: MfaChallengeWebAuthnOptions(challengeToken: challengeToken))
    let options = try DirectAPI.data(
      MfaChallengeWebAuthnOptionsResponse.self, of: try await api.send(request), url: request.url)
    let assertion = try await assert(
      PasskeyCodec.assertionRequest(
        relyingPartyID: options.rpId,
        challenge: options.challenge,
        allowCredentials: options.allowCredentials,
        timeout: options.timeout,
        userVerification: options.userVerification.rawValue,
        extensions: options.extensions,
        from: request.url
      ),
      anchor: anchor
    )

    return try await signIn(
      "mfa/challenge/webauthn/verify",
      MfaChallengeWebAuthnVerify(
        challengeToken: challengeToken,
        response: PasskeyCodec.credential(assertion),
        rememberDevice: rememberDevice
      ),
      email: nil
    )
  }

  /// Email a code for an `.mfaRequired` step that offers `email_otp`.
  public func sendMfaEmailCode(challengeToken: String, language: String? = nil) async throws {
    try await api.post(
      "mfa/challenge/email-otp/send",
      MfaChallengeEmailOtpSend(challengeToken: challengeToken, language: language)
    )
  }

  /// Finish an `.mfaEnrollmentRequired` step with the
  /// authenticator app: the `code` it shows for the step's `totp` secret. Signed in on success,
  /// with the new factor's recovery codes, or `.profileCompletionRequired` carrying them.
  public func enrollTotp(enrollmentToken: String, code: String, label: String? = nil)
    async throws -> SignInStep
  {
    try await signIn(
      "login/mfa-enroll/totp/verify",
      IdentityLoginMfaEnrollTotpVerify(
        publishableKey: configuration.publishableKey,
        enrollmentToken: enrollmentToken,
        code: code,
        label: label
      ),
      email: nil
    )
  }

  /// Finish an `.mfaEnrollmentRequired` step that offers `webauthn` with a new security key or
  /// passkey: the system's prompt asks the person to create one. `label` names it in the
  /// person's list of factors. Signed in on success, as `enrollTotp` is. The person dismissing
  /// the prompt throws `passkey_cancelled`; a device that cannot run it throws `passkey_failed`.
  public func enrollWebAuthn(enrollmentToken: String, label: String? = nil) async throws
    -> SignInStep
  {
    try await enrollWebAuthn(enrollmentToken: enrollmentToken, label: label, anchor: nil)
  }

  /// `enrollWebAuthn`, the prompt presented over `anchor`'s window, or the client's when `nil`.
  package func enrollWebAuthn(
    enrollmentToken: String, label: String?, anchor: PresentationAnchor?
  ) async throws -> SignInStep {
    let options = try await api.post(
      "login/mfa-enroll/webauthn/options",
      IdentityLoginMfaEnrollWebAuthnOptions(
        publishableKey: configuration.publishableKey, enrollmentToken: enrollmentToken),
      answer: MfaWebAuthnEnrollOptionsResponse.self
    )
    let registration = try await register(
      PasskeyCodec.registrationRequest(
        options.options, from: configuration.url("login/mfa-enroll/webauthn/options")),
      anchor: anchor)

    return try await signIn(
      "login/mfa-enroll/webauthn/verify",
      IdentityLoginMfaEnrollWebAuthnVerify(
        publishableKey: configuration.publishableKey,
        enrollmentToken: options.enrollmentToken,
        response: PasskeyCodec.credential(registration),
        label: label
      ),
      email: nil
    )
  }

  /// Sign in with a passkey, no address typed: the system's prompt offers the passkeys the
  /// person saved for the Environment's domain. A passkey proves both factors, so the result is
  /// never `.mfaRequired`. `organization` (its id) starts the session inside that organization.
  /// An unverified address is `.verifyEmail` with no `email`. The person dismissing the prompt,
  /// or holding no passkey for the domain, throws `passkey_cancelled`; a device that cannot run
  /// it throws `passkey_failed`.
  public func signInWithPasskey(organization: String? = nil) async throws -> SignInStep {
    try await signInWithPasskey(organization: organization, anchor: nil)
  }

  /// `signInWithPasskey`, the prompt presented over `anchor`'s window, or the client's when
  /// `nil`.
  package func signInWithPasskey(organization: String?, anchor: PresentationAnchor?)
    async throws -> SignInStep
  {
    try await signInWithPasskey(organization: organization, anchor: anchor, autoFill: false)
  }

  /// Sign in with a passkey picked from the keyboard of the focused email field, as
  /// `signInWithPasskey` does from its prompt: the options are asked for, then the system
  /// offers the saved passkeys above the keyboard until one is picked or the task is cancelled
  /// (`CancellationError`). iOS 16 and later; elsewhere `passkey_failed`, sending only the
  /// options request.
  package func signInWithPasskeyFromAutoFill(organization: String?, anchor: PresentationAnchor?)
    async throws -> SignInStep
  {
    try await signInWithPasskey(organization: organization, anchor: anchor, autoFill: true)
  }

  private func signInWithPasskey(
    organization: String?, anchor: PresentationAnchor?, autoFill: Bool
  ) async throws -> SignInStep {
    let options = try await api.post(
      "login/passkey/options",
      IdentityPasskeyOptions(publishableKey: configuration.publishableKey),
      answer: IdentityPasskeyOptionsResponse.self
    )
    let request = try PasskeyCodec.assertionRequest(
      options.options, from: configuration.url("login/passkey/options"))
    let assertion = try await assert(request, anchor: anchor, autoFill: autoFill)

    return try await signIn(
      "login/passkey/verify",
      IdentityPasskeyVerify(
        publishableKey: configuration.publishableKey,
        passkeyToken: options.passkeyToken,
        response: PasskeyCodec.credential(assertion),
        organization: organization,
        trustedDeviceToken: await device.token()
      ),
      email: nil
    )
  }

  /// Run an assertion on the device's authenticator, over `anchor`'s window when one is given,
  /// from the keyboard with `autoFill`; a refusal fails the call.
  func assert(
    _ request: PasskeyAssertionRequest, anchor: PresentationAnchor? = nil, autoFill: Bool = false
  ) async throws -> PasskeyAssertion {
    do {
      return autoFill
        ? try await passkeys.assertFromAutoFill(request, anchor: anchor)
        : try await passkeys.assert(request, anchor: anchor)
    } catch let refusal as PasskeyRefusal {
      throw refusal.error
    }
  }

  /// Run a registration on the device's authenticator, over `anchor`'s window when one is
  /// given; a refusal fails the call.
  func register(_ request: PasskeyRegistrationRequest, anchor: PresentationAnchor? = nil)
    async throws -> PasskeyRegistration
  {
    do {
      return try await passkeys.register(request, anchor: anchor)
    } catch let refusal as PasskeyRefusal {
      throw refusal.error
    }
  }

  /// Finish a `.profileCompletionRequired` step with the answers it asked for: the names, and
  /// `profile` for the Environment's own fields, by key. A refused answer leaves the sign-in
  /// held, so the same token can be sent again.
  public func completeProfile(
    completionToken: String,
    firstName: String? = nil,
    lastName: String? = nil,
    profile: [String: SignupAnswer]? = nil
  ) async throws -> SignInStep {
    try await signIn(
      "login/profile",
      IdentityLoginProfile(
        completionToken: completionToken,
        firstName: firstName,
        lastName: lastName,
        profile: profile?.json
      ),
      email: nil
    )
  }

  /// Move the session into another of the person's organizations, by its id: `.signedIn`, or
  /// `.mfaRequired` when the organization asks a second factor first, which `verifyMfaCode`
  /// answers; until then the session stays where it is. A refusal leaves the session as it was.
  public func switchOrganization(_ organizationID: String) async throws -> SignInStep {
    try await session.receiveCall()

    guard let identity = await session.identity else {
      throw CanopyError.notSignedIn
    }

    let endings = await session.endings
    let answer = try await api.post(
      "switch-organization",
      SwitchOrganization(orgID: organizationID, refreshToken: await session.refreshTokenStored),
      answer: IdentityOrganizationSwitchResponse.self
    )

    return try await step(
      of: IdentityLoginResponse(
        requiresMfaChallenge: answer.requiresMfaChallenge,
        expiresIn: answer.expiresIn,
        identity: identity,
        accessToken: answer.accessToken,
        tokenType: answer.tokenType,
        refreshToken: answer.refreshToken,
        deviceRemembered: nil,
        trustedDeviceToken: nil,
        trustedDeviceExpiresAt: nil,
        mfaChallenge: answer.mfaChallenge,
        mfaEnrollmentPending: answer.mfaEnrollmentPending,
        graceExpiresAt: answer.graceExpiresAt,
        requiresMfaEnrollment: nil,
        mfaEnrollment: nil,
        requiresProfileCompletion: nil,
        profileCompletion: nil,
        recoveryCodes: nil
      ),
      endings: endings,
      url: configuration.url("switch-organization")
    )
  }

  /// Sign out: forget the session here first, then ask Canopy to end it. Whatever Canopy answers,
  /// the client is signed out; no answer at all throws `unreachable`, since the session may still
  /// stand at Canopy. A store that cannot be read or cannot delete the session does not keep the
  /// person signed in: the deletion is tried again before the store is next read or written, the
  /// next launch starts signed out, and the store's error is thrown once Canopy has answered.
  public func signOut() async throws {
    await session.receiveSignOut()

    let (accessToken, refreshToken, wipeFailure) = await session.signOutDirect()

    try await logout(accessToken: accessToken, refreshToken: refreshToken)

    if let wipeFailure {
      throw wipeFailure
    }
  }

  private func logout(accessToken: String?, refreshToken: String?) async throws {
    var request = try api.request(
      "POST", "logout", body: IdentityLogout(refreshToken: refreshToken))

    if let accessToken {
      request.headers["Authorization"] = "Bearer \(accessToken)"
    }

    do {
      _ = try await api.send(request)
    } catch let error as CanopyError {
      // A refusal is not raised: there was no session left to end there.
      if case .refused = error {
        return
      }

      throw error
    }
  }

  /// One step of a sign-in. A refusal because the address is unverified is the next step, not a
  /// failure.
  private func signIn(_ route: String, _ body: any Encodable & Sendable, email: String?)
    async throws -> SignInStep
  {
    let endings = await session.endings
    let request = try api.request("POST", route, body: body)
    let answer: IdentityLoginResponse

    do {
      let response = try await api.send(request)

      answer = try DirectAPI.data(IdentityLoginResponse.self, of: response, url: request.url)
    } catch let error as CanopyError where error.code == "auth.email_not_verified" {
      return .verifyEmail(email: email)
    }

    return try await step(of: answer, endings: endings, url: request.url)
  }

  /// What a sign-in's answer means, asked while `endings` sessions had ended. An answer that
  /// arrives after a session ended (a sign-out, every session ended, a refused refresh) is not
  /// kept: the session it opened is signed out, and the call throws `session_changed`.
  private func step(of answer: IdentityLoginResponse, endings: Int, url: URL) async throws
    -> SignInStep
  {
    // The remembered device belongs to the device, not the session: an answer that gives one
    // replaces the token kept, even when the session it opened is not kept.
    await device.keep(token: answer.trustedDeviceToken, expiresAt: answer.trustedDeviceExpiresAt)

    guard await session.endings == endings else {
      try? await endLate(answer)

      throw CanopyError.sessionChanged
    }

    if answer.requiresMfaChallenge, let challenge = answer.mfaChallenge {
      return .mfaRequired(
        challengeToken: challenge.challengeToken,
        factors: challenge.availableFactors.map(\.rawValue),
        expiresAt: challenge.expiresAt,
        identity: answer.identity
      )
    }

    if answer.requiresMfaEnrollment == true, let enrollment = answer.mfaEnrollment {
      return .mfaEnrollmentRequired(
        enrollmentToken: enrollment.enrollmentToken,
        factors: enrollment.availableFactors.map(\.rawValue),
        totp: enrollment.totp,
        identity: answer.identity
      )
    }

    if answer.requiresProfileCompletion == true, let held = answer.profileCompletion {
      return .profileCompletionRequired(
        completionToken: held.completionToken,
        fields: held.fields,
        expiresAt: held.expiresAt,
        identity: answer.identity,
        recoveryCodes: answer.recoveryCodes
      )
    }

    guard let accessToken = answer.accessToken, !accessToken.isEmpty else {
      throw CanopyError.unreachable(
        url: url,
        reason: "The sign-in answer carried neither a session nor a next step."
      )
    }

    do {
      try await session.open(
        with: IssuedTokens(
          accessToken: accessToken,
          refreshToken: answer.refreshToken,
          idToken: nil,
          expiresIn: Double(answer.expiresIn),
          identity: answer.identity
        ),
        ifEndings: endings
      )
    } catch {
      try? await endLate(answer)

      throw error
    }

    return .signedIn(
      identity: answer.identity,
      mfaEnrollmentPending: answer.mfaEnrollmentPending == true ? answer.graceExpiresAt : nil,
      recoveryCodes: answer.recoveryCodes,
      deviceRemembered: answer.deviceRemembered
    )
  }

  /// End the session a late answer opened, with its own tokens. A step that opened no session
  /// sends nothing. Best effort: the late answer is refused either way.
  private func endLate(_ answer: IdentityLoginResponse) async throws {
    guard let accessToken = answer.accessToken, !answer.requiresMfaChallenge,
      answer.requiresMfaEnrollment != true, answer.requiresProfileCompletion != true
    else {
      return
    }

    try await logout(accessToken: accessToken, refreshToken: answer.refreshToken)
  }

  // MARK: - Email verification and password reset

  /// Verify the address with the token from the verification email's link. An address already
  /// verified is answered as verified again.
  public func verifyEmail(token: String) async throws {
    try await api.post("verify-email", IdentityVerifyEmail(token: token))
  }

  /// Verify the address with the six-digit code from the verification email.
  public func verifyEmailCode(email: String, code: String) async throws {
    try await api.post(
      "verify-email-code",
      IdentityVerifyEmailCode(
        publishableKey: configuration.publishableKey, email: email, code: code)
    )
  }

  /// Send the verification email again. Canopy answers the same whether or not one was sent.
  public func resendVerificationEmail(email: String, language: String? = nil) async throws {
    try await api.post(
      "resend-verification",
      IdentityResendVerification(
        publishableKey: configuration.publishableKey, email: email, language: language)
    )
  }

  /// What the verification link with `token` would do if it were followed now, without
  /// following it: `valid`, `verified`, `invalid`, `expired` or `replaced`. An `expired` or
  /// `replaced` link can ask for a new one with `resendVerificationLink`.
  public func checkEmailVerificationLink(token: String) async throws -> EmailVerificationLink {
    try await api.post(
      "verify-email/check", IdentityVerifyEmail(token: token), answer: EmailVerificationLink.self)
  }

  /// Email a new verification link in place of the expired or replaced one with `token`.
  public func resendVerificationLink(token: String, language: String? = nil) async throws {
    try await api.post(
      "verify-email/resend-link",
      IdentityResendVerificationLink(
        publishableKey: configuration.publishableKey, token: token, language: language)
    )
  }

  /// Email a password reset link. Canopy answers the same whether or not the address has an
  /// account.
  public func requestPasswordReset(email: String, language: String? = nil) async throws {
    try await api.post(
      "forgot-password",
      IdentityForgotPassword(
        publishableKey: configuration.publishableKey, email: email, language: language)
    )
  }

  /// Email a six-digit password reset code; finish with `resetPasswordWithCode`.
  public func requestPasswordResetCode(email: String, language: String? = nil) async throws {
    try await api.post(
      "forgot-password-code",
      IdentityForgotPassword(
        publishableKey: configuration.publishableKey, email: email, language: language)
    )
  }

  /// What the reset link with `token` would do if it were followed now, without following it:
  /// `valid`, `invalid`, `expired`, `used` or `replaced`. Every state but `valid` means asking
  /// for a new reset email.
  public func checkPasswordResetLink(token: String) async throws -> PasswordResetLink {
    try await api.post(
      "reset-password/check", IdentityResetPasswordCheck(token: token),
      answer: PasswordResetLink.self)
  }

  /// Set a new password with the token from the reset link. Nobody is signed in by it, and every
  /// session of the person ends at Canopy, so a session held here is refused at its next refresh.
  public func resetPassword(token: String, password: String) async throws {
    try await api.post("reset-password", IdentityResetPassword(token: token, password: password))
  }

  /// Set a new password with the code `requestPasswordResetCode` emailed, as `resetPassword`.
  public func resetPasswordWithCode(email: String, code: String, password: String) async throws {
    try await api.post(
      "reset-password-code",
      IdentityResetPasswordCode(
        publishableKey: configuration.publishableKey, email: email, code: code, password: password)
    )
  }

  // MARK: - The session

  /// A current access token for `Authorization: Bearer`, refreshed first when it is within 60
  /// seconds of expiring. `nil` when nobody is signed in, or the session has ended. A refresh
  /// that could not finish (no answer, a server fault, a rate limit) throws its error and keeps
  /// the session, so the next call tries again.
  public func getAccessToken() async throws -> String? {
    try await session.callAccessToken()
  }

  /// Trade the refresh token for new tokens now. Concurrent calls share one request. A refresh
  /// Canopy refuses ends the session and calls `onSessionEnd`; one that could not finish throws
  /// and keeps the session. With no refresh token kept, nothing is sent and the call throws
  /// `CanopyError.refused`.
  public func refresh() async throws {
    try await session.callRefresh()
  }

  /// The session now. Read it again when `changes()` yields. `identity` names the person while
  /// signed in.
  public func getSnapshot() async -> SessionSnapshot {
    await session.snapshot
  }

  /// Whether a session is held.
  public func isSignedIn() async -> Bool {
    await session.isSignedIn
  }

  /// The signed-in person, or `nil`.
  public func getIdentity() async -> DirectIdentity? {
    await session.identity
  }

  /// The current access token's claims, or `nil`. For display and gating only.
  public func getAccessTokenClaims() async -> AccessTokenClaims? {
    await session.accessClaims
  }

  /// Yields each time the session, a permission answer or the organizations change. Read what
  /// you render again when it does. The stream ends when it is dropped.
  public func changes() async -> AsyncStream<Void> {
    await session.changes()
  }

  // MARK: - Permissions and organizations

  /// Whether the signed-in person holds `permission`: at `nodeID` (walking its ancestors), or
  /// anywhere in the Environment without one. Answered and held as `CanopyClient`'s is: from the
  /// access token when it can say, else by the API, with every check asked within 8 milliseconds
  /// in one request. With nobody signed in the answer is `false`.
  public func checkPermission(_ permission: String, nodeID: String? = nil) async throws -> Bool {
    try await session.callCheckPermission(PermissionCheck(permission, nodeID: nodeID))
  }

  /// `checkPermission` for several checks at once, in one request, answered in their order.
  public func checkPermissions(_ checks: [PermissionCheck]) async throws -> [Bool] {
    try await session.callCheckPermissions(checks)
  }

  /// What is known about a check now, without asking for it: `loading` until an answer arrives.
  public func getPermissionState(_ permission: String, nodeID: String? = nil) async
    -> PermissionState
  {
    await session.permissionState(PermissionCheck(permission, nodeID: nodeID))
  }

  /// Every permission key the signed-in person holds anywhere in the Environment, held like a
  /// check. Empty when nobody is signed in.
  public func listPermissions() async throws -> [String] {
    try await session.callListPermissions()
  }

  /// The organizations the signed-in person belongs to, for an organization switcher; empty when
  /// nobody is signed in. Read once and held, until the token is refreshed, the organization
  /// changes or the person signs out. Switch with `switchOrganization(_:)`.
  public func listOrganizations() async throws -> [Organization] {
    try await session.callListOrganizations()
  }

  /// What is known about the person's organizations now, without asking: `loading` until
  /// `listOrganizations()` answers.
  public func getOrganizationsState() async -> OrganizationsState {
    await session.organizations.state
  }

  // MARK: - Invitations

  /// The invitation with `token`, from its email's link: what it grants, and how it may be
  /// accepted. While someone is signed in, their access token goes with it, so
  /// `signedInAsInvitee` says whether they are the invited person.
  public func getInvitation(token: String) async throws -> InvitationInfo {
    try await invitationCall("invite-info", InviteInfoRequest(token: token), InvitationInfo.self)
  }

  /// Accept the invitation with `token`. A new person (`intent` `activate`) gives their names,
  /// `profile` answers and `password`; a signed-in person proves it is theirs with the session.
  /// Accepting opens no session: the person signs in afterwards. `language` is the language the
  /// form is shown in.
  public func acceptInvitation(
    token: String,
    firstName: String? = nil,
    lastName: String? = nil,
    profile: [String: SignupAnswer]? = nil,
    password: String? = nil,
    language: String? = nil
  ) async throws -> AcceptedInvitation {
    try await invitationCall(
      "accept-invite",
      IdentityAcceptInvite(
        token: token,
        firstName: firstName,
        lastName: lastName,
        profile: profile?.json,
        password: password,
        language: language
      ),
      AcceptedInvitation.self
    )
  }

  private func invitationCall<T: Decodable & Sendable>(
    _ route: String, _ body: any Encodable & Sendable, _ answer: T.Type
  ) async throws -> T {
    try await session.receiveCall()

    var request = try api.request("POST", route, body: body)

    if await session.isSignedIn, let token = try await session.accessToken() {
      request.headers["Authorization"] = "Bearer \(token)"
    }

    let response = try await api.send(request)

    return try DirectAPI.data(answer, of: response, url: request.url)
  }

  // MARK: - Internals

  /// One call to the signed-in person's own routes, through the session.
  @discardableResult
  func own(
    _ method: String,
    _ route: String,
    query: [(String, String)] = [],
    body: (any Encodable & Sendable)? = nil,
    stepUp: Bool = false,
    ifMatch: String? = nil
  ) async throws -> HTTPResponse {
    var request = try api.request(method, route, query: query, body: body)

    if let ifMatch {
      request.headers["If-Match"] = ifMatch
    }

    return try await session.callAuthorized(request, stepUp: stepUp)
  }

  /// `own`, decoding the answer's `data`.
  func own<T: Decodable & Sendable>(
    _ method: String,
    _ route: String,
    body: (any Encodable & Sendable)? = nil,
    stepUp: Bool = false,
    ifMatch: String? = nil,
    answer: T.Type
  ) async throws -> T {
    let response = try await own(method, route, body: body, stepUp: stepUp, ifMatch: ifMatch)

    return try DirectAPI.data(answer, of: response, url: configuration.url(route))
  }

  /// `own`, decoding an unpaginated list's `items`.
  func ownItems<T: Decodable & Sendable>(_ route: String, _ item: T.Type) async throws -> [T] {
    let response = try await own("GET", route)

    return try HTTPReading.decode(
      ItemsEnvelope<T>.self, from: response, url: configuration.url(route)
    ).items
  }

  /// A route's path segment, percent-encoded so an id or a slug cannot change the route.
  static func segment(_ value: String) -> String {
    var allowed = CharacterSet.urlPathAllowed

    allowed.remove(charactersIn: "/?#")

    return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
  }
}
