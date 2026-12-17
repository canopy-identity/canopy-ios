import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// What the SDK does with a redirect and with a server's numbers: a redirect is never followed,
/// so a request's body and headers never reach another host, and no number an answer carries
/// can stop the app.
@Suite("HTTP safety")
struct HTTPSafetyTests {
  // MARK: - Redirects

  @Test("the app's transport does not follow a redirect: the 3xx itself is the answer")
  func transportRefusesRedirects() async throws {
    let elsewhere = try LocalServer { _ in
      "HTTP/1.1 200 OK\r\nContent-Length: 2\r\nConnection: close\r\n\r\n{}"
    }
    let elsewherePort = try await elsewhere.start()
    let canopy = try LocalServer { _ in
      "HTTP/1.1 307 Temporary Redirect\r\n"
        + "Location: http://127.0.0.1:\(elsewherePort)/oauth/token\r\n"
        + "Content-Length: 0\r\nConnection: close\r\n\r\n"
    }
    let canopyPort = try await canopy.start()

    defer {
      canopy.stop()
      elsewhere.stop()
    }

    let url = try #require(URL(string: "http://127.0.0.1:\(canopyPort)/oauth/token"))
    let response = try await URLSessionTransport().send(
      HTTPRequest(
        method: "POST",
        url: url,
        headers: [
          "Content-Type": "application/x-www-form-urlencoded",
          "x-mfa-step-up-token": "step-up-1",
        ],
        body: Data("grant_type=refresh_token&refresh_token=refresh-1".utf8)
      )
    )

    #expect(response.status == 307)
    #expect(canopy.requests.count == 1)
    #expect(elsewhere.requests.isEmpty)
  }

  @Test("a redirect is unreachable, naming only the origin it pointed to")
  func redirectIsUnreachable() async throws {
    for status in [301, 302, 303, 307, 308] {
      let transport = ScriptedTransport()
      let url = try #require(URL(string: "https://auth.example.test/v1/identity/auth/refresh"))

      await transport.script(
        "/v1/identity/auth/refresh",
        HTTPResponse(
          status: status,
          headers: ["Location": "https://other.example:8443/collect/path?secret=s-1#frag"]
        )
      )

      let error = await #expect(throws: CanopyError.self) {
        try await HTTPReading.send(HTTPRequest(method: "POST", url: url), over: transport)
      }

      guard case .unreachable(let reported, let reason) = error else {
        Issue.record("\(status) gave \(String(describing: error))")

        continue
      }

      #expect(reported == url)
      #expect(reason.contains("redirect"))
      #expect(reason.contains("https://other.example:8443"))
      #expect(reason.contains("issuer or base URL"))
      #expect(!reason.contains("collect"))
      #expect(!reason.contains("secret"))
      #expect(!reason.contains("frag"))
    }
  }

  @Test("a redirect naming no address, or one that cannot be read, names none")
  func redirectWithoutLocation() async throws {
    let url = try #require(URL(string: "https://auth.example.test/oauth/token"))

    for location in [nil, "not a url", "/relative/path?secret=1"] {
      let transport = ScriptedTransport()

      await transport.script(
        "/oauth/token",
        HTTPResponse(status: 302, headers: location.map { ["Location": $0] } ?? [:])
      )

      let error = await #expect(throws: CanopyError.self) {
        try await HTTPReading.send(HTTPRequest(method: "POST", url: url), over: transport)
      }

      guard case .unreachable(_, let reason) = error else {
        Issue.record("\(String(describing: location)) gave \(String(describing: error))")

        continue
      }

      #expect(reason.contains("redirect"))
      #expect(!reason.contains("secret"))
      #expect(!reason.contains("relative"))
    }
  }

  @Test("a 304 answering a conditional read still passes")
  func notModifiedPasses() async throws {
    let transport = ScriptedTransport()
    let url = try #require(URL(string: "https://auth.example.test/v1/identity/auth/config"))

    await transport.script("/v1/identity/auth/config", HTTPResponse(status: 304))

    let response = try await HTTPReading.send(HTTPRequest(method: "GET", url: url), over: transport)

    #expect(response.status == 304)
  }

  @Test("a refresh answered with a redirect keeps the session and ends nothing")
  func refreshRedirectKeepsSession() async throws {
    let test = TestClient()

    try await test.signIn()
    await test.transport.script(
      "/oauth/token",
      HTTPResponse(status: 307, headers: ["Location": "https://other.example/oauth/token"])
    )

    let error = await #expect(throws: CanopyError.self) { try await test.client.refresh() }

    if case .unreachable = error {
    } else {
      Issue.record("refresh gave \(String(describing: error))")
    }

    #expect(await test.client.isSignedIn())
    #expect(test.store.stored?.refreshToken == "refresh-1")
    #expect(test.ended.current.isEmpty)
  }

  // MARK: - Retry-After

  @Test("Retry-After is held to one day at most")
  func retryAfterClamped() {
    let answers: [(String, Double?)] = [
      ("30", 30), ("86400", 86_400), ("86401", 86_400), ("1e300", 86_400),
      ("1e400", nil), ("-5", nil), ("0", nil), ("nan", nil), ("soon", nil),
    ]

    for (raw, expected) in answers {
      #expect(
        HTTPReading.retryAfter(of: HTTPResponse(status: 429, headers: ["Retry-After": raw]))
          == expected,
        "Retry-After: \(raw)")
    }
  }

  @Test("the form's wait for a huge Retry-After is a day's minutes")
  func formWaitForHugeRetryAfter() throws {
    let error = HTTPReading.apiRefusal(
      HTTPResponse(status: 429, headers: ["Retry-After": "1e300"]),
      body: .object(["error": .object(["code": .string("request.rate_limited")])]))
    let words = Words(try FormFixtures.text())

    #expect(error.retryAfterSeconds == 86_400)
    #expect(
      words.refusal(error).text == "For your security, wait 1440 minutes before trying again.")
  }
}
