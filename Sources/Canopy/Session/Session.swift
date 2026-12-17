import Foundation

/// The tokens a session holds, as they are stored between launches.
struct StoredSession: Codable, Sendable, Equatable {
  var accessToken: String
  var refreshToken: String?
  /// Kept from the sign-in across refreshes, which may return none.
  var idToken: String?
  var expiresAt: Date
}

/// What a Direct API session keeps between launches: the refresh token alone. The access token
/// and the identity are held in memory, and are had again by trading it.
struct StoredRefreshToken: Codable, Sendable, Equatable {
  var refreshToken: String
}

/// What an endpoint issued: a sign-in's tokens, or a refresh's.
struct IssuedTokens: Sendable {
  var accessToken: String
  var refreshToken: String?
  var idToken: String?
  /// The access token's lifetime in seconds.
  var expiresIn: Double
  /// The signed-in person, as the Direct API names them. A Hosted Login answer names none.
  var identity: DirectIdentity? = nil
}

/// What a session keeps in its store between launches.
enum SessionPersistence: Sendable {
  /// Every token, so the session is signed in as soon as the store is read (Hosted Login).
  case tokens
  /// The refresh token alone, so the session is signed in again only by trading it (the Direct
  /// API, whose `start` refreshes once).
  case refreshToken
}

/// A step-up proof: what the API issued when the person proved themselves again, sent on the
/// routes that ask for it until it expires. Held in memory only.
struct StepUpToken: Sendable {
  var token: String
  var expiresAt: Date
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

  /// Give up tokens a refresh issued after the session it was asked for ended (a sign-out, or the
  /// session ending on its own): nobody holds them, so they are revoked. Never called when the
  /// session was only replaced, by a sign-in or an organization switch, which can be the same
  /// Canopy session. Best effort: a failure changes nothing.
  func discard(_ issued: IssuedTokens) async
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

  /// The codes an account call is refused with when the session itself is over: the session
  /// ends here too, as a refused refresh ends it.
  static let sessionOverCodes: Set<String> = [
    "login_required", "auth.invalid_token", "auth.missing_token", "auth.no_account_context",
    "auth.account_deactivated",
  ]

  private var store: any TokenStore
  private let pendingWipe: any PendingWipe
  private let refresher: any SessionRefresher
  private let persistence: SessionPersistence
  private let onSessionEnd: (@Sendable (CanopyError) -> Void)?

  private var held: Held?
  /// A refresh token read from the store and not yet traded (`SessionPersistence.refreshToken`).
  private var storedRefreshToken: String?
  /// Bumped each time the session ends, however it ends, so a sign-in answered after the session
  /// it was asked in ended is not kept.
  private var endingCount = 0
  private var stepUp: StepUpToken?
  /// Whether the store has been read, or a sign-in or sign-out made memory the authority.
  private var restored = false
  /// Whether the store owes a deletion that failed, read from `pendingWipe` when first needed.
  private var wipeOwed: Bool?
  /// Whether the tokens held could not be written: the write is tried again at the next call
  /// and the next refresh.
  private var writeOwed = false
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

  private(set) var snapshot = SessionSnapshot(
    status: .loading, claims: nil, identity: nil, error: nil)

  var permissions = PermissionChecks()
  var organizations = OrganizationList()

  /// The tokens held now, with their claims read once.
  private struct Held {
    var tokens: StoredSession
    var identity: DirectIdentity?
    var idClaims: IDTokenClaims?
    var accessClaims: AccessTokenClaims?

    init(_ tokens: StoredSession, identity: DirectIdentity? = nil) {
      self.tokens = tokens
      self.identity = identity
      idClaims = tokens.idToken.flatMap { try? IDTokenClaims(values: JWT.claims(of: $0)) }
      accessClaims = try? AccessTokenClaims(values: JWT.claims(of: tokens.accessToken))
    }
  }

  init(
    apiOrigin: String,
    store: sending any TokenStore,
    pendingWipe: any PendingWipe = MemoryPendingWipe(),
    refresher: any SessionRefresher,
    persistence: SessionPersistence = .tokens,
    transport: any HTTPTransport,
    clock: SessionClock,
    onSessionEnd: (@Sendable (CanopyError) -> Void)?
  ) {
    self.apiOrigin = apiOrigin
    self.store = store
    self.pendingWipe = pendingWipe
    self.refresher = refresher
    self.persistence = persistence
    self.transport = transport
    self.clock = clock
    self.onSessionEnd = onSessionEnd
  }

  // MARK: - Reading the session

  var isSignedIn: Bool { held != nil }
  var idClaims: IDTokenClaims? { held?.idClaims }
  var accessClaims: AccessTokenClaims? { held?.accessClaims }
  /// The signed-in person, for a Direct API session.
  var identity: DirectIdentity? { held?.identity }
  /// The refresh token in the store, whether or not a session is held (the Direct API).
  var refreshTokenStored: String? { held?.tokens.refreshToken ?? storedRefreshToken }
  /// Which session is held: it changes whenever one is opened or ends, and not on a refresh.
  var mark: Int { epoch }
  /// How many times a session has ended, for `open(with:ifEndings:)`.
  var endings: Int { endingCount }
  /// The tokens held now, for signing out.
  var tokens: StoredSession? { held?.tokens }

  /// Note a call from the app, read the stored session first if nothing has yet, and write the
  /// tokens held again if the last write failed.
  func receiveCall() throws {
    callsReceived += 1
    try restore()
    retryOwedWrite()
  }

  /// Note a sign-out from the app, and read the stored session first if nothing has yet. A store
  /// that cannot be read is no reason to keep the person signed in: the sign-out goes on, and
  /// its deletion is owed if it fails too.
  func receiveSignOut() {
    callsReceived += 1
    try? restore()
  }

  /// Read the stored session, once. A value that cannot be decoded is removed and counts as no
  /// session; a store that cannot be read throws and leaves the session unread. While a deletion
  /// is owed, the store is not read: the deletion is tried again, and nobody is signed in.
  func restore() throws {
    if restored {
      return
    }

    if isWipeOwed() {
      restored = true
      wipe()
      setSnapshot(.signedOut, error: nil)

      return
    }

    let data = try store.read()

    restored = true

    if persistence == .refreshToken {
      if let data, let stored = try? JSONDecoder().decode(StoredRefreshToken.self, from: data) {
        // Nothing is held until `resume()` trades it: the status stays loading until then.
        storedRefreshToken = stored.refreshToken
      } else {
        if data != nil {
          wipe()
        }

        setSnapshot(.signedOut, error: nil)
      }

      return
    }

    if let data, let tokens = try? JSONDecoder().decode(StoredSession.self, from: data) {
      held = Held(tokens)
      setSnapshot(.signedIn, error: nil)
    } else {
      if data != nil {
        wipe()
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

  /// A Direct API sign-in finished: its tokens replace whatever session was held. Throws
  /// `sessionChanged`, keeping nothing, when a session ended since `endings` was read before the
  /// request: an answer that arrives after a sign-out, or after every session was ended, is not
  /// kept.
  func open(with issued: IssuedTokens, ifEndings expected: Int) throws {
    guard endingCount == expected else {
      throw CanopyError.sessionChanged
    }

    restored = true
    epoch += 1
    stepUp = nil
    keep(issued, previous: nil)
  }

  /// Restore a Direct API session when the app starts: return the person held, or trade the
  /// stored refresh token once. `nil` when nobody is signed in: nothing stored, or the API
  /// refused the token, which ends nothing, as no session was open. A refresh that could not
  /// finish throws and settles nothing.
  func resume() async throws -> DirectIdentity? {
    if let held {
      return held.identity
    }

    guard storedRefreshToken != nil else {
      setSnapshot(.signedOut, error: nil)

      return nil
    }

    do {
      try await refresh()
    } catch let error as CanopyError {
      // A sign-in or sign-out settled the session while the refresh was answered: what it
      // settled on stands, read below.
      if error != .sessionChanged {
        if error.endsSession {
          return nil
        }

        throw error
      }
    }

    return held?.identity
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
  /// return the tokens it held, in the same step, so nothing refreshed in between is missed: a
  /// refresh still in flight keeps nothing when it is answered, and its tokens are discarded.
  /// `wipeFailure` is the store's error when it could not delete the session; the deletion is
  /// then owed.
  func signOut() -> (tokens: StoredSession?, wipeFailure: (any Error)?) {
    let tokens = held?.tokens

    signOutCount += 1

    return (tokens, ended(error: nil))
  }

  /// The person signed out of a Direct API session: forget it, and return its access token and
  /// the refresh token in the store, in the same step, with the store's error when it could not
  /// delete the session.
  func signOutDirect() -> (accessToken: String?, refreshToken: String?, wipeFailure: (any Error)?) {
    let accessToken = held?.tokens.accessToken
    let refreshToken = refreshTokenStored

    signOutCount += 1

    return (accessToken, refreshToken, ended(error: nil))
  }

  /// Every session of the person was ended, this one with them, or the API said this one is
  /// over: end it and report it once.
  func endOnItsOwn(_ error: CanopyError) {
    endedOnItsOwn(error)
  }

  // MARK: - Step-up

  /// Hold a step-up proof, when the session it was asked in is still the one held.
  func holdStepUp(_ proof: StepUpToken, ifMark expected: Int) throws {
    guard held != nil, epoch == expected else {
      throw CanopyError.sessionChanged
    }

    stepUp = proof
  }

  /// Whether a step-up proof stands now; one past its expiry is dropped.
  var holdsStepUp: Bool {
    currentStepUp() != nil
  }

  func clearStepUp() {
    stepUp = nil
  }

  private func currentStepUp() -> String? {
    if let stepUp, clock.now() < stepUp.expiresAt {
      return stepUp.token
    }

    stepUp = nil

    return nil
  }

  // MARK: - Calls to the person's own routes

  /// `authorizedSend`, as a call from the app.
  func callAuthorized(_ request: HTTPRequest, stepUp: Bool) async throws -> HTTPResponse {
    try receiveCall()

    return try await authorizedSend(request, stepUp: stepUp)
  }

  /// Keep the held person in step with a profile the API answered: the name after a rename, the
  /// address after an email change.
  func follow(_ identity: DirectIdentity) {
    guard let current = held, current.identity?.id == identity.id, current.identity != identity
    else {
      return
    }

    held?.identity = identity
    setSnapshot(.signedIn, error: snapshot.error)
  }

  /// One call to the signed-in person's own routes: the access token as the bearer (refreshed
  /// first when it is within the leeway of expiring), and the step-up proof while one stands
  /// when `stepUp` says the route reads it. A refusal saying the session is over ends the session
  /// here too, once. Throws `login_required`, sending nothing, when nobody is signed in.
  func authorizedSend(_ request: HTTPRequest, stepUp: Bool) async throws -> HTTPResponse {
    guard let token = try await accessToken() else {
      throw CanopyError.notSignedIn
    }

    let asked = epoch
    var request = request

    request.headers["Authorization"] = "Bearer \(token)"

    if stepUp, let proof = currentStepUp() {
      request.headers["x-mfa-step-up-token"] = proof
    }

    let response = try await HTTPReading.send(request, over: transport)

    guard response.isSuccess else {
      let error = HTTPReading.apiRefusal(
        response, body: try HTTPReading.json(of: response, from: request.url))

      if let code = error.code, Self.sessionOverCodes.contains(code), epoch == asked, held != nil {
        endedOnItsOwn(error)
      }

      throw error
    }

    return response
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

  /// Wait for a refresh already in flight to settle, whatever it answers. Starts none.
  func refreshSettled() async {
    if let refreshing {
      _ = try? await refreshing.value
    }
  }

  private func performRefresh() async throws {
    let current = held
    let refreshToken: String

    if let current {
      guard let token = current.tokens.refreshToken else {
        endedOnItsOwn(.noRefreshToken)

        throw CanopyError.noRefreshToken
      }

      refreshToken = token
    } else if let stored = storedRefreshToken {
      refreshToken = stored
    } else {
      throw CanopyError.noRefreshToken
    }

    let askedIn = epoch
    let endingsAsked = endingCount
    let issued: IssuedTokens

    do {
      issued = try await refresher.refresh(using: refreshToken)
    } catch let failure as RefreshFailure {
      guard epoch == askedIn else {
        throw CanopyError.sessionChanged
      }

      // With no session open (a stored refresh token not yet traded), a refusal forgets the
      // token and reports nothing: no session ended.
      switch failure {
      case .answered(let error):
        if error.endsSession {
          if current == nil {
            ended(error: nil)
          } else {
            endedOnItsOwn(error)
          }
        }

        throw error
      case .unusable(let error):
        if current == nil {
          ended(error: nil)
        } else {
          endedOnItsOwn(error)
        }

        throw error
      case .notSent(let error):
        throw error
      }
    }

    guard epoch == askedIn else {
      // The session was replaced or ended while this was answered, and keeps nothing of it.
      // Only when it ended (a sign-out, or the session ending on its own) is what it issued
      // discarded, as a late sign-in answer is: nobody holds that session any more. A session
      // only replaced, such as by an organization switch, may be the same Canopy session, so
      // nothing is discarded that would end it.
      if endingCount != endingsAsked {
        await refresher.discard(issued)
      }

      throw CanopyError.sessionChanged
    }

    keep(issued, previous: current, storedRefreshToken: refreshToken)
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

  private func keep(
    _ issued: IssuedTokens, previous: Held?, storedRefreshToken stored: String? = nil
  ) {
    let tokens = StoredSession(
      accessToken: issued.accessToken,
      refreshToken: issued.refreshToken ?? previous?.tokens.refreshToken ?? stored,
      idToken: issued.idToken ?? previous?.tokens.idToken,
      expiresAt: clock.now().addingTimeInterval(issued.expiresIn)
    )
    let identity = issued.identity ?? previous?.identity

    // A proof earned as one person does not stand for another.
    if let previous, previous.identity?.id != identity?.id {
      stepUp = nil
    }

    held = Held(tokens, identity: identity)
    storedRefreshToken = nil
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

  /// Nobody is signed in, and nothing held stands. Returns the store's error when it could not
  /// delete the session.
  @discardableResult
  private func ended(error: CanopyError?) -> (any Error)? {
    held = nil
    storedRefreshToken = nil
    stepUp = nil
    restored = true
    epoch += 1
    endingCount += 1

    let failure = wipe()

    clearHeldAnswers()
    setSnapshot(.signedOut, error: error)

    return failure
  }

  /// Delete the stored session. When the store cannot, the deletion is owed: noted outside the
  /// store, so no later launch restores the session, and tried again before the store is next
  /// read or written. Returns the store's error.
  @discardableResult
  private func wipe() -> (any Error)? {
    writeOwed = false

    do {
      try store.delete()
    } catch {
      if wipeOwed != true {
        pendingWipe.owe()
      }

      wipeOwed = true

      return error
    }

    settleWipe()

    return nil
  }

  /// Whether a deletion is owed, from this launch or an earlier one.
  private func isWipeOwed() -> Bool {
    if let wipeOwed {
      return wipeOwed
    }

    let owed = pendingWipe.isOwed

    wipeOwed = owed

    return owed
  }

  /// Nothing is owed any more: the store was emptied, or a newer session written over it.
  private func settleWipe() {
    if isWipeOwed() {
      pendingWipe.settle()
    }

    wipeOwed = false
  }

  /// Write the tokens held again, once per call, when the last write failed.
  private func retryOwedWrite() {
    if writeOwed, let held {
      persist(held.tokens)
    }
  }

  /// Keep `tokens` in the store, after any deletion owed. A store that cannot be written keeps
  /// the session for this launch, and the write is tried again at the next call and the next
  /// refresh. Should the app quit first, the next launch reads the tokens written last: after a
  /// refresh that rotated the refresh token, that one is spent, so Canopy refuses it and the
  /// session ends then (a Hosted Login session calls `onSessionEnd`; a Direct API `start()`
  /// answers signed out).
  private func persist(_ tokens: StoredSession) {
    if isWipeOwed() {
      wipe()
    }

    let data: Data?

    switch persistence {
    case .tokens:
      data = try? JSONEncoder().encode(tokens)
    case .refreshToken:
      guard let refreshToken = tokens.refreshToken else {
        wipe()

        return
      }

      data = try? JSONEncoder().encode(StoredRefreshToken(refreshToken: refreshToken))
    }

    guard let data else {
      return
    }

    do {
      try store.write(data)
      writeOwed = false
      settleWipe()
    } catch {
      writeOwed = true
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
      identity: status == .signedIn ? held?.identity : nil,
      error: error
    )
    emit()
  }
}
