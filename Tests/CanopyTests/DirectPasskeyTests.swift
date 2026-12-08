import AuthenticationServices
import Foundation
import Testing

@testable import Canopy

/// The passkey calls the conformance cases do not reach: adding a key to the signed-in person's
/// account and proving them again with one, and how a refused ceremony and a refused sign-up
/// read.
@Suite("Direct API passkeys")
struct DirectPasskeyTests {
  static let base = "https://auth.example.test/v1/identity/auth/"

  @Test("a security key is added with the step-up proof, its bytes encoded as base64url")
  func addsSecurityKey() async throws {
    let world = try await World.signedIn()

    await world.stepUp()
    await world.transport.script(
      Self.path("mfa/webauthn/enroll/options"), Fixture.json(200, .object(["data": Self.creation]))
    )
    await world.transport.script(
      Self.path("mfa/webauthn/enroll/verify"), Fixture.json(200, .object(["data": Self.enrolled])))

    let enrolled = try await world.client.addSecurityKey(label: "YubiKey")
    let options = try #require(
      await world.transport.requests(to: Self.path("mfa/webauthn/enroll/options")).first)
    let verify = try #require(
      await world.transport.requests(to: Self.path("mfa/webauthn/enroll/verify")).first)
    let handed = try #require(await world.passkeys.registrations.first)

    #expect(options.headers["Authorization"] == "Bearer \(Fixture.accessToken("a1"))")
    #expect(options.headers["x-mfa-step-up-token"] == "step-up-1")
    #expect(Self.body(options) == .object(["use": .string("second_factor")]))
    #expect(handed.challenge == Data([0xfb, 0xff, 0xfe]))
    #expect(handed.userID == Data("person-1".utf8))
    #expect(handed.relyingPartyID == "app.example.test")
    #expect(
      Self.body(verify)
        == .object([
          "enrollment_token": .string("enrollment-2"),
          "response": .object([
            "id": .string("-_8"),
            "rawId": .string("-_8"),
            "response": .object([
              "clientDataJSON": .string("AQI"),
              "attestationObject": .string("AwQ"),
              "transports": .array([.string("usb")]),
            ]),
            "authenticatorAttachment": .string("cross-platform"),
            "clientExtensionResults": .object([]),
            "type": .string("public-key"),
          ]),
          "label": .string("YubiKey"),
        ]))
    #expect(enrolled.factor.id == "factor-1")
    #expect(enrolled.recoveryCodes == nil)
  }

  @Test("a passkey to sign in with is asked for as such")
  func addsSignInPasskey() async throws {
    let world = try await World.signedIn()

    await world.transport.script(
      Self.path("mfa/webauthn/enroll/options"), Fixture.json(200, .object(["data": Self.creation]))
    )
    await world.transport.script(
      Self.path("mfa/webauthn/enroll/verify"), Fixture.json(200, .object(["data": Self.enrolled])))

    _ = try await world.client.addSignInPasskey(label: "iPhone")

    let options = try #require(
      await world.transport.requests(to: Self.path("mfa/webauthn/enroll/options")).first)

    #expect(Self.body(options) == .object(["use": .string("sign_in")]))
  }

  @Test("a passkey proves the person again, and the proof goes with the next calls that ask")
  func stepsUpWithPasskey() async throws {
    let world = try await World.signedIn()

    await world.transport.script(
      Self.path("mfa/step-up/webauthn/options"),
      Fixture.json(
        200,
        .object([
          "data": .object([
            "transit_token": .string("transit-1"),
            "options": .object([
              "rpId": .string("app.example.test"),
              "challenge": .string("AAEC"),
              "allowCredentials": .array([
                .object(["id": .string("-_8"), "type": .string("public-key")])
              ]),
              "timeout": .number(300_000),
              "userVerification": .string("preferred"),
            ]),
          ])
        ])))
    await world.transport.script(
      Self.path("mfa/step-up/webauthn/verify"),
      Fixture.json(
        200,
        .object([
          "data": .object([
            "step_up_token": .string("step-up-2"),
            "expires_at": .string("2027-01-15T08:05:00.000Z"),
          ])
        ])))

    let held = try await world.client.stepUpWithPasskey()
    let handed = try #require(await world.passkeys.assertions.first)
    let verify = try #require(
      await world.transport.requests(to: Self.path("mfa/step-up/webauthn/verify")).first)

    #expect(held.expiresAt == "2027-01-15T08:05:00.000Z")
    #expect(await world.client.hasStepUp())
    #expect(handed.challenge == Data([0, 1, 2]))
    #expect(handed.allowCredentials.map(\.id) == [Data([0xfb, 0xff])])
    #expect(Self.body(verify)?["transit_token"] == .string("transit-1"))
    #expect(
      Self.body(verify)?["response"]?["response"]
        == .object([
          "clientDataJSON": .string("AQI"),
          "authenticatorData": .string("BQY"),
          "signature": .string("Bwg"),
          "userHandle": .string("cGVyc29uLTE"),
        ]))
  }

  @Test(
    "a refused ceremony sends nothing more and names how it was refused",
    arguments: [
      (PasskeyRefusal.cancelled, "passkey_cancelled"),
      (PasskeyRefusal.noCredential, "passkey_cancelled"),
      (PasskeyRefusal.notSupported, "passkey_failed"),
    ])
  func refusedCeremony(_ refusal: PasskeyRefusal, _ code: String) async throws {
    let world = try await World.signedIn()

    await world.passkeys.refuse(refusal)
    await world.transport.script(
      Self.path("mfa/webauthn/enroll/options"), Fixture.json(200, .object(["data": Self.creation]))
    )

    await #expect {
      _ = try await world.client.addSecurityKey(label: "YubiKey")
    } throws: { error in
      (error as? CanopyError)?.code == code && (error as? CanopyError)?.status == nil
    }
    #expect(await world.transport.requests(to: Self.path("mfa/webauthn/enroll/verify")).isEmpty)
    #expect(await world.client.isSignedIn())
  }

  @Test("a refused sign-up names each field it refused")
  func signupFieldProblems() async throws {
    let world = World()

    await world.transport.script(
      Self.path("register"),
      Fixture.json(
        400,
        .object([
          "error": .object([
            "statusCode": .number(400),
            "code": .string("auth.signup_fields_invalid"),
            "message": .string("Some sign-up answers were refused."),
            "timestamp": .string("2027-01-15T08:00:00.000Z"),
            "path": .string("/v1/identity/auth/register"),
            "method": .string("POST"),
            "correlation_id": .null,
            "data": .object([
              "fields": .array([
                .object([
                  "key": .string("company_size"), "code": .string("required"),
                  "message": .string("Answer this field."),
                ]),
                .object([
                  "key": .string("team"), "code": .string("too_long"),
                  "max_length": .number(20), "message": .string("Too long."),
                ]),
              ])
            ]),
          ])
        ])))

    let error = await #expect(throws: CanopyError.self) {
      _ = try await world.client.signUp(email: "ada@example.test", password: "secret")
    }

    #expect(error?.code == "auth.signup_fields_invalid")
    #expect(error?.signupFieldProblems.map(\.key) == ["company_size", "team"])
    #expect(error?.signupFieldProblems.map(\.code) == [.required, .tooLong])
    #expect(error?.signupFieldProblems.last?.maxLength == 20)
    #expect(CanopyError.notSignedIn.signupFieldProblems.isEmpty)
  }

  // MARK: - Fixtures

  static func path(_ route: String) -> String {
    "/v1/identity/auth/\(route)"
  }

  static func body(_ request: HTTPRequest) -> JSON? {
    request.body.flatMap { try? JSONReader.parse($0) }
  }

  /// Creation options whose challenge and user id need base64url's own characters and no
  /// padding.
  static let creation: JSON = .object([
    "enrollment_token": .string("enrollment-2"),
    "options": .object([
      "challenge": .string("-__-"),
      "rp": .object(["name": .string("Example"), "id": .string("app.example.test")]),
      "user": .object([
        "id": .string("cGVyc29uLTE"), "name": .string("ada@example.test"),
        "displayName": .string("Ada Lovelace"),
      ]),
      "pubKeyCredParams": .array([.object(["alg": .number(-7), "type": .string("public-key")])]),
      "timeout": .number(300_000),
      "attestation": .string("none"),
      "excludeCredentials": .array([]),
      "authenticatorSelection": .object([
        "userVerification": .string("preferred"), "residentKey": .string("preferred"),
        "requireResidentKey": .bool(false),
      ]),
      "extensions": .object(["credProps": .bool(true)]),
      "hints": .array([]),
    ]),
  ])

  static let enrolled: JSON = .object([
    "factor": .object([
      "id": .string("factor-1"), "type": .string("webauthn"), "label": .string("YubiKey"),
      "enrolled_at": .string("2027-01-15T08:00:00.000Z"), "last_used_at": .null,
      "webauthn_rp_id": .string("app.example.test"), "second_factor": .bool(true),
    ]),
    "recovery_codes": .null,
    "recovery_codes_generation": .null,
  ])
}

extension DirectPasskeyTests {
  /// The answers to a passkey sign-in: its options, then the session.
  private static func scriptPasskeySignIn(_ world: World) async {
    await world.transport.script(
      path("login/passkey/options"),
      Fixture.json(
        200,
        .object([
          "data": .object([
            "passkey_token": .string("passkey-1"),
            "options": .object([
              "rpId": .string("app.example.test"),
              "challenge": .string("AAEC"),
              "allowCredentials": .array([]),
              "timeout": .number(300_000),
              "userVerification": .string("required"),
            ]),
          ])
        ])))
    await world.transport.script(
      path("login/passkey/verify"),
      Fixture.json(
        200,
        .object([
          "data": .object([
            "requires_mfa_challenge": .bool(false),
            "expires_in": .number(900),
            "identity": .object([
              "id": .string("person-1"), "email": .string("ada@example.test"),
              "first_name": .string("Ada"), "last_name": .string("Lovelace"),
            ]),
            "access_token": .string(Fixture.accessToken("a1")),
            "token_type": .string("Bearer"),
            "refresh_token": .string("refresh-1"),
          ])
        ])))
  }

  @Test("a passkey picked from the keyboard signs in through the AutoFill request")
  func signsInFromAutoFill() async throws {
    let world = World()

    await Self.scriptPasskeySignIn(world)

    let step = try await world.client.signInWithPasskeyFromAutoFill(
      organization: nil, anchor: nil)
    let verify = try #require(
      await world.transport.requests(to: Self.path("login/passkey/verify")).first)

    guard case .signedIn(let identity, _, _, _) = step else {
      Issue.record("expected a sign-in, got \(step)")

      return
    }

    #expect(identity.email == "ada@example.test")
    #expect(await world.passkeys.autoFills.map(\.challenge) == [Data([0, 1, 2])])
    #expect(await world.passkeys.assertions.isEmpty)
    #expect(Self.body(verify)?["passkey_token"] == .string("passkey-1"))
  }

  @Test("the window a call names is the one its prompt is presented over")
  func anchorReachesPrompt() async throws {
    let world = World()
    let anchor: PresentationAnchor = { ASPresentationAnchor() }

    await Self.scriptPasskeySignIn(world)
    _ = try await world.client.signInWithPasskey(organization: nil, anchor: anchor)
    await Self.scriptPasskeySignIn(world)
    _ = try await world.client.signInWithPasskey()

    #expect(await world.passkeys.anchored == [true, false])
  }
}

/// A client signed in over the stand-ins.
private struct World {
  let transport = ScriptedTransport()
  let passkeys = RecordingPasskeys()
  let client: CanopyDirectClient

  init() {
    client = CanopyDirectClient(
      configuration: DirectConfiguration(
        baseURL: URL(string: "https://auth.example.test") ?? URL(fileURLWithPath: "/"),
        publishableKey: "pk_test"
      ),
      store: InMemoryTokenStore(),
      pendingStore: InMemoryTokenStore(),
      deviceStore: InMemoryTokenStore(),
      transport: transport,
      authenticator: ScriptedSheet(),
      passkeys: passkeys,
      clock: SessionClock(now: { Fixture.start }, batchWindow: {}),
      random: .system,
      onSessionEnd: nil
    )
  }

  static func signedIn() async throws -> World {
    let world = World()

    await world.transport.script(
      DirectPasskeyTests.path("login"),
      Fixture.json(
        200,
        .object([
          "data": .object([
            "requires_mfa_challenge": .bool(false),
            "expires_in": .number(900),
            "identity": .object([
              "id": .string("person-1"), "email": .string("ada@example.test"),
              "first_name": .string("Ada"), "last_name": .string("Lovelace"),
            ]),
            "access_token": .string(Fixture.accessToken("a1")),
            "token_type": .string("Bearer"),
            "refresh_token": .string("refresh-1"),
          ])
        ])))
    _ = try await world.client.signInWithPassword(email: "ada@example.test", password: "secret")

    return world
  }

  /// Hold a step-up proof, as a password proves the person again.
  func stepUp() async {
    await transport.script(
      DirectPasskeyTests.path("mfa/step-up"),
      Fixture.json(
        200,
        .object([
          "data": .object([
            "step_up_token": .string("step-up-1"),
            "expires_at": .string("2030-01-01T00:00:00.000Z"),
          ])
        ])))
    _ = try? await client.stepUpWithPassword("secret")
  }
}

/// An authenticator that records what it was handed and gives back fixed bytes, or refuses.
private actor RecordingPasskeys: PasskeyAuthenticator {
  private(set) var assertions: [PasskeyAssertionRequest] = []
  private(set) var registrations: [PasskeyRegistrationRequest] = []
  /// The assertions asked for from the keyboard's AutoFill.
  private(set) var autoFills: [PasskeyAssertionRequest] = []
  /// Whether each assertion asked for named a window.
  private(set) var anchored: [Bool] = []
  private var refusal: PasskeyRefusal?

  func refuse(_ refusal: PasskeyRefusal) {
    self.refusal = refusal
  }

  func assert(_ request: PasskeyAssertionRequest) async throws -> PasskeyAssertion {
    assertions.append(request)

    return try answer()
  }

  private func answer() throws -> PasskeyAssertion {
    if let refusal {
      throw refusal
    }

    return PasskeyAssertion(
      credentialID: Data([0xfb, 0xff]),
      clientDataJSON: Data([1, 2]),
      authenticatorData: Data([5, 6]),
      signature: Data([7, 8]),
      userHandle: Data("person-1".utf8),
      attachment: "platform"
    )
  }

  func assert(_ request: PasskeyAssertionRequest, anchor: PresentationAnchor?) async throws
    -> PasskeyAssertion
  {
    anchored.append(anchor != nil)

    return try await assert(request)
  }

  func assertFromAutoFill(_ request: PasskeyAssertionRequest, anchor: PresentationAnchor?)
    async throws -> PasskeyAssertion
  {
    autoFills.append(request)

    return try answer()
  }

  func register(_ request: PasskeyRegistrationRequest) async throws -> PasskeyRegistration {
    registrations.append(request)

    if let refusal {
      throw refusal
    }

    return PasskeyRegistration(
      credentialID: Data([0xfb, 0xff]),
      clientDataJSON: Data([1, 2]),
      attestationObject: Data([3, 4]),
      transports: ["usb"],
      attachment: "cross-platform"
    )
  }
}
