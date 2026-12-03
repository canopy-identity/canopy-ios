import Foundation

/// An answer several callers wait for: settled once, by the request that carried its check.
/// Used only from the session's isolation.
final class SharedAnswer<Value: Sendable> {
  private var result: Result<Value, CanopyError>?
  private var waiters: [CheckedContinuation<Value, any Error>] = []

  init(_ result: Result<Value, CanopyError>? = nil) {
    self.result = result
  }

  func settle(_ result: Result<Value, CanopyError>) {
    guard self.result == nil else {
      return
    }

    self.result = result

    for waiter in waiters {
      waiter.resume(with: result.mapError { $0 as any Error })
    }

    waiters = []
  }

  func value(isolation: isolated (any Actor)? = #isolation) async throws -> Value {
    if let result {
      return try result.get()
    }

    return try await withCheckedThrowingContinuation { continuation in
      waiters.append(continuation)
    }
  }
}

/// The person's permission checks, held by the session: answered from the access token where it
/// can, else by the API, and held until the token changes.
///
/// Every end user's app calls this, so its cost is the product's cost. Checks asked for together
/// go in one request, a check already held or on its way is never sent again, and nothing is
/// re-read on a timer: answers last until the access token is refreshed, the organization changes
/// or the person signs out. A permission removed meanwhile can leave a control showing until
/// then; the checks decide what a screen shows, and the application's API still refuses the
/// action.
struct PermissionChecks {
  /// The most checks one evaluate request carries; the API refuses more.
  static let maxChecksPerRequest = 100
  /// How long a failed check waits before a new call may ask again, unless `Retry-After` says
  /// longer. A failure is kept rather than retried on every render, so a screen that renders
  /// often cannot turn an outage or a rate limit into a stream of requests.
  static let failedCheckRetry: TimeInterval = 30

  struct HeldCheck {
    var state: PermissionState
    var answer: SharedAnswer<Bool>
    /// For an error: when a new call may ask again.
    var retryAt: Date?
  }

  struct Queued {
    var check: PermissionCheck
    var key: String
    var answer: SharedAnswer<Bool>
  }

  var held: [String: HeldCheck] = [:]
  var queue: [Queued] = []
  var flushing = false
  var generation = 0
  var listed: Task<[String], any Error>?
}

/// When a failed read may be asked again: 30 seconds, or longer if `Retry-After` says so.
func retryAt(after error: CanopyError, now: Date) -> Date {
  now.addingTimeInterval(
    max(PermissionChecks.failedCheckRetry, error.retryAfterSeconds ?? 0)
  )
}

/// Any failure as a `CanopyError`.
func canopyError(_ error: any Error) -> CanopyError {
  if let error = error as? CanopyError {
    return error
  }

  return .refused(
    code: "server_error",
    description: String(describing: error),
    status: nil,
    retryAfterSeconds: nil
  )
}

private struct EvaluateAnswer: Decodable {
  let items: [IdentityPermissionDecision]
}

private struct PermissionList: Decodable {
  let items: [String]
}

extension Session {
  /// What is known about a check now, without asking. Stable until it changes.
  func permissionState(_ check: PermissionCheck) -> PermissionState {
    if let fromToken = permissionFromToken(check) {
      return fromToken
    }

    return permissions.held[permissionKey(check)]?.state ?? .loading
  }

  /// Whether the person holds the permission, asking the API only when needed.
  func checkPermission(_ check: PermissionCheck) async throws -> Bool {
    try await askPermission(check).value()
  }

  /// Several checks, all asked before any is awaited, so they share a request.
  func checkPermissions(_ checks: [PermissionCheck]) async throws -> [Bool] {
    let answers = checks.map { askPermission($0) }
    var results: [Bool] = []

    for answer in answers {
      results.append(try await answer.value())
    }

    return results
  }

  /// Every permission key the person holds anywhere in the Environment.
  func listPermissions() async throws -> [String] {
    if let listed = permissions.listed {
      return try await listed.value
    }

    let task = Task { try await readPermissionList() }

    permissions.listed = task

    do {
      return try await task.value
    } catch {
      if permissions.listed == task {
        permissions.listed = nil
      }

      throw error
    }
  }

  /// Forget every answer: the token changed, or nobody is signed in.
  func clearPermissions() {
    permissions.generation += 1
    permissions.listed = nil

    // Checks still queued have not been sent; they are asked with the new token when the queue
    // flushes, so they stay.
    if !permissions.held.isEmpty {
      permissions.held = [:]
      emit()
    }
  }

  private func askPermission(_ check: PermissionCheck) -> SharedAnswer<Bool> {
    if let fromToken = permissionFromToken(check) {
      return SharedAnswer(.success(fromToken == .allowed))
    }

    let key = permissionKey(check)

    if let held = permissions.held[key] {
      let waitOver = held.retryAt.map { $0 <= clock.now() } ?? false

      if !waitOver {
        return held.answer
      }
    }

    let answer = SharedAnswer<Bool>()

    permissions.held[key] = PermissionChecks.HeldCheck(state: .loading, answer: answer)
    permissions.queue.append(PermissionChecks.Queued(check: check, key: key, answer: answer))
    schedulePermissionFlush()

    return answer
  }

  /// The answer the token itself gives, when it gives one: an Environment-wide check from
  /// `permissions`, a check at the token's organization from `org_permissions`. A key on the
  /// list is held; a key off a list that did not overflow is not. Off a list that overflowed,
  /// the token cannot say.
  private func permissionFromToken(_ check: PermissionCheck) -> PermissionState? {
    guard let claims = accessClaims else {
      return nil
    }

    guard let nodeID = check.nodeID else {
      return answer(from: claims.permissions, overflow: claims.permissionsOverflow, check)
    }

    if let organizationID = claims.organizationID, nodeID == organizationID {
      return answer(
        from: claims.organizationPermissions,
        overflow: claims.organizationPermissionsOverflow,
        check
      )
    }

    return nil
  }

  private func answer(from list: [String]?, overflow: Bool, _ check: PermissionCheck)
    -> PermissionState?
  {
    guard let list else {
      return nil
    }

    if list.contains(check.permission) {
      return .allowed
    }

    return overflow ? nil : .denied(reason: "not_in_token")
  }

  private func schedulePermissionFlush() {
    if permissions.flushing {
      return
    }

    permissions.flushing = true

    Task {
      await clock.batchWindow()
      permissions.flushing = false
      await flushPermissions()
    }
  }

  private func flushPermissions() async {
    let batch = permissions.queue

    permissions.queue = []

    if batch.isEmpty {
      return
    }

    let token: String?

    do {
      token = try await accessToken()
    } catch {
      failAll(batch, canopyError(error), generation: permissions.generation)

      return
    }

    // Read after the token: a refresh on the way clears the answers, and the ones asked with the
    // new token belong to the new generation.
    let generation = permissions.generation

    guard let token else {
      for queued in batch {
        store(queued, allowed: false, reason: "signed_out", generation: generation)
      }

      return
    }

    // One request per 100 checks, sent one after another so they leave in the order asked.
    var start = 0

    while start < batch.count {
      let end = min(start + PermissionChecks.maxChecksPerRequest, batch.count)

      await evaluate(Array(batch[start..<end]), token: token, generation: generation)
      start = end
    }
  }

  private func evaluate(_ chunk: [PermissionChecks.Queued], token: String, generation: Int) async {
    let body = IdentityPermissionEvaluate(
      checks: chunk.map { queued in
        IdentityPermissionCheck(
          permission: queued.check.permission,
          scope: queued.check.nodeID == nil ? .appWide : .node,
          nodeID: queued.check.nodeID
        )
      }
    )

    do {
      let answer = try await apiRequest(
        EvaluateAnswer.self,
        path: "/v1/identity/auth/me/permissions/evaluate",
        token: token,
        method: "POST",
        body: try JSONEncoder().encode(body)
      )

      for (index, queued) in chunk.enumerated() {
        let decision = index < answer.items.count ? answer.items[index] : nil

        store(
          queued,
          allowed: decision?.allowed ?? false,
          reason: decision?.denialReason,
          generation: generation
        )
      }
    } catch {
      failAll(chunk, canopyError(error), generation: generation)
    }
  }

  private func store(
    _ queued: PermissionChecks.Queued,
    allowed: Bool,
    reason: String?,
    generation: Int
  ) {
    queued.answer.settle(.success(allowed))

    if generation != permissions.generation {
      return
    }

    let state: PermissionState = allowed ? .allowed : .denied(reason: reason)

    if permissions.held[queued.key] != nil {
      permissions.held[queued.key]?.state = state
    } else {
      permissions.held[queued.key] = PermissionChecks.HeldCheck(
        state: state,
        answer: SharedAnswer(.success(allowed))
      )
    }

    emit()
  }

  private func failAll(_ batch: [PermissionChecks.Queued], _ error: CanopyError, generation: Int) {
    for queued in batch {
      queued.answer.settle(.failure(error))

      if generation != permissions.generation {
        continue
      }

      if permissions.held[queued.key] != nil {
        permissions.held[queued.key]?.state = .error(error)
        permissions.held[queued.key]?.retryAt = retryAt(after: error, now: clock.now())
      }
    }

    if generation == permissions.generation {
      emit()
    }
  }

  private func readPermissionList() async throws -> [String] {
    guard let token = try await accessToken() else {
      return []
    }

    return try await apiRequest(
      PermissionList.self,
      path: "/v1/identity/auth/me/permissions",
      token: token,
      method: "GET",
      body: nil
    ).items
  }

  /// One call to the signed-in person's own routes, with the token as a bearer. A refusal throws
  /// `refused` with the API's code and any `Retry-After`; no answer at all, or a successful one
  /// that does not decode, throws `unreachable`.
  func apiRequest<T: Decodable>(
    _ type: T.Type,
    path: String,
    token: String,
    method: String,
    body: Data?
  ) async throws -> T {
    guard let url = URL(string: apiOrigin + path) else {
      throw CanopyError.unreachable(url: URL(fileURLWithPath: path), reason: "Not a URL.")
    }

    var request = HTTPRequest(method: method, url: url, body: body)

    request.headers["Authorization"] = "Bearer \(token)"

    if body != nil {
      request.headers["Content-Type"] = "application/json"
    }

    let response = try await HTTPReading.send(request, over: transport)

    guard response.isSuccess else {
      let json = try HTTPReading.json(of: response, from: url)

      throw HTTPReading.apiRefusal(response, body: json)
    }

    return try HTTPReading.decode(type, from: response, url: url)
  }
}

private func permissionKey(_ check: PermissionCheck) -> String {
  if let nodeID = check.nodeID {
    return "node\u{0}\(nodeID)\u{0}\(check.permission)"
  }

  return "app_wide\u{0}\(check.permission)"
}
