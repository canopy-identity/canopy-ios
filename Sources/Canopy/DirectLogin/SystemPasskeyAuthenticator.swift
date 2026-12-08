import AuthenticationServices
import Foundation

/// The system's authenticator, through `ASAuthorizationController`. Every ceremony offers both
/// a passkey (`ASAuthorizationPlatformPublicKeyCredentialProvider`: one saved in iCloud
/// Keychain or a password manager, or one on a phone nearby) and a security key
/// (`ASAuthorizationSecurityKeyPublicKeyCredentialProvider`: over USB, NFC or Bluetooth), and
/// the system lets the person choose.
///
/// The app must list the relying party's domain under the Associated Domains entitlement as
/// `webcredentials:<domain>`, and the domain must serve the app in its
/// `apple-app-site-association` file; without both the system refuses every ceremony, which the
/// client reports as `passkey_failed`.
///
/// What each system version gives:
/// - Excluding the keys the person already has (`excludeCredentials`) when creating one needs
///   iOS 17.4 or macOS 14.4 for a passkey; earlier, a passkey is created without the list.
/// - Whether a key answered from this device or another (`authenticatorAttachment`) is read
///   from iOS 16.6 and macOS 13.5. Earlier, a passkey reports `platform` and a security key
///   `cross-platform`.
/// - A security key reports the ways it can be reached (`transports`) from iOS 17.5 and
///   macOS 14.5; a passkey reports `hybrid` and `internal`, or `hybrid` alone when it answered
///   from another device.
/// - Passkeys saved in iCloud Keychain, and signing in with a phone nearby, need iOS 16 or
///   macOS 13. On iOS 15 and macOS 12 a security key is the key the person can use.
/// - Cancelling the task closes the prompt and throws `CancellationError` from iOS 16 and
///   macOS 13; earlier the prompt stays open until the person closes it.
struct SystemPasskeyAuthenticator: PasskeyAuthenticator {
  /// The window the prompt is presented over; `nil` uses the app's key window.
  let presentationAnchor: (@MainActor @Sendable () -> ASPresentationAnchor)?

  func assert(_ request: PasskeyAssertionRequest) async throws -> PasskeyAssertion {
    try await assert(request, anchor: nil)
  }

  func register(_ request: PasskeyRegistrationRequest) async throws -> PasskeyRegistration {
    try await register(request, anchor: nil)
  }

  func assert(_ request: PasskeyAssertionRequest, anchor: PresentationAnchor?) async throws
    -> PasskeyAssertion
  {
    let result = try await PasskeyCeremony.run(anchor: anchor ?? presentationAnchor) {
      Self.requests(for: request)
    }

    guard case .assertion(let assertion) = result else {
      throw PasskeyRefusal.notSupported
    }

    return assertion
  }

  func register(_ request: PasskeyRegistrationRequest, anchor: PresentationAnchor?) async throws
    -> PasskeyRegistration
  {
    let result = try await PasskeyCeremony.run(anchor: anchor ?? presentationAnchor) {
      Self.requests(for: request)
    }

    guard case .registration(let registration) = result else {
      throw PasskeyRefusal.notSupported
    }

    return registration
  }

  /// The passkeys saved for the relying party, offered by the keyboard of the focused username
  /// field, through `performAutoFillAssistedRequests()`: iOS 16 and later only, and a passkey
  /// only, as the system offers no security key there. Elsewhere it throws
  /// `PasskeyRefusal.notSupported`.
  func assertFromAutoFill(_ request: PasskeyAssertionRequest, anchor: PresentationAnchor?)
    async throws -> PasskeyAssertion
  {
    #if os(iOS)
      guard #available(iOS 16.0, *) else {
        throw PasskeyRefusal.notSupported
      }

      let result = try await PasskeyCeremony.run(
        anchor: anchor ?? presentationAnchor, autoFill: true
      ) {
        [Self.platformRequest(for: request)]
      }

      guard case .assertion(let assertion) = result else {
        throw PasskeyRefusal.notSupported
      }

      return assertion
    #else
      throw PasskeyRefusal.notSupported
    #endif
  }

  // MARK: - Requests

  @MainActor
  private static func requests(for request: PasskeyAssertionRequest) -> [ASAuthorizationRequest] {
    let preference = ASAuthorizationPublicKeyCredentialUserVerificationPreference(
      rawValue: request.userVerification)
    let platform = platformRequest(for: request)
    let securityKey = ASAuthorizationSecurityKeyPublicKeyCredentialProvider(
      relyingPartyIdentifier: request.relyingPartyID
    ).createCredentialAssertionRequest(challenge: request.challenge)

    securityKey.userVerificationPreference = preference
    securityKey.allowedCredentials = request.allowCredentials.map {
      ASAuthorizationSecurityKeyPublicKeyCredentialDescriptor(
        credentialID: $0.id, transports: transports($0.transports))
    }

    return [platform, securityKey]
  }

  /// The passkey half of an assertion's requests.
  @MainActor
  private static func platformRequest(for request: PasskeyAssertionRequest)
    -> ASAuthorizationPlatformPublicKeyCredentialAssertionRequest
  {
    let platform = ASAuthorizationPlatformPublicKeyCredentialProvider(
      relyingPartyIdentifier: request.relyingPartyID
    ).createCredentialAssertionRequest(challenge: request.challenge)

    platform.userVerificationPreference =
      ASAuthorizationPublicKeyCredentialUserVerificationPreference(
        rawValue: request.userVerification)
    platform.allowedCredentials = request.allowCredentials.map {
      ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0.id)
    }

    return platform
  }

  @MainActor
  private static func requests(for request: PasskeyRegistrationRequest)
    -> [ASAuthorizationRequest]
  {
    let preference = ASAuthorizationPublicKeyCredentialUserVerificationPreference(
      rawValue: request.userVerification)
    let attestation = ASAuthorizationPublicKeyCredentialAttestationKind(
      rawValue: request.attestation)
    let platform = ASAuthorizationPlatformPublicKeyCredentialProvider(
      relyingPartyIdentifier: request.relyingPartyID
    ).createCredentialRegistrationRequest(
      challenge: request.challenge, name: request.userName, userID: request.userID)
    let securityKey = ASAuthorizationSecurityKeyPublicKeyCredentialProvider(
      relyingPartyIdentifier: request.relyingPartyID
    ).createCredentialRegistrationRequest(
      challenge: request.challenge,
      displayName: request.userDisplayName,
      name: request.userName,
      userID: request.userID
    )

    platform.displayName = request.userDisplayName
    platform.userVerificationPreference = preference
    platform.attestationPreference = attestation
    securityKey.userVerificationPreference = preference
    securityKey.attestationPreference = attestation
    securityKey.residentKeyPreference = ASAuthorizationPublicKeyCredentialResidentKeyPreference(
      rawValue: request.requireResidentKey ? "required" : request.residentKey)
    securityKey.credentialParameters = request.parameters.map {
      ASAuthorizationPublicKeyCredentialParameters(
        algorithm: ASCOSEAlgorithmIdentifier(rawValue: $0.algorithm))
    }
    securityKey.excludedCredentials = request.excludeCredentials.map {
      ASAuthorizationSecurityKeyPublicKeyCredentialDescriptor(
        credentialID: $0.id, transports: transports($0.transports))
    }

    if #available(iOS 17.4, macOS 14.4, *) {
      platform.excludedCredentials = request.excludeCredentials.map {
        ASAuthorizationPlatformPublicKeyCredentialDescriptor(credentialID: $0.id)
      }
    }

    return [platform, securityKey]
  }

  /// The ways a security key the options name can be reached: those it named that a security
  /// key uses, or every way when it named none of them.
  @MainActor
  private static func transports(_ names: [String]?)
    -> [ASAuthorizationSecurityKeyPublicKeyCredentialDescriptor.Transport]
  {
    let named = (names ?? []).compactMap { name in
      ASAuthorizationSecurityKeyPublicKeyCredentialDescriptor.Transport.allSupported.first {
        $0.rawValue == name
      }
    }

    return named.isEmpty
      ? ASAuthorizationSecurityKeyPublicKeyCredentialDescriptor.Transport.allSupported : named
  }
}

/// What a ceremony gave, read on the main actor into values that cross to the caller.
private enum CeremonyResult: Sendable {
  case assertion(PasskeyAssertion)
  case registration(PasskeyRegistration)
}

/// One run of `ASAuthorizationController`, kept alive until it ends: the controller holds its
/// delegate weakly.
@MainActor
private final class PasskeyCeremony: NSObject, ASAuthorizationControllerDelegate,
  ASAuthorizationControllerPresentationContextProviding
{
  private let anchor: ASPresentationAnchor
  private var controller: ASAuthorizationController?
  private var continuation: CheckedContinuation<CeremonyResult, any Error>?

  private init(anchor: ASPresentationAnchor) {
    self.anchor = anchor
  }

  /// Run the ceremony over `anchor`'s window; with `autoFill`, offered from the keyboard of the
  /// focused username field rather than as a prompt (iOS 16 and later).
  static func run(
    anchor: PresentationAnchor?,
    autoFill: Bool = false,
    requests: @MainActor @Sendable () -> [ASAuthorizationRequest]
  ) async throws -> CeremonyResult {
    try Task.checkCancellation()

    let ceremony = PasskeyCeremony(anchor: anchor?() ?? DefaultPresentationAnchor.keyWindow())

    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        ceremony.start(requests(), autoFill: autoFill, continuation: continuation)
      }
    } onCancel: {
      Task { @MainActor in ceremony.cancel() }
    }
  }

  private func start(
    _ requests: [ASAuthorizationRequest], autoFill: Bool,
    continuation: CheckedContinuation<CeremonyResult, any Error>
  ) {
    let controller = ASAuthorizationController(authorizationRequests: requests)

    self.continuation = continuation
    self.controller = controller
    controller.delegate = self
    controller.presentationContextProvider = self

    #if os(iOS)
      if autoFill, #available(iOS 16.0, *) {
        controller.performAutoFillAssistedRequests()

        return
      }
    #endif

    controller.performRequests()
  }

  private func cancel() {
    if #available(iOS 16.0, macOS 13.0, *) {
      controller?.cancel()
      finish(.failure(CancellationError()))
    }
  }

  private func finish(_ result: Result<CeremonyResult, any Error>) {
    continuation?.resume(with: result)
    continuation = nil
    controller = nil
  }

  func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
    anchor
  }

  func authorizationController(
    controller: ASAuthorizationController,
    didCompleteWithAuthorization authorization: ASAuthorization
  ) {
    finish(Self.read(authorization.credential))
  }

  func authorizationController(
    controller: ASAuthorizationController, didCompleteWithError error: any Error
  ) {
    let code = (error as? ASAuthorizationError)?.code

    finish(.failure(code == .canceled ? PasskeyRefusal.cancelled : PasskeyRefusal.notSupported))
  }

  private static func read(_ credential: any ASAuthorizationCredential) -> Result<
    CeremonyResult, any Error
  > {
    switch credential {
    case let assertion as ASAuthorizationPlatformPublicKeyCredentialAssertion:
      return .success(
        .assertion(
          PasskeyAssertion(
            credentialID: assertion.credentialID,
            clientDataJSON: assertion.rawClientDataJSON,
            authenticatorData: assertion.rawAuthenticatorData,
            signature: assertion.signature,
            userHandle: assertion.userID.isEmpty ? nil : assertion.userID,
            attachment: platformAttachment(of: assertion)
          )))
    case let assertion as ASAuthorizationSecurityKeyPublicKeyCredentialAssertion:
      return .success(
        .assertion(
          PasskeyAssertion(
            credentialID: assertion.credentialID,
            clientDataJSON: assertion.rawClientDataJSON,
            authenticatorData: assertion.rawAuthenticatorData,
            signature: assertion.signature,
            userHandle: assertion.userID.isEmpty ? nil : assertion.userID,
            attachment: "cross-platform"
          )))
    case let registration as ASAuthorizationPlatformPublicKeyCredentialRegistration:
      guard let attestationObject = registration.rawAttestationObject else {
        return .failure(PasskeyRefusal.notSupported)
      }

      let attachment = platformAttachment(of: registration)

      return .success(
        .registration(
          PasskeyRegistration(
            credentialID: registration.credentialID,
            clientDataJSON: registration.rawClientDataJSON,
            attestationObject: attestationObject,
            transports: attachment == "platform" ? ["hybrid", "internal"] : ["hybrid"],
            attachment: attachment
          )))
    case let registration as ASAuthorizationSecurityKeyPublicKeyCredentialRegistration:
      guard let attestationObject = registration.rawAttestationObject else {
        return .failure(PasskeyRefusal.notSupported)
      }

      return .success(
        .registration(
          PasskeyRegistration(
            credentialID: registration.credentialID,
            clientDataJSON: registration.rawClientDataJSON,
            attestationObject: attestationObject,
            transports: securityKeyTransports(of: registration),
            attachment: "cross-platform"
          )))
    default:
      return .failure(PasskeyRefusal.notSupported)
    }
  }

  private static func platformAttachment(
    of assertion: ASAuthorizationPlatformPublicKeyCredentialAssertion
  ) -> String {
    if #available(iOS 16.6, macOS 13.5, *) {
      return assertion.attachment == .crossPlatform ? "cross-platform" : "platform"
    }

    return "platform"
  }

  private static func platformAttachment(
    of registration: ASAuthorizationPlatformPublicKeyCredentialRegistration
  ) -> String {
    if #available(iOS 16.6, macOS 13.5, *) {
      return registration.attachment == .crossPlatform ? "cross-platform" : "platform"
    }

    return "platform"
  }

  private static func securityKeyTransports(
    of registration: ASAuthorizationSecurityKeyPublicKeyCredentialRegistration
  ) -> [String]? {
    if #available(iOS 17.5, macOS 14.5, *) {
      return registration.transports.map(\.rawValue).sorted()
    }

    return nil
  }
}
