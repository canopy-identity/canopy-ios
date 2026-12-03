import Foundation
import Testing

@testable import Canopy

/// How the reads a screen asks for from separate tasks are gathered, under the system clock's
/// batching window rather than the replay's.
@Suite("Batching")
struct BatchingTests {
  static let evaluatePath = "/v1/identity/auth/me/permissions/evaluate"
  static let listPath = "/v1/identity/auth/me/permissions"
  static let organizationsPath = "/v1/identity/auth/organizations"

  /// Answer every check in a request allowed.
  static func allowEvery(_ request: HTTPRequest) -> HTTPResponse {
    let checks = request.body.flatMap { try? JSONReader.parse($0) }?["checks"]?.array ?? []

    return Fixture.json(
      200,
      .object(["items": .array(checks.map { _ in .object(["allowed": .bool(true)]) })])
    )
  }

  /// A client on the system clock's window, signed in with a token that answers no check.
  static func signedIn() async throws -> TestClient {
    let test = TestClient(batchWindow: SessionClock.system.batchWindow)

    try await test.signIn()

    return test
  }

  /// One screen of `count` views, each asking for its check at its own node from its own task
  /// started on the main actor, as SwiftUI's `.task` does, after `work` of main-actor work of
  /// its own. Returns how many evaluate requests the screen made.
  @MainActor
  static func screen(views count: Int, work: Duration) async throws -> Int {
    let test = try await signedIn()

    for _ in 0..<count {
      await test.transport.script(evaluatePath, allowEvery)
    }

    let client = test.client
    let views = (0..<count).map { index in
      Task {
        let until = ContinuousClock.now + work

        while ContinuousClock.now < until {}

        return try await client.checkPermission("projects.edit", nodeID: "node-\(index)")
      }
    }

    for view in views {
      #expect(try await view.value)
    }

    return await test.transport.requests(to: evaluatePath).count
  }

  /// Eight views doing 100 microseconds of work each take under a millisecond to start, a tenth
  /// of the window, so a busy runner has room. With the window a single yield, 20 microseconds
  /// a view was enough to send one request per view.
  @Test("checks a screen's views start from their own tasks share one request")
  @MainActor
  func separateTasksShareARequest() async throws {
    for _ in 0..<20 {
      #expect(try await Self.screen(views: 8, work: .microseconds(100)) == 1)
    }
  }

  @Test("a check the token answers returns without waiting on the window")
  func tokenAnswersWithoutWaiting() async throws {
    let gate = Gate()
    let test = TestClient(batchWindow: { await gate.wait() })
    let access = Fixture.token(
      .object([
        "sub": .string("person-1"),
        "permissions": .array([.string("projects.view")]),
      ])
    )

    try await test.signIn(access: access)

    #expect(try await test.client.checkPermission("projects.view"))
    #expect(try await !test.client.checkPermission("projects.delete"))
    #expect(await test.transport.requests(to: Self.evaluatePath).isEmpty)
    await gate.open()
  }

  @Test("the window does not grow with each check, so a steady stream is still sent")
  func steadyStreamIsSent() async throws {
    let test = try await Self.signedIn()

    for _ in 0..<200 {
      await test.transport.script(Self.evaluatePath, Self.allowEvery)
    }

    let client = test.client
    let first = Task { try await client.checkPermission("projects.edit", nodeID: "node-0") }
    let queued = Locked(0)
    let stream = Task {
      for index in 1...200 {
        try await Task.sleep(nanoseconds: 1_000_000)
        queued.withLock { $0 = index }
        _ = Task { try await client.checkPermission("projects.edit", nodeID: "node-\(index)") }
      }
    }

    #expect(try await first.value)
    // The first answer came from a request sent while checks were still arriving, at least
    // 200 milliseconds of them against an 8 millisecond window.
    #expect(queued.current < 200)
    stream.cancel()
  }

  @Test("permission lists asked for from separate tasks share one read")
  @MainActor
  func listsShareARead() async throws {
    let test = try await Self.signedIn()

    await test.transport.script(
      Self.listPath,
      Fixture.json(200, .object(["items": .array([.string("projects.view")])]))
    )

    let client = test.client
    let callers = (0..<8).map { _ in Task { try await client.listPermissions() } }

    for caller in callers {
      #expect(try await caller.value == ["projects.view"])
    }

    #expect(await test.transport.requests(to: Self.listPath).count == 1)
  }

  @Test("organization lists asked for from separate tasks share one read")
  @MainActor
  func organizationsShareARead() async throws {
    let test = try await Self.signedIn()

    await test.transport.script(
      Self.organizationsPath,
      Fixture.json(
        200,
        .object([
          "items": .array([
            .object([
              "id": .string("org-1"),
              "name": .string("Acme"),
              "slug": .string("acme"),
              "roles": .array([]),
              "administers": .bool(false),
              "portal_access": .bool(false),
            ])
          ]),
          "pagination": .object([
            "page": .number(1), "take": .number(100), "item_count": .number(1),
            "page_count": .number(1), "has_previous_page": .bool(false),
            "has_next_page": .bool(false),
          ]),
        ])
      )
    )

    let client = test.client
    let callers = (0..<8).map { _ in Task { try await client.listOrganizations() } }

    for caller in callers {
      #expect(try await caller.value.map(\.id) == ["org-1"])
    }

    #expect(await test.transport.requests(to: Self.organizationsPath).count == 1)
  }
}

/// A batching window the test opens by hand.
actor Gate {
  private var waiting: [CheckedContinuation<Void, Never>] = []
  private var isOpen = false

  func wait() async {
    if !isOpen {
      await withCheckedContinuation { waiting.append($0) }
    }
  }

  func open() {
    isOpen = true

    for waiter in waiting {
      waiter.resume()
    }

    waiting = []
  }
}
