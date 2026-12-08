import Foundation

/// The platform's authenticator, as the client asks it for a passkey or a security key: a
/// WebAuthn ceremony between the request that answers the options and the request that sends
/// the credential back. The system's is `SystemPasskeyAuthenticator`; a test stands in its own.
///
/// Binary values cross this boundary as bytes: the client decodes the options' base64url text
/// before it hands them over, and encodes what comes back. A refusal throws `PasskeyRefusal`.
protocol PasskeyAuthenticator: Sendable {
  /// Prove a key the person holds (`navigator.credentials.get`).
  func assert(_ request: PasskeyAssertionRequest) async throws -> PasskeyAssertion

  /// Create a key (`navigator.credentials.create`).
  func register(_ request: PasskeyRegistrationRequest) async throws -> PasskeyRegistration

  /// `assert(_:)`, the prompt presented over `anchor`'s window when one is given.
  func assert(_ request: PasskeyAssertionRequest, anchor: PresentationAnchor?) async throws
    -> PasskeyAssertion

  /// `register(_:)`, the prompt presented over `anchor`'s window when one is given.
  func register(_ request: PasskeyRegistrationRequest, anchor: PresentationAnchor?) async throws
    -> PasskeyRegistration

  /// Offer the person's passkeys from the keyboard of a focused field that takes a username
  /// (`navigator.credentials.get` with `mediation: "conditional"`): waits until one is picked,
  /// and ends with `CancellationError` when the task is cancelled. Throws
  /// `PasskeyRefusal.notSupported` where the platform cannot offer them so.
  func assertFromAutoFill(_ request: PasskeyAssertionRequest, anchor: PresentationAnchor?)
    async throws -> PasskeyAssertion
}

extension PasskeyAuthenticator {
  /// An authenticator that is not presented over a window (a test's) ignores the anchor.
  func assert(_ request: PasskeyAssertionRequest, anchor: PresentationAnchor?) async throws
    -> PasskeyAssertion
  {
    try await assert(request)
  }

  func register(_ request: PasskeyRegistrationRequest, anchor: PresentationAnchor?) async throws
    -> PasskeyRegistration
  {
    try await register(request)
  }

  /// An authenticator that offers nothing from the keyboard.
  func assertFromAutoFill(_ request: PasskeyAssertionRequest, anchor: PresentationAnchor?)
    async throws -> PasskeyAssertion
  {
    throw PasskeyRefusal.notSupported
  }
}

/// How the platform's authenticator refused a ceremony.
enum PasskeyRefusal: Error, Sendable, Equatable {
  /// The person dismissed the prompt.
  case cancelled
  /// No key on the device answers the options.
  case noCredential
  /// The platform cannot run the ceremony.
  case notSupported

  /// The error the call fails with: nothing was sent after the refusal.
  var error: CanopyError {
    switch self {
    case .cancelled:
      return .clientRefusal("passkey_cancelled", "The passkey prompt was dismissed.")
    case .noCredential:
      return .clientRefusal(
        "passkey_cancelled", "No passkey or security key on this device answers.")
    case .notSupported:
      return .clientRefusal("passkey_failed", "This device cannot use a passkey here.")
    }
  }
}

/// A credential the options name, its id as bytes.
struct PasskeyCredentialDescriptor: Sendable, Equatable {
  let id: Data
  let type: String
  let transports: [String]?
}

/// What an assertion is asked with: the request options, every binary value as bytes. `hints`
/// is not handed over: not every platform takes it.
struct PasskeyAssertionRequest: Sendable, Equatable {
  let relyingPartyID: String
  let challenge: Data
  let allowCredentials: [PasskeyCredentialDescriptor]
  let timeout: Int
  let userVerification: String
  let extensions: [String: JSONValue]?
}

/// What a registration is asked with: the creation options, every binary value as bytes, and
/// `hints` left out.
struct PasskeyRegistrationRequest: Sendable, Equatable {
  struct Parameter: Sendable, Equatable {
    let algorithm: Int
    let type: String
  }

  let relyingPartyID: String
  let relyingPartyName: String
  let userID: Data
  let userName: String
  let userDisplayName: String
  let challenge: Data
  let parameters: [Parameter]
  let timeout: Int
  let attestation: String
  let excludeCredentials: [PasskeyCredentialDescriptor]
  let userVerification: String
  let residentKey: String
  let requireResidentKey: Bool
  let credProps: Bool
}

/// The assertion the authenticator gave.
struct PasskeyAssertion: Sendable, Equatable {
  let credentialID: Data
  let clientDataJSON: Data
  let authenticatorData: Data
  let signature: Data
  let userHandle: Data?
  /// `platform` or `cross-platform`.
  let attachment: String?
}

/// The registration the authenticator gave.
struct PasskeyRegistration: Sendable, Equatable {
  let credentialID: Data
  let clientDataJSON: Data
  let attestationObject: Data
  let transports: [String]?
  /// `platform` or `cross-platform`.
  let attachment: String?
}

// MARK: - Between the API's JSON and the authenticator's bytes

enum PasskeyCodec {
  /// The request options as the authenticator takes them. A binary value that is not base64url
  /// makes the answer unreadable.
  static func assertionRequest(
    relyingPartyID: String,
    challenge: String,
    allowCredentials: [WebAuthnCredentialDescriptor],
    timeout: Int,
    userVerification: String,
    extensions: [String: JSONValue]?,
    from url: URL
  ) throws -> PasskeyAssertionRequest {
    PasskeyAssertionRequest(
      relyingPartyID: relyingPartyID,
      challenge: try bytes(challenge, "challenge", url),
      allowCredentials: try allowCredentials.map { try descriptor($0, url) },
      timeout: timeout,
      userVerification: userVerification,
      extensions: extensions
    )
  }

  static func assertionRequest(_ options: WebAuthnRequestOptions, from url: URL) throws
    -> PasskeyAssertionRequest
  {
    try assertionRequest(
      relyingPartyID: options.rpId,
      challenge: options.challenge,
      allowCredentials: options.allowCredentials,
      timeout: options.timeout,
      userVerification: options.userVerification.rawValue,
      extensions: options.extensions,
      from: url
    )
  }

  static func registrationRequest(_ options: WebAuthnCreationOptions, from url: URL) throws
    -> PasskeyRegistrationRequest
  {
    PasskeyRegistrationRequest(
      relyingPartyID: options.rp.id,
      relyingPartyName: options.rp.name,
      userID: try bytes(options.user.id, "user.id", url),
      userName: options.user.name,
      userDisplayName: options.user.displayName,
      challenge: try bytes(options.challenge, "challenge", url),
      parameters: options.pubKeyCredParams.map {
        PasskeyRegistrationRequest.Parameter(algorithm: $0.alg, type: $0.type.rawValue)
      },
      timeout: options.timeout,
      attestation: options.attestation.rawValue,
      excludeCredentials: try options.excludeCredentials.map { try descriptor($0, url) },
      userVerification: options.authenticatorSelection.userVerification.rawValue,
      residentKey: options.authenticatorSelection.residentKey.rawValue,
      requireResidentKey: options.authenticatorSelection.requireResidentKey,
      credProps: options.extensions.credProps
    )
  }

  /// The assertion as the API takes it: the credential's `toJSON()` shape, binary values as
  /// base64url text. The platform reports no extension results.
  static func credential(_ assertion: PasskeyAssertion) -> WebAuthnAssertionCredential {
    let id = Base64URL.encode(assertion.credentialID)

    return WebAuthnAssertionCredential(
      id: id,
      rawId: id,
      response: WebAuthnAssertionResponse(
        clientDataJSON: Base64URL.encode(assertion.clientDataJSON),
        authenticatorData: Base64URL.encode(assertion.authenticatorData),
        signature: Base64URL.encode(assertion.signature),
        userHandle: assertion.userHandle.map(Base64URL.encode)
      ),
      authenticatorAttachment: assertion.attachment.map {
        WebAuthnAssertionCredential.AuthenticatorAttachment(rawValue: $0)
      },
      clientExtensionResults: [:],
      type: .publicKey
    )
  }

  /// The registration as the API takes it, as `credential(_:)` does an assertion.
  static func credential(_ registration: PasskeyRegistration) -> WebAuthnAttestationCredential {
    let id = Base64URL.encode(registration.credentialID)

    return WebAuthnAttestationCredential(
      id: id,
      rawId: id,
      response: WebAuthnAttestationResponse(
        clientDataJSON: Base64URL.encode(registration.clientDataJSON),
        attestationObject: Base64URL.encode(registration.attestationObject),
        authenticatorData: nil,
        transports: registration.transports?.map {
          WebAuthnAttestationResponse.Transport(rawValue: $0)
        },
        publicKeyAlgorithm: nil,
        publicKey: nil
      ),
      authenticatorAttachment: registration.attachment.map {
        WebAuthnAttestationCredential.AuthenticatorAttachment(rawValue: $0)
      },
      clientExtensionResults: [:],
      type: .publicKey
    )
  }

  private static func descriptor(_ descriptor: WebAuthnCredentialDescriptor, _ url: URL) throws
    -> PasskeyCredentialDescriptor
  {
    PasskeyCredentialDescriptor(
      id: try bytes(descriptor.id, "credential id", url),
      type: descriptor.type.rawValue,
      transports: descriptor.transports?.map(\.rawValue)
    )
  }

  private static func bytes(_ text: String, _ name: String, _ url: URL) throws -> Data {
    guard let data = Base64URL.decode(text) else {
      throw CanopyError.unreachable(
        url: url, reason: "The response could not be read: its \(name) is not base64url.")
    }

    return data
  }
}
