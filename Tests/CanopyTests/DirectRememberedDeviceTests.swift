import Foundation
import Testing

@testable import Canopy

/// The remembered device on the sign-ins the conformance cases do not reach yet: a passkey
/// sign-in and a single sign-on return send the kept token too, a sign-in with an SSO recovery
/// code never does, and only revoking every remembered device forgets it.
@Suite("Direct API remembered device")
struct DirectRememberedDeviceTests {
  @Test("a passkey sign-in sends the kept token")
  func passkeySendsToken() async throws {
    let world = DeviceWorld()

    await world.remember("device-1")
    await world.transport.script(
      DeviceWorld.path("login/passkey/options"),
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
    await world.transport.script(DeviceWorld.path("login/passkey/verify"), DeviceWorld.signedIn())

    _ = try await world.client.signInWithPasskey()

    let verify = try #require(
      await world.transport.requests(to: DeviceWorld.path("login/passkey/verify")).first)
    let options = try #require(
      await world.transport.requests(to: DeviceWorld.path("login/passkey/options")).first)

    #expect(DeviceWorld.body(verify)?["trusted_device_token"] == .string("device-1"))
    #expect(DeviceWorld.body(options)?["trusted_device_token"] == nil)
  }

  @Test("a single sign-on return sends the kept token, and an answer carrying one replaces it")
  func ssoReturnSendsToken() async throws {
    let world = DeviceWorld()

    await world.remember("device-1")

    let start = try await world.client.ssoSignInURL(
      connectionID: "connection-1", type: .saml,
      returnURL: URL(string: "com.example.app:/sso") ?? URL(fileURLWithPath: "/"))
    let state = try #require(
      URLComponents(url: start, resolvingAgainstBaseURL: false)?.queryItems?
        .first { $0.name == "state" }?.value)

    await world.transport.script(
      DeviceWorld.path("sso/authenticate"),
      DeviceWorld.signedIn(device: "device-2", expiresAt: "2030-01-01T00:00:00.000Z"))

    let result = try await world.client.start(
      url: URL(string: "com.example.app:/sso?state=\(state)&sso_token=sso-1"))
    let authenticate = try #require(
      await world.transport.requests(to: DeviceWorld.path("sso/authenticate")).first)

    #expect(DeviceWorld.body(authenticate)?["trusted_device_token"] == .string("device-1"))
    #expect(await world.client.isSignedIn())
    #expect(await world.client.device.token() == "device-2")

    if case .step(.signedIn) = result {
    } else {
      Issue.record("the return did not sign in: \(result)")
    }
  }

  @Test("a sign-in with an SSO recovery code never sends the kept token")
  func ssoRecoveryDoesNotSend() async throws {
    let world = DeviceWorld()

    await world.remember("device-1")
    await world.transport.script(DeviceWorld.path("login/sso-recovery"), DeviceWorld.signedIn())

    _ = try await world.client.signInWithSsoRecoveryCode(email: "ada@example.test", code: "code")

    let request = try #require(
      await world.transport.requests(to: DeviceWorld.path("login/sso-recovery")).first)

    #expect(DeviceWorld.body(request)?["trusted_device_token"] == nil)
    #expect(await world.client.device.token() == "device-1")
  }

  @Test("revoking one device, or a refused revoke of all, forgets nothing")
  func onlyAcceptedRevokeAllForgets() async throws {
    let world = DeviceWorld()

    await world.transport.script(DeviceWorld.path("login"), DeviceWorld.signedIn())
    _ = try await world.client.signInWithPassword(email: "ada@example.test", password: "secret")
    await world.remember("device-1")

    await world.transport.script(
      DeviceWorld.path("mfa/trusted-devices/device-row-1"), HTTPResponse(status: 204))
    try await world.client.revokeTrustedDevice(id: "device-row-1")

    #expect(await world.client.device.token() == "device-1")

    await world.transport.script(
      DeviceWorld.path("mfa/trusted-devices"),
      Fixture.json(
        429, .object(["error": .object(["code": .string("request.rate_limited")])])))
    await #expect(throws: CanopyError.self) { try await world.client.revokeAllTrustedDevices() }

    #expect(await world.client.device.token() == "device-1")

    await world.transport.script(
      DeviceWorld.path("mfa/trusted-devices"), HTTPResponse(status: 204))
    try await world.client.revokeAllTrustedDevices()

    #expect(await world.client.device.token() == nil)
    #expect(await world.client.isSignedIn())
  }

  @Test("a token whose expiry the clock has reached is forgotten and not sent")
  func expiredTokenIsForgotten() async throws {
    let world = DeviceWorld()

    await world.client.device.keep(token: "device-1", expiresAt: "2020-01-01T00:00:00Z")

    #expect(await world.client.device.token() == nil)
    #expect(world.deviceStore.box.current == nil)
  }
}

/// A client over the stand-ins, with its device store in view.
private struct DeviceWorld {
  let transport = ScriptedTransport()
  let deviceStore = SharedTokenStore()
  let client: CanopyDirectClient

  init() {
    client = CanopyDirectClient(
      configuration: DirectConfiguration(
        baseURL: URL(string: "https://auth.example.test") ?? URL(fileURLWithPath: "/"),
        publishableKey: "pk_test"
      ),
      store: InMemoryTokenStore(),
      pendingStore: InMemoryTokenStore(),
      deviceStore: deviceStore,
      transport: transport,
      authenticator: ScriptedSheet(),
      passkeys: FixedPasskey(),
      clock: SessionClock(now: { Fixture.start }, batchWindow: {}),
      random: .system,
      onSessionEnd: nil
    )
  }

  /// Keep a remembered device that runs past the test's clock.
  func remember(_ token: String) async {
    await client.device.keep(token: token, expiresAt: "2030-01-01T00:00:00.000Z")
  }

  static func path(_ route: String) -> String {
    "/v1/identity/auth/\(route)"
  }

  static func body(_ request: HTTPRequest) -> JSON? {
    request.body.flatMap { try? JSONReader.parse($0) }
  }

  /// A sign-in answer that opens a session, carrying a remembered device when `device` is given.
  static func signedIn(device: String? = nil, expiresAt: String? = nil) -> HTTPResponse {
    var data: [JSON.Member] = [
      JSON.Member(key: "requires_mfa_challenge", value: .bool(false)),
      JSON.Member(key: "expires_in", value: .number(900)),
      JSON.Member(
        key: "identity",
        value: .object([
          "id": .string("person-1"), "email": .string("ada@example.test"),
          "first_name": .string("Ada"), "last_name": .string("Lovelace"),
        ])),
      JSON.Member(key: "access_token", value: .string(Fixture.accessToken("a1"))),
      JSON.Member(key: "token_type", value: .string("Bearer")),
      JSON.Member(key: "refresh_token", value: .string("refresh-1")),
    ]

    if let device, let expiresAt {
      data.append(JSON.Member(key: "trusted_device_token", value: .string(device)))
      data.append(JSON.Member(key: "trusted_device_expires_at", value: .string(expiresAt)))
    }

    return Fixture.json(200, .object(["data": .object(data)]))
  }
}

/// An authenticator that answers every assertion with fixed bytes.
private struct FixedPasskey: PasskeyAuthenticator {
  func assert(_ request: PasskeyAssertionRequest) async throws -> PasskeyAssertion {
    PasskeyAssertion(
      credentialID: Data([1]), clientDataJSON: Data([2]), authenticatorData: Data([3]),
      signature: Data([4]), userHandle: nil, attachment: "platform")
  }

  func register(_ request: PasskeyRegistrationRequest) async throws -> PasskeyRegistration {
    throw PasskeyRefusal.notSupported
  }
}
