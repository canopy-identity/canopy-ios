import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// The `User-Agent` the SDK's requests carry, and what the account form names a session from it.
@Suite("Client agent")
struct ClientAgentTests {
  private static let version = OperatingSystemVersion(
    majorVersion: 18, minorVersion: 2, patchVersion: 0)

  @Test("the app, its version, the device and its system, then the SDK")
  func described() {
    let app: [String: Any] = [
      "CFBundleDisplayName": "Field Notes", "CFBundleName": "FieldNotesApp",
      "CFBundleIdentifier": "com.example.notes", "CFBundleShortVersionString": "2.4",
    ]

    #expect(
      ClientAgent.describe(app: app, device: "iPhone", system: "iOS", version: Self.version)
        == "FieldNotes/2.4 (iPhone; iOS 18.2) Canopy-iOS/\(CanopySDK.version)")
    #expect(
      ClientAgent.describe(
        app: app, device: "iPad", system: "iPadOS",
        version: OperatingSystemVersion(majorVersion: 17, minorVersion: 6, patchVersion: 1))
        == "FieldNotes/2.4 (iPad; iPadOS 17.6.1) Canopy-iOS/\(CanopySDK.version)")
  }

  @Test("an app with no display name is named by its bundle name, then its identifier")
  func appNameFallbacks() {
    let agent = { (app: [String: Any]) in
      ClientAgent.describe(app: app, device: "iPhone", system: "iOS", version: Self.version)
    }
    let tail = "(iPhone; iOS 18.2) Canopy-iOS/\(CanopySDK.version)"

    #expect(
      agent(["CFBundleName": "Notes", "CFBundleShortVersionString": "1.0"]) == "Notes/1.0 \(tail)")
    #expect(agent(["CFBundleIdentifier": "com.example.notes"]) == "com.example.notes \(tail)")
    #expect(agent(["CFBundleDisplayName": "日本"]) == "App \(tail)")
    #expect(agent([:]) == "App \(tail)")
  }

  @Test("the device kind is read from its model identifier")
  func deviceKinds() {
    #expect(ClientAgent.kind(ofModel: "iPhone16,1") == "iPhone")
    #expect(ClientAgent.kind(ofModel: "iPad13,4") == "iPad")
    #expect(ClientAgent.kind(ofModel: "iPod9,1") == "iPod touch")
  }

  @Test("every request carries the agent; one that names its own keeps it")
  func applied() {
    let url = URL(fileURLWithPath: "/")
    let plain = ClientAgent.applied(to: HTTPRequest(method: "GET", url: url))
    let own = ClientAgent.applied(
      to: HTTPRequest(method: "GET", url: url, headers: ["user-agent": "Mine/1"]))

    #expect(plain.headers["User-Agent"] == ClientAgent.value)
    #expect(own.headers == ["user-agent": "Mine/1"])
    #expect(ClientAgent.value.hasSuffix(" Canopy-iOS/\(CanopySDK.version)"))
  }

  @Test("the direct client's requests carry the agent")
  func directClient() async throws {
    let transport = ScriptedTransport()
    let client = CanopyDirectClient(
      configuration: DirectConfiguration(
        baseURL: try #require(URL(string: "https://auth.example.test")), publishableKey: "pk_test"),
      store: InMemoryTokenStore(), pendingStore: InMemoryTokenStore(),
      deviceStore: InMemoryTokenStore(), transport: transport, authenticator: ScriptedSheet(),
      passkeys: NoPasskeys(), clock: SessionClock(now: { Fixture.start }, batchWindow: {}),
      random: .system, onSessionEnd: nil)

    _ = try? await client.getConfig()

    let sent = try #require(await transport.requests.first)

    #expect(sent.headers["User-Agent"] == ClientAgent.value)
  }

  @Test("the hosted client's requests carry the agent")
  func hostedClient() async throws {
    let test = TestClient()

    try await test.signIn()

    let sent = await test.transport.requests

    #expect(!sent.isEmpty)
    #expect(sent.allSatisfy { $0.headers["User-Agent"] == ClientAgent.value })
  }

  @Test("the account form names the phone's own session as the web rule names its agent")
  func sessionRow() throws {
    let words = Words(try FormFixtures.accountStandInText())
    let phone = ClientAgent.describe(
      app: ["CFBundleDisplayName": "Field Notes"], device: "iPhone", system: "iOS",
      version: Self.version)
    let tablet = ClientAgent.describe(
      app: ["CFBundleDisplayName": "Field Notes"], device: "iPad", system: "iPadOS",
      version: Self.version)

    #expect(DeviceNames.name(phone, fallback: "?", words: words) == "iOS")
    #expect(DeviceNames.icon(phone) == .phone)
    #expect(DeviceNames.name(tablet, fallback: "?", words: words) == "iPadOS")
    #expect(DeviceNames.icon(tablet) == .laptop)
  }
}
