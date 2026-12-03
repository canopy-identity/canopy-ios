import Foundation

/// The tokens a session holds, as they are stored between launches.
struct StoredSession: Codable, Sendable, Equatable {
  var accessToken: String
  var refreshToken: String?
  /// Kept from the sign-in across refreshes, which may return none.
  var idToken: String?
  var expiresAt: Date
}

/// What an endpoint issued: a sign-in's tokens, or a refresh's.
struct IssuedTokens: Sendable {
  var accessToken: String
  var refreshToken: String?
  var idToken: String?
  /// The access token's lifetime in seconds.
  var expiresIn: Double
}

/// Why a refresh failed, as the session must act on it.
enum RefreshFailure: Error {
  /// The refresh endpoint answered with this failure, or gave no answer: the session ends only
  /// when `CanopyError.endsSession` says the refusal is final.
  case answered(CanopyError)
  /// The endpoint answered, but the answer cannot be used, and it has rotated the refresh token
  /// away: the session cannot go on.
  case unusable(CanopyError)
  /// Nothing was sent (the refresh endpoint could not be found): the session stands.
  case notSent(CanopyError)
}

/// How a session trades its refresh token for new tokens. A Hosted Login session refreshes at
/// the OAuth token endpoint; another way of signing in supplies its own.
protocol SessionRefresher: Sendable {
  /// Trade `refreshToken` for new tokens. Throws `RefreshFailure`, or `CancellationError`.
  func refresh(using refreshToken: String) async throws -> IssuedTokens
}

/// A signed-in person's session, whatever way they signed in: the tokens, kept in a
/// `TokenStore` between launches and refreshed through a `SessionRefresher`; the permission
/// checks and organization list answered with its access token; and the snapshot and
/// notifications an app renders from.
actor Session {
  /// How long before the access token expires it is refreshed first.
  static let refreshLeeway: TimeInterval = 60

  /// The API origin the permission and organization reads go to.
  let apiOrigin: String
  let transport: any HTTPTransport
  let clock: SessionClock

  private var store: any TokenStore
  private let refresher: any SessionRefresher
  private let onSessionEnd: (@Sendable (CanopyError) -> Void)?

  private var held: Held?
  /// Whether the store has been read, or a sign-in or sign-out made memory the authority.
  private var restored = false
  /// Bumped whenever the session is replaced or ended, so a refresh that was asked for an
  /// earlier one cannot write its answer into this one.
  private var epoch = 0
  private var signOutCount = 0
  private var refreshing: Task<Void, any Error>?
  private var listeners: [UUID: AsyncStream<Void>.Continuation] = [:]

  /// How many calls from the app have reached the session, counted as each arrives, before its
  /// first suspension. A test reads it to know that calls it started together have each been
  /// asked before it lets any answer arrive.
  private(set) var callsReceived = 0

  private(set) var snapshot = SessionSnapshot(status: .loading, claims: nil, error: nil)

  var permissions = PermissionChecks()
  var organizations = OrganizationList()

  /// The tokens held now, with their claims read once.
  private struct Held {
    var tokens: StoredSession
    var idClaims: IDTokenClaims?
    var accessClaims: AccessTokenClaims?

    init(_ tokens: StoredSession) {
      self.tokens = tokens
      idClaims = tokens.idToken.flatMap { try? IDTokenClaims(values: JWT.claims(of: $0)) }
      accessClaims = try? AccessTokenClaims(values: JWT.claims(of: tokens.accessToken))
    }
  }

  init(
    apiOrigin: String,
    store: sending any TokenStore,
    refresher: any SessionRefresher,
    transport: any HTTPTransport,
    clock: SessionClock,
    onSessionEnd: (@Sendable (CanopyError) -> Void)?
  ) {
    self.apiOrigin = apiOrigin
    self.store = store
    self.refresher = refresher
    self.transport = transport
    self.clock = clock
    self.onSessionEnd = onSessionEnd
  }

  // MARK: - Reading the session

  var isSignedIn: Bool { held != nil }
  var idClaims: IDTokenClaims? { held?.idClaims }
  var accessClaims: AccessTokenClaims? { held?.accessClaims }
  /// The tokens held now, for signing out.
  var tokens: StoredSession? { held?.tokens }

  /// Note a call from the app, and read the stored session first if nothing has yet.
  func receiveCall() throws {
    callsReceived += 1
    try restore()
  }

  /// Read the stored session, once. A value that cannot be decoded is removed and counts as no
  /// session; a store that cannot be read throws and leaves the session unread.
  func restore() throws {
    if restored {
      return
    }

    let data = try store.read()

    restored = true

    if let data, let tokens = try? JSONDecoder().decode(StoredSession.self, from: data) {
      held = Held(tokens)
      setSnapshot(.signedIn, error: nil)
    } else {
      if data != nil {
        try? store.delete()
      }

      setSnapshot(.signedOut, error: nil)
    }
  }

  // MARK: - Beginning and ending

  /// How many times the person has signed out. Only `signOut()` moves it: a session ending on
  /// its own, or another sign-in, is not the person asking to be signed out.
  var signOuts: Int { signOutCount }

  /// A sign-in finished: its tokens replace whatever session was held. Throws `sessionChanged`,
  /// keeping nothing, when the person signed out since `signOuts` was read before the code
  /// exchange: a sign-out made while a sign-in is finishing stands.
  func begin(with issued: IssuedTokens, ifSignOuts expected: Int) throws {
    guard signOutCount == expected else {
      throw CanopyError.sessionChanged
    }

    restored = true
    epoch += 1
    keep(issued, previous: nil)
  }

  /// A sign-in failed: the session, if any, stands, and the snapshot says why. Until the store
  /// has been read there is no knowing whether a session stands, so the status stays loading.
  func signInFailed(_ error: CanopyError) {
    let status: SessionSnapshot.Status

    if !restored {
      status = .loading
    } else {
      status = held == nil ? .signedOut : .signedIn
    }

    setSnapshot(status, error: error)
  }

  /// The person signed out: forget the session without reporting it as ended on its own, and
  /// return the tokens it held, in the same step, so nothing refreshed in between is missed.
  func signOut() -> StoredSession? {
    let tokens = held?.tokens

    signOutCount += 1
    ended(error: nil)

    return tokens
  }

  // MARK: - The access token

  /// A current access token, refreshed first when it is within the leeway of expiring. `nil`
  /// when nobody is signed in or a refused refresh ended the session. When a sign-in replaced the
  /// session while the refresh was out, the new session's token is the current one.
  func accessToken() async throws -> String? {
    guard let current = held else {
      return nil
    }

    if current.tokens.expiresAt.timeIntervalSince(clock.now()) <= Self.refreshLeeway {
      do {
        try await refresh()
      } catch {
        if held == nil {
          return nil
        }

        if error as? CanopyError == .sessionChanged {
          return try await accessToken()
        }

        throw error
      }
    }

    return held?.tokens.accessToken
  }

  /// Trade the refresh token for new tokens. Concurrent calls share one request, so a rotated
  /// refresh token is never presented twice.
  func refresh() async throws {
    if let refreshing {
      return try await refreshing.value
    }

    let task = Task {
      defer { refreshing = nil }

      try await performRefresh()
    }

    refreshing = task

    try await task.value
  }

  private func performRefresh() async throws {
    guard let current = held else {
      throw CanopyError.noRefreshToken
    }

    guard let refreshToken = current.tokens.refreshToken else {
      endedOnItsOwn(.noRefreshToken)

      throw CanopyError.noRefreshToken
    }

    let askedIn = epoch
    let issued: IssuedTokens

    do {
      issued = try await refresher.refresh(using: refreshToken)
    } catch let failure as RefreshFailure {
      guard epoch == askedIn else {
        throw CanopyError.sessionChanged
      }

      switch failure {
      case .answered(let error):
        if error.endsSession {
          endedOnItsOwn(error)
        }

        throw error
      case .unusable(let error):
        endedOnItsOwn(error)

        throw error
      case .notSent(let error):
        throw error
      }
    }

    guard epoch == askedIn else {
      throw CanopyError.sessionChanged
    }

    keep(issued, previous: current.tokens)
  }

  // MARK: - Calls from the app

  // Each is one actor call that notes its arrival and does its work up to its first suspension
  // before anything else reaches the session, so calls an app makes together are taken in the
  // order they arrive.

  func callAccessToken() async throws -> String? {
    try receiveCall()

    return try await accessToken()
  }

  func callRefresh() async throws {
    try receiveCall()
    try await refresh()
  }

  func callCheckPermission(_ check: PermissionCheck) async throws -> Bool {
    try receiveCall()

    return try await checkPermission(check)
  }

  func callCheckPermissions(_ checks: [PermissionCheck]) async throws -> [Bool] {
    try receiveCall()

    return try await checkPermissions(checks)
  }

  func callListPermissions() async throws -> [String] {
    try receiveCall()

    return try await listPermissions()
  }

  func callListOrganizations() async throws -> [Organization] {
    try receiveCall()

    return try await listOrganizations()
  }

  // MARK: - Changes

  /// A stream that yields each time the session, a permission answer or the organizations
  /// change, until it is dropped.
  func changes() -> AsyncStream<Void> {
    let id = UUID()
    let (stream, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))

    listeners[id] = continuation
    continuation.onTermination = { [weak self] _ in
      Task { await self?.removeListener(id) }
    }

    return stream
  }

  private func removeListener(_ id: UUID) {
    listeners[id] = nil
  }

  /// Something an app renders changed.
  func emit() {
    for continuation in listeners.values {
      continuation.yield()
    }
  }

  // MARK: - Internals

  private func keep(_ issued: IssuedTokens, previous: StoredSession?) {
    let tokens = StoredSession(
      accessToken: issued.accessToken,
      refreshToken: issued.refreshToken ?? previous?.refreshToken,
      idToken: issued.idToken ?? previous?.idToken,
      expiresAt: clock.now().addingTimeInterval(issued.expiresIn)
    )

    held = Held(tokens)
    persist(tokens)

    // A new token can carry other permissions and memberships: answers held for the old one no
    // longer stand.
    clearHeldAnswers()
    setSnapshot(.signedIn, error: nil)
  }

  /// The session ended without the person signing out: report it once.
  private func endedOnItsOwn(_ error: CanopyError) {
    ended(error: error)
    onSessionEnd?(error)
  }

  /// Nobody is signed in, and nothing held stands.
  private func ended(error: CanopyError?) {
    held = nil
    restored = true
    epoch += 1
    try? store.delete()
    clearHeldAnswers()
    setSnapshot(.signedOut, error: error)
  }

  /// Writing is best effort: a store that cannot be written keeps the session for this launch
  /// only, and the next launch starts signed out or with the tokens written last.
  private func persist(_ tokens: StoredSession) {
    if let data = try? JSONEncoder().encode(tokens) {
      try? store.write(data)
    }
  }

  private func clearHeldAnswers() {
    clearPermissions()
    clearOrganizations()
  }

  private func setSnapshot(_ status: SessionSnapshot.Status, error: CanopyError?) {
    snapshot = SessionSnapshot(
      status: status,
      claims: status == .signedIn ? held?.idClaims : nil,
      error: error
    )
    emit()
  }
}
