import AuthenticationServices
import Foundation

/// What a sign-in asks the hosted pages for, beyond the client's configuration.
public struct SignInOptions: Sendable, Equatable {
  /// Whether the hosted pages may skip the form.
  public enum Prompt: String, Sendable {
    /// Show the sign-in form whatever session the browser holds.
    case login
    /// Show no page: answer at once from the browser's Canopy session, or fail with an error
    /// whose `needsSignIn` is true. Sent as `prompt=none`; the case is not named `none` because
    /// `prompt: .none` on an optional is Swift's own "no value", which would send no prompt.
    case silent = "none"
  }

  /// Sent as `prompt` when set.
  public var prompt: Prompt?
  /// Sign straight into this organization, by its id. Signing in again with another
  /// organization is how the person switches organization: the answer replaces the session.
  public var organization: String?
  /// An email address to put in the sign-in form.
  public var loginHint: String?
  /// The languages to show the hosted pages in, most preferred first, as language tags separated
  /// by spaces (`"es fr"`): usually your app's own language. Sent as `ui_locales`.
  public var uiLocales: String?

  /// A sign-in with the given options; every one is optional.
  public init(
    prompt: Prompt? = nil,
    organization: String? = nil,
    loginHint: String? = nil,
    uiLocales: String? = nil
  ) {
    self.prompt = prompt
    self.organization = organization
    self.loginHint = loginHint
    self.uiLocales = uiLocales
  }
}

/// A client for a native app that signs people in through Canopy's hosted login, in the system
/// browser sheet, as a public OAuth client with PKCE.
///
/// The session is kept in the Keychain by default, so it survives the app quitting; the access
/// token is refreshed when it is about to expire, and the session ends on its own only when
/// Canopy refuses a refresh. Every method may be called from any task.
public final class CanopyClient: Sendable {
  /// The scopes asked for when none are given.
  public static let defaultScopes = ["openid", "profile", "email"]

  let session: Session
  let hostedLogin: HostedLogin

  /// A client for the public OAuth client `clientID` of the Environment whose issuer is `issuer`.
  ///
  /// - Parameters:
  ///   - issuer: The Environment's issuer (`https://auth.canopy-io.com/environments/<id>`) or
  ///     your custom auth domain. Endpoints are read from its discovery document.
  ///   - clientID: The public OAuth client's `client_id`. It has no secret.
  ///   - redirectURI: Registered on the client, exactly: a private-use scheme address such as
  ///     `com.example.app:/callback`, or an `https` address on a domain associated with the app,
  ///     which the browser sheet can return to only on iOS 17.4 and macOS 14.4 or later.
  ///   - scopes: Each must be registered on the client.
  ///   - postLogoutRedirectURI: Registered on the client as a post-logout redirect URL. Where
  ///     `signOut()` returns from; without one the person closes the signed-out page.
  ///   - tokenStore: Where the session is kept between launches. The client takes it over.
  ///     Defaults to the Keychain, under the service `com.canopy-io.session` and an account naming
  ///     the issuer and the client.
  ///   - presentationAnchor: The window the browser sheet is presented over. Defaults to the
  ///     app's key window.
  ///   - onSessionEnd: Called once when the session ends on its own: Canopy refused a refresh
  ///     because the session's lifetime ran out or it was revoked. A refresh that could not
  ///     finish (no answer, a server fault, a rate limit) ends nothing.
  public convenience init(
    issuer: URL,
    clientID: String,
    redirectURI: URL,
    scopes: [String] = CanopyClient.defaultScopes,
    postLogoutRedirectURI: URL? = nil,
    tokenStore: sending (any TokenStore)? = nil,
    presentationAnchor: (@MainActor @Sendable () -> ASPresentationAnchor)? = nil,
    onSessionEnd: (@Sendable (CanopyError) -> Void)? = nil
  ) {
    let configuration = HostedConfiguration(
      issuer: issuer,
      clientID: clientID,
      redirectURI: redirectURI,
      scopes: scopes,
      postLogoutRedirectURI: postLogoutRedirectURI
    )

    let account = "\(configuration.issuer) \(clientID)"

    self.init(
      configuration: configuration,
      store: tokenStore ?? KeychainTokenStore(service: "com.canopy-io.session", account: account),
      pendingWipe: FilePendingWipe(name: account),
      transport: URLSessionTransport(),
      authenticator: SystemWebAuthenticator(presentationAnchor: presentationAnchor),
      clock: .system,
      random: .system,
      onSessionEnd: onSessionEnd
    )
  }

  init(
    configuration: HostedConfiguration,
    store: sending any TokenStore,
    pendingWipe: any PendingWipe = MemoryPendingWipe(),
    transport: any HTTPTransport,
    authenticator: any WebAuthenticator,
    clock: SessionClock,
    random: RandomSource,
    onSessionEnd: (@Sendable (CanopyError) -> Void)?
  ) {
    let discovery = DiscoveryCache(issuer: configuration.issuer, transport: transport)
    let endpoint = TokenEndpoint(clientID: configuration.clientID, transport: transport)
    let session = Session(
      apiOrigin: configuration.apiOrigin,
      store: store,
      pendingWipe: pendingWipe,
      refresher: HostedRefresher(
        configuration: configuration,
        discovery: discovery,
        endpoint: endpoint,
        clock: clock
      ),
      transport: transport,
      clock: clock,
      onSessionEnd: onSessionEnd
    )

    self.session = session
    hostedLogin = HostedLogin(
      configuration: configuration,
      session: session,
      discovery: discovery,
      endpoint: endpoint,
      authenticator: authenticator,
      random: random,
      clock: clock
    )
  }

  // MARK: - Signing in and out

  /// Read the session kept from an earlier launch. Call it when the app launches: until it, or
  /// the first call that needs a token, has read the store, the snapshot's status is `loading`.
  /// Throws the store's error when it cannot be read, for example before the device's first
  /// unlock. A session the person signed out of whose deletion failed is never restored: it is
  /// deleted now, and the status is `signedOut`.
  public func restoreSession() async throws {
    try await session.restore()
  }

  /// Open Canopy's sign-in in the browser sheet, and keep the session its answer begins,
  /// replacing any session held.
  ///
  /// Throws `CancellationError` when the person closes the sheet; `CanopyError.refused` when
  /// Canopy refused (`error.needsSignIn` for a `prompt: .silent` sign-in that needs the person) or
  /// the answer failed its checks, which the snapshot's `error` then shows too;
  /// `CanopyError.unreachable` when Canopy could not be reached or its answer could not be read;
  /// and `CanopyError.refused` with the code `session_changed`, keeping nothing and revoking what
  /// was issued, when the person signed out while this sign-in was finishing.
  public func signIn(_ options: SignInOptions = SignInOptions()) async throws {
    try await hostedLogin.signIn(options)
  }

  /// Sign out of the app and of Canopy: forget the session, revoke its refresh token, then open
  /// Canopy's end-session page in the browser sheet with the ID token as the hint, so the next
  /// sign-in asks for the person again.
  ///
  /// The session is forgotten first, with no network and with a store that cannot be read, and
  /// stays forgotten whatever fails after: a refresh still in flight keeps nothing and has its
  /// refresh token revoked. Throws `CanopyError.unreachable` when the discovery document could
  /// not be read, or when the revocation got no answer and the sheet was closed before it came
  /// back on `postLogoutRedirectURI`: the session may still stand at Canopy. Without a
  /// `postLogoutRedirectURI`, closing the sheet is how it ends, so nothing tells whether Canopy
  /// ended the session. When the store could not delete the session, the deletion is tried again
  /// before the store is next read or written, the next launch starts signed out, and the
  /// store's error (`KeychainTokenStore.Failure`) is thrown once every other step is done.
  public func signOut() async throws {
    try await hostedLogin.signOut()
  }

  // MARK: - The session

  /// A current access token for `Authorization: Bearer`, refreshed first when it is within 60
  /// seconds of expiring. `nil` when nobody is signed in, or the session has ended. A refresh
  /// that could not finish (no answer, a server fault, a rate limit) throws its error and keeps
  /// the session, so the next call tries again. When a sign-in replaces the session while the
  /// refresh is out, the new session's token is returned.
  public func getAccessToken() async throws -> String? {
    try await session.callAccessToken()
  }

  /// Trade the refresh token for new tokens now. Concurrent calls share one request. A refresh
  /// Canopy refuses ends the session and calls `onSessionEnd`; one that could not finish throws
  /// and keeps the session. One answered after the session was signed out or replaced keeps
  /// nothing and throws `CanopyError.refused` with the code `session_changed`.
  public func refresh() async throws {
    try await session.callRefresh()
  }

  /// The session now. Read it again when `changes()` yields.
  public func getSnapshot() async -> SessionSnapshot {
    await session.snapshot
  }

  /// Whether tokens are held.
  public func isSignedIn() async -> Bool {
    await session.isSignedIn
  }

  /// The signed-in person's ID token claims, or `nil`.
  public func getClaims() async -> IDTokenClaims? {
    await session.idClaims
  }

  /// The current access token's claims, or `nil`. For display and gating only.
  public func getAccessTokenClaims() async -> AccessTokenClaims? {
    await session.accessClaims
  }

  /// Yields each time the session, a permission answer or the organizations change: a sign-in,
  /// a refresh, the end of the session, or an answer arriving. Read what you render again when
  /// it does. The stream ends when it is dropped.
  public func changes() async -> AsyncStream<Void> {
    await session.changes()
  }

  // MARK: - Permissions

  /// Whether the signed-in person holds `permission`: at `nodeID` (walking its ancestors), or
  /// anywhere in the Environment without one. For deciding what a screen shows; your API still
  /// authorizes every request.
  ///
  /// Answered from the access token when it can say, at once, else by the API. Every check asked
  /// within 8 milliseconds of the first, from any task, goes in one request, so the views of a
  /// screen share it; an answer is held until the token is refreshed, the organization changes
  /// or the person signs out. With nobody signed in the answer is `false`.
  public func checkPermission(_ permission: String, nodeID: String? = nil) async throws -> Bool {
    try await session.callCheckPermission(PermissionCheck(permission, nodeID: nodeID))
  }

  /// `checkPermission` for several checks at once, in one request, answered in their order.
  public func checkPermissions(_ checks: [PermissionCheck]) async throws -> [Bool] {
    try await session.callCheckPermissions(checks)
  }

  /// What is known about a check now, without asking for it: `loading` until an answer arrives.
  public func getPermissionState(_ permission: String, nodeID: String? = nil) async
    -> PermissionState
  {
    await session.permissionState(PermissionCheck(permission, nodeID: nodeID))
  }

  /// Every permission key the signed-in person holds anywhere in the Environment, held like a
  /// check. Empty when nobody is signed in.
  public func listPermissions() async throws -> [String] {
    try await session.callListPermissions()
  }

  // MARK: - Organizations

  /// The organizations the signed-in person belongs to, by name, for an organization switcher;
  /// empty when nobody is signed in. Read once and held, until the token is refreshed, the
  /// organization changes or the person signs out. To switch, sign in again with
  /// `SignInOptions(organization:)`.
  public func listOrganizations() async throws -> [Organization] {
    try await session.callListOrganizations()
  }

  /// What is known about the person's organizations now, without asking: `loading` until
  /// `listOrganizations()` answers.
  public func getOrganizationsState() async -> OrganizationsState {
    await session.organizations.state
  }
}
