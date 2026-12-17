import Foundation

extension CanopyDirectClient {
  // MARK: - Single sign-on

  /// Whether `email`'s domain signs in through an organization's identity provider, and the
  /// connection to send the person to.
  public func resolveSso(email: String) async throws -> SsoRoute {
    try await api.post(
      "sso/resolve",
      ResolveIdentitySso(publishableKey: configuration.publishableKey, email: email),
      answer: SsoRoute.self
    )
  }

  /// The address that starts a single sign-on through the connection `resolveSso` named. A fresh
  /// `state` is kept for its return, with `organization` (its id, to start the session inside
  /// it). Open the address in a browser sheet yourself, then pass the address it comes back to
  /// to `start(url:)`; or call `signInWithSso`, which does both.
  ///
  /// The start is bound to this client with PKCE: it carries a `code_challenge`, and the
  /// `code_verifier` kept with the `state` (in the Keychain, on this device only) is what
  /// redeems the return. Another app that claims the same custom URL scheme can receive the
  /// return, but cannot redeem it; it can still keep it from reaching your app. An `https`
  /// return address on a domain associated with your app (a universal link) cannot be claimed
  /// by another app, and is the stronger choice where the device supports it.
  ///
  /// - Parameters:
  ///   - returnURL: Where Canopy sends the person back: one of the Environment's SSO return URLs,
  ///     exactly, such as `com.example.app:/sso`.
  ///   - language: The language Canopy's pages are shown in; a person the sign-in creates keeps
  ///     it.
  public func ssoSignInURL(
    connectionID: String,
    type: SsoType,
    returnURL: URL,
    organization: String? = nil,
    language: String? = nil
  ) async throws -> URL {
    try await leave(
      "sso/\(Self.segment(type.rawValue))/\(Self.segment(connectionID))/start",
      returnURL: returnURL,
      organization: organization,
      language: language
    )
  }

  /// The address that starts a sign-in with a social provider, by its `slug` from the
  /// configuration's `socialProviders`, kept, bound with PKCE and finished as `ssoSignInURL`'s
  /// is.
  public func socialSignInURL(
    provider: String,
    returnURL: URL,
    organization: String? = nil,
    language: String? = nil
  ) async throws -> URL {
    try await leave(
      "social/\(Self.segment(provider))/start",
      returnURL: returnURL,
      organization: organization,
      language: language
    )
  }

  /// Sign in through an organization's identity provider in the browser sheet: open
  /// `ssoSignInURL`, then finish with `start(url:)`. Throws `CancellationError` when the person
  /// closes the sheet.
  public func signInWithSso(
    connectionID: String,
    type: SsoType,
    returnURL: URL,
    organization: String? = nil,
    language: String? = nil
  ) async throws -> DirectSignInResult {
    try await signInWithSso(
      connectionID: connectionID, type: type, returnURL: returnURL, organization: organization,
      language: language, anchor: nil)
  }

  /// `signInWithSso`, the sheet presented over `anchor`'s window, or the client's when `nil`.
  package func signInWithSso(
    connectionID: String,
    type: SsoType,
    returnURL: URL,
    organization: String?,
    language: String?,
    anchor: PresentationAnchor?
  ) async throws -> DirectSignInResult {
    let url = try await ssoSignInURL(
      connectionID: connectionID, type: type, returnURL: returnURL, organization: organization,
      language: language)

    return try await start(
      url: authenticator.authenticate(at: url, callback: returnURL, anchor: anchor))
  }

  /// Sign in with a social provider in the browser sheet: open `socialSignInURL`, then finish
  /// with `start(url:)`. Throws `CancellationError` when the person closes the sheet.
  public func signInWithSocial(
    provider: String,
    returnURL: URL,
    organization: String? = nil,
    language: String? = nil
  ) async throws -> DirectSignInResult {
    try await signInWithSocial(
      provider: provider, returnURL: returnURL, organization: organization, language: language,
      anchor: nil)
  }

  /// `signInWithSocial`, the sheet presented over `anchor`'s window, or the client's when `nil`.
  package func signInWithSocial(
    provider: String,
    returnURL: URL,
    organization: String?,
    language: String?,
    anchor: PresentationAnchor?
  ) async throws -> DirectSignInResult {
    let url = try await socialSignInURL(
      provider: provider, returnURL: returnURL, organization: organization, language: language)

    return try await start(
      url: authenticator.authenticate(at: url, callback: returnURL, anchor: anchor))
  }

  // MARK: - Linking a social account

  /// Start linking a social provider to the signed-in person and return the address to open. A
  /// person with a password sends it as `currentPassword`; one without gives a step-up first.
  /// The address comes back to `returnURL` (one of the Environment's SSO return URLs), which
  /// `start(url:)` finishes as `.linked`. It carries no PKCE challenge: the code it returns is
  /// claimed only with the signed-in person's own session.
  public func socialLinkURL(provider: String, returnURL: URL, currentPassword: String? = nil)
    async throws -> URL
  {
    let state = random.randomString()
    let answer = try await own(
      "POST",
      "social-links/\(Self.segment(provider))/start",
      body: IdentitySocialLinkStart(
        returnURL: returnURL.absoluteString, state: state, currentPassword: currentPassword),
      stepUp: true,
      answer: IdentitySocialLinkStartResponse.self
    )

    guard let url = URL(string: answer.authorizationURL) else {
      throw CanopyError.unreachable(
        url: configuration.url("social-links"),
        reason: "The response could not be read: its authorization_url is not an address."
      )
    }

    try await pending.keep(
      PendingReturns.Pending(
        kind: .link, organization: nil, provider: provider, createdAt: clock.now()),
      for: state
    )

    return url
  }

  /// Link a social provider to the signed-in person in the browser sheet: open `socialLinkURL`,
  /// then finish with `start(url:)`. Throws `CancellationError` when the person closes the sheet.
  public func linkSocialAccount(provider: String, returnURL: URL, currentPassword: String? = nil)
    async throws -> DirectSignInResult
  {
    let url = try await socialLinkURL(
      provider: provider, returnURL: returnURL, currentPassword: currentPassword)

    return try await start(url: authenticator.authenticate(at: url, callback: returnURL))
  }

  /// Claim a link's code for the person signed in, restoring the session first when none is
  /// held. An answer that arrives after the session ended is not reported as linked.
  func finishLink(_ code: String) async throws -> DirectSignInResult {
    if await session.identity == nil {
      _ = try await session.resume()
    }

    let mark = await session.mark

    do {
      let linked = try await own(
        "POST", "social-links/complete", body: IdentitySocialLinkComplete(linkCode: code),
        answer: LinkedAccount.self)

      guard await session.mark == mark else {
        throw CanopyError.sessionChanged
      }

      return .linked(linked)
    } catch let error as CanopyError {
      return .error(error)
    }
  }

  /// Keep a fresh `state` for a sign-in's return, with a fresh PKCE verifier, and the address
  /// that starts it, carrying the verifier's S256 challenge. Only the verifier redeems the
  /// return, so another app that receives it, by claiming the same custom scheme, cannot.
  private func leave(
    _ route: String, returnURL: URL, organization: String?, language: String?
  ) async throws -> URL {
    let state = random.randomString()
    let pkce = PKCE(random: random)
    var query = [
      ("publishable_key", configuration.publishableKey),
      ("return_url", returnURL.absoluteString),
      ("state", state),
      ("code_challenge", pkce.challenge),
    ]

    // An empty language would be refused at the start, so none is sent.
    if let language, !language.isEmpty {
      query.append(("language", language))
    }

    try await pending.keep(
      PendingReturns.Pending(
        kind: .signIn, organization: organization, provider: nil, createdAt: clock.now(),
        codeVerifier: pkce.verifier),
      for: state
    )

    return configuration.url(route, query: query)
  }
}
