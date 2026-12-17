import Foundation

/// A Hosted Login client's configuration, as the app gives it.
struct HostedConfiguration: Sendable {
  /// The issuer, without trailing slashes, so `…/env-1/` and `…/env-1` name the same place.
  let issuer: String
  let clientID: String
  let redirectURI: URL
  let scopes: [String]
  let postLogoutRedirectURI: URL?

  init(
    issuer: URL,
    clientID: String,
    redirectURI: URL,
    scopes: [String],
    postLogoutRedirectURI: URL?
  ) {
    var value = issuer.absoluteString

    while value.hasSuffix("/") {
      value.removeLast()
    }

    self.issuer = value
    self.clientID = clientID
    self.redirectURI = redirectURI
    self.scopes = scopes
    self.postLogoutRedirectURI = postLogoutRedirectURI
  }

  /// The API the permission and organization reads go to: the issuer's origin.
  var apiOrigin: String {
    guard let components = URLComponents(string: issuer), let scheme = components.scheme,
      let host = components.host
    else {
      return issuer
    }

    return "\(scheme)://\(host)" + (components.port.map { ":\($0)" } ?? "")
  }
}

/// The OAuth token and revocation endpoints, called as a public client: `client_id` in the form
/// and no secret.
struct TokenEndpoint: Sendable {
  let clientID: String
  let transport: any HTTPTransport

  /// POST `fields` to `url`, returning the successful answer. A refusal throws `refused` with
  /// the OAuth error or the API's code; no answer throws `unreachable`.
  func post(_ url: URL, _ fields: [(String, String)]) async throws -> HTTPResponse {
    var request = HTTPRequest(method: "POST", url: url)

    request.headers["Content-Type"] = "application/x-www-form-urlencoded"
    request.body = Data(FormEncoding.encode(fields + [("client_id", clientID)]).utf8)

    let response = try await HTTPReading.send(request, over: transport)
    let json = try HTTPReading.json(of: response, from: url)

    guard response.isSuccess else {
      throw HTTPReading.tokenRefusal(response, body: json)
    }

    return response
  }

  /// Ask for tokens, decoding the answer as the published token response.
  /// An answer with no access token, or an empty one, is an answer that could not be read.
  func tokens(at url: URL, _ fields: [(String, String)]) async throws -> OAuthTokenResponse {
    let response = try await post(url, fields)
    let tokens = try HTTPReading.decode(OAuthTokenResponse.self, from: response, url: url)

    guard !tokens.accessToken.isEmpty else {
      throw CanopyError.unreachable(
        url: url,
        reason: "The response could not be read: its access_token is empty."
      )
    }

    return tokens
  }
}

/// How a Hosted Login session refreshes: at the OAuth token endpoint, with the `refresh_token`
/// grant. An ID token the answer carries is checked as a sign-in's is, without a nonce.
struct HostedRefresher: SessionRefresher {
  let configuration: HostedConfiguration
  let discovery: DiscoveryCache
  let endpoint: TokenEndpoint
  let clock: SessionClock

  func refresh(using refreshToken: String) async throws -> IssuedTokens {
    let document: Discovery

    // Reading the discovery document is not the token endpoint's answer, so failing to read it
    // never ends the session.
    do {
      document = try await discovery.document()
    } catch {
      throw RefreshFailure.notSent(canopyError(error))
    }

    let answer: OAuthTokenResponse

    do {
      answer = try await endpoint.tokens(
        at: document.tokenEndpoint,
        [("grant_type", "refresh_token"), ("refresh_token", refreshToken)]
      )
    } catch is CancellationError {
      throw CancellationError()
    } catch {
      throw RefreshFailure.answered(canopyError(error))
    }

    if let idToken = answer.idToken {
      do {
        _ = try IDTokenCheck.check(
          idToken,
          issuer: configuration.issuer,
          clientID: configuration.clientID,
          nonce: nil,
          now: clock.now()
        )
      } catch {
        throw RefreshFailure.unusable(canopyError(error))
      }
    }

    return IssuedTokens(
      accessToken: answer.accessToken,
      refreshToken: answer.refreshToken,
      idToken: answer.idToken,
      expiresIn: Double(answer.expiresIn)
    )
  }

  /// Revoke, at the revocation endpoint, the refresh token a refresh issued after its session
  /// ended.
  func discard(_ issued: IssuedTokens) async {
    guard let refreshToken = issued.refreshToken,
      let revocation = try? await discovery.document().revocationEndpoint
    else {
      return
    }

    _ = try? await endpoint.post(
      revocation,
      [("token", refreshToken), ("token_type_hint", "refresh_token")]
    )
  }
}

/// Signing in and out through Canopy's hosted pages in the system browser sheet, as a public
/// OAuth client with PKCE, over a `Session` that holds what the sign-in returns.
struct HostedLogin: Sendable {
  let configuration: HostedConfiguration
  let session: Session
  let discovery: DiscoveryCache
  let endpoint: TokenEndpoint
  let authenticator: any WebAuthenticator
  let random: RandomSource
  let clock: SessionClock

  /// Open the hosted sign-in, and keep the session its answer begins.
  func signIn(_ options: SignInOptions) async throws {
    let document: Discovery

    do {
      document = try await discovery.document()
    } catch {
      // Nothing was opened, but the sign-in is over: record it against the session really held,
      // as below.
      try? await session.restore()

      throw error
    }

    let pkce = PKCE(random: random)
    let state = random.randomString()
    let nonce = random.randomString()
    var query: [(String, String)] = [
      ("response_type", "code"),
      ("client_id", configuration.clientID),
      ("redirect_uri", configuration.redirectURI.absoluteString),
      ("scope", configuration.scopes.joined(separator: " ")),
      ("state", state),
      ("nonce", nonce),
      ("code_challenge", pkce.challenge),
      ("code_challenge_method", "S256"),
    ]

    if let prompt = options.prompt {
      query.append(("prompt", prompt.rawValue))
    }

    if let organization = options.organization, !organization.isEmpty {
      query.append(("organization", organization))
    }

    if let loginHint = options.loginHint, !loginHint.isEmpty {
      query.append(("login_hint", loginHint))
    }

    if let uiLocales = options.uiLocales, !uiLocales.isEmpty {
      query.append(("ui_locales", uiLocales))
    }

    let answer: Result<URL, any Error>

    do {
      answer = .success(
        try await authenticator.authenticate(
          at: Self.address(document.authorizationEndpoint, query),
          callback: configuration.redirectURI
        )
      )
    } catch {
      answer = .failure(error)
    }

    // The snapshot keeps its status while the sheet is open. Once it has returned, read the
    // stored session if nothing has, so whatever this sign-in ends in is recorded against the
    // session really held: a cancelled or refused sign-in then leaves a stored session signed in
    // rather than reporting signed out, and never leaves the status loading. A store that cannot
    // be read is not this sign-in's failure: its outcome is reported, and the read is tried again
    // by the next call that needs the session.
    try? await session.restore()

    try await finishSignIn(answer.get(), state: state, nonce: nonce, verifier: pkce.verifier)
  }

  /// Finish a sign-in from the address the sheet was sent back to: check `state` against this
  /// sign-in's, then exchange the code with the client id and the PKCE verifier.
  private func finishSignIn(_ answer: URL, state: String, nonce: String, verifier: String)
    async throws
  {
    let parameters = Self.queryParameters(of: answer)

    // An address carrying neither a code nor an error is no answer: the sheet closed without
    // one, as it does when the person closes it.
    guard parameters["state"] != nil, parameters["code"] != nil || parameters["error"] != nil
    else {
      throw CancellationError()
    }

    guard parameters["state"] == state else {
      throw await failed(
        .clientRefusal(
          "state_mismatch",
          "The response does not answer a sign-in this client started."
        )
      )
    }

    if let error = parameters["error"] {
      throw await failed(
        .refused(
          code: error,
          description: parameters["error_description"],
          status: nil,
          retryAfterSeconds: nil,
          details: nil
        )
      )
    }

    do {
      let document = try await discovery.document()
      // A sign-out after this point stands, and `begin` refuses to undo it. Anything else the
      // held session does meanwhile (a refresh, or ending on its own) is replaced by this
      // sign-in.
      let signOuts = await session.signOuts
      let tokens = try await endpoint.tokens(
        at: document.tokenEndpoint,
        [
          ("grant_type", "authorization_code"),
          ("code", parameters["code"] ?? ""),
          ("redirect_uri", configuration.redirectURI.absoluteString),
          ("code_verifier", verifier),
        ]
      )

      guard let idToken = tokens.idToken else {
        throw CanopyError.clientRefusal(
          "invalid_token",
          "The token response carried no ID token. Ask for the openid scope."
        )
      }

      _ = try IDTokenCheck.check(
        idToken,
        issuer: configuration.issuer,
        clientID: configuration.clientID,
        nonce: nonce,
        now: clock.now()
      )

      do {
        try await session.begin(
          with: IssuedTokens(
            accessToken: tokens.accessToken,
            refreshToken: tokens.refreshToken,
            idToken: idToken,
            expiresIn: Double(tokens.expiresIn)
          ),
          ifSignOuts: signOuts
        )
      } catch {
        // Nobody holds the grant this late answer issued: revoke it, as the sign-out did the one
        // it forgot. A failed revocation changes nothing.
        if let refreshToken = tokens.refreshToken, let revocation = document.revocationEndpoint {
          _ = try? await endpoint.post(
            revocation,
            [("token", refreshToken), ("token_type_hint", "refresh_token")]
          )
        }

        throw error
      }
    } catch let error as CanopyError {
      // A refusal is recorded on the snapshot; no answer at all leaves it as it was, and so does
      // a sign-out made under the exchange, whose snapshot is already the sign-out's.
      if case .refused = error, error != .sessionChanged {
        throw await failed(error)
      }

      throw error
    }
  }

  /// Sign out of the app and of Canopy: forget the session, revoke its refresh token, then open
  /// the end-session endpoint with the ID token as the hint. The session is forgotten first,
  /// whatever fails after: a later step's error is thrown once it has been forgotten, and the
  /// store's error, when it could not delete the session, once every step is done.
  func signOut() async throws {
    // A store that cannot be read is no reason to keep the person signed in: the session is
    // forgotten in memory all the same, and its deletion owed if that fails too.
    await session.receiveSignOut()

    // The tokens are taken as the session is forgotten, in one step. A refresh still in flight
    // keeps nothing when it is answered, and the session revokes the refresh token it issued.
    let (tokens, wipeFailure) = await session.signOut()
    let document = try await discovery.document()

    try await endAtCanopy(document, tokens: tokens)

    if let wipeFailure {
      throw wipeFailure
    }
  }

  /// Revoke the forgotten session's refresh token, then open the end-session endpoint with its
  /// ID token as the hint. A revocation that got no answer throws `unreachable` when nothing
  /// after it shows Canopy was told: there is no end-session endpoint, or the sheet was closed
  /// before it came back on the post-logout address. With no post-logout address, closing the
  /// sheet is how it ends, so nothing can be told from it.
  private func endAtCanopy(_ document: Discovery, tokens: StoredSession?) async throws {
    // Ending the session at Canopy below revokes this sign-in's refresh tokens too, so any
    // answer to the revocation, a refusal included, is enough; only no answer is kept.
    var unanswered: CanopyError?

    if let refreshToken = tokens?.refreshToken, let revocation = document.revocationEndpoint {
      do {
        _ = try await endpoint.post(
          revocation,
          [("token", refreshToken), ("token_type_hint", "refresh_token")]
        )
      } catch let error as CanopyError {
        if case .unreachable = error, !Task.isCancelled {
          unanswered = error
        }
      } catch {
        // A cancelled task is never reported as Canopy being unreachable.
      }
    }

    guard let endSession = document.endSessionEndpoint else {
      if let unanswered {
        throw unanswered
      }

      return
    }

    var query = [("client_id", configuration.clientID)]
    var state: String?

    if let idToken = tokens?.idToken {
      query.append(("id_token_hint", idToken))
    }

    if let postLogout = configuration.postLogoutRedirectURI {
      let value = random.randomString()

      state = value
      query.append(("post_logout_redirect_uri", postLogout.absoluteString))
      query.append(("state", value))
    }

    let answer: URL

    do {
      // With no post-logout address Canopy shows its signed-out page and sends the sheet
      // nowhere, so the person closes it; the redirect address only names the sheet's scheme.
      answer = try await authenticator.authenticate(
        at: Self.address(endSession, query),
        callback: configuration.postLogoutRedirectURI ?? configuration.redirectURI
      )
    } catch is CancellationError {
      if let unanswered, configuration.postLogoutRedirectURI != nil, !Task.isCancelled {
        throw unanswered
      }

      return
    }

    if let state, Self.queryParameters(of: answer)["state"] != state {
      throw CanopyError.clientRefusal(
        "state_mismatch",
        "The end-session answer does not answer the sign-out this client started."
      )
    }
  }

  private func failed(_ error: CanopyError) async -> CanopyError {
    await session.signInFailed(error)

    return error
  }

  static func address(_ endpoint: URL, _ query: [(String, String)]) -> URL {
    var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)

    components?.percentEncodedQuery = FormEncoding.encode(query)

    return components?.url ?? endpoint
  }

  /// The pairs in an answer's query, read as the form encoding the server writes them in: a
  /// `+` is a space, and a plus sign arrives as `%2B`. `URLComponents.queryItems` alone leaves
  /// every `+` in place.
  static func queryParameters(of url: URL) -> [String: String] {
    let components = URLComponents(url: url, resolvingAgainstBaseURL: false)

    var parameters: [String: String] = [:]

    for item in components?.percentEncodedQueryItems ?? [] {
      let name = formDecoded(item.name)

      if parameters[name] == nil, let value = item.value {
        parameters[name] = formDecoded(value)
      }
    }

    return parameters
  }

  private static func formDecoded(_ text: String) -> String {
    let spaced = text.replacingOccurrences(of: "+", with: " ")

    return spaced.removingPercentEncoding ?? spaced
  }
}
