// GENERATED FILE: do not edit.
//
// Produced by `swift run --package-path Tools generate` from Canopy's published OpenAPI
// document, for the schemas listed in Tools/sources.json and every schema they refer to.
// Edit the API, not this file: `swift run --package-path Tools generate --check` fails when
// it is stale, so a hand edit is reverted by the next run.
//
// Source: https://canopy-io.com/openapi/oauth.json

/// The OpenAPI schema `OpenIdConfigurationResponseDto`.
struct OpenIdConfigurationResponse: Codable, Equatable, Sendable {
  let issuer: String
  let authorizationEndpoint: String
  let tokenEndpoint: String
  let userinfoEndpoint: String
  let jwksURI: String
  let revocationEndpoint: String
  let endSessionEndpoint: String
  let backchannelLogoutSupported: Bool
  let backchannelLogoutSessionSupported: Bool
  let responseTypesSupported: [String]
  let grantTypesSupported: [String]
  let subjectTypesSupported: [String]
  let idTokenSigningAlgValuesSupported: [String]
  let scopesSupported: [String]
  let codeChallengeMethodsSupported: [String]
  /// How a caller authenticates at the token endpoint. `private_key_jwt` is an AI agent's client
  /// assertion, signed by one of its key credentials; an OAuth client uses a secret method, or
  /// `none` when it is public.
  let tokenEndpointAuthMethodsSupported: [String]
  /// The algorithms a `private_key_jwt` client assertion may be signed with.
  let tokenEndpointAuthSigningAlgValuesSupported: [String]
  let revocationEndpointAuthMethodsSupported: [String]
  /// The languages the hosted pages are written in, which `ui_locales` on the authorization
  /// endpoint may name.
  let uiLocalesSupported: [String]

  enum CodingKeys: String, CodingKey {
    case issuer
    case authorizationEndpoint = "authorization_endpoint"
    case tokenEndpoint = "token_endpoint"
    case userinfoEndpoint = "userinfo_endpoint"
    case jwksURI = "jwks_uri"
    case revocationEndpoint = "revocation_endpoint"
    case endSessionEndpoint = "end_session_endpoint"
    case backchannelLogoutSupported = "backchannel_logout_supported"
    case backchannelLogoutSessionSupported = "backchannel_logout_session_supported"
    case responseTypesSupported = "response_types_supported"
    case grantTypesSupported = "grant_types_supported"
    case subjectTypesSupported = "subject_types_supported"
    case idTokenSigningAlgValuesSupported = "id_token_signing_alg_values_supported"
    case scopesSupported = "scopes_supported"
    case codeChallengeMethodsSupported = "code_challenge_methods_supported"
    case tokenEndpointAuthMethodsSupported = "token_endpoint_auth_methods_supported"
    case tokenEndpointAuthSigningAlgValuesSupported =
      "token_endpoint_auth_signing_alg_values_supported"
    case revocationEndpointAuthMethodsSupported = "revocation_endpoint_auth_methods_supported"
    case uiLocalesSupported = "ui_locales_supported"
  }
}

/// The OpenAPI schema `OAuthTokenResponseDto`.
struct OAuthTokenResponse: Codable, Equatable, Sendable {
  /// Access token (RS256 JWT)
  let accessToken: String
  /// OpenID Connect ID token. Issued on the `authorization_code` grant only.
  let idToken: String?
  let tokenType: String
  /// Access token lifetime in seconds
  let expiresIn: Int
  /// Refresh token. Rotates on every use: the one presented stops working. Not issued on the
  /// `client_credentials` grant or a token exchange.
  let refreshToken: String?
  /// The type of token issued, on a token exchange only (RFC 8693): always
  /// `urn:ietf:params:oauth:token-type:access_token`.
  let issuedTokenType: String?
  /// The scopes the tokens were granted, space-separated (RFC 6749 §5.1). On a refresh it can be
  /// narrower than the original grant: a scope taken off the client since is not carried into the
  /// new pair.
  let scope: String

  enum CodingKeys: String, CodingKey {
    case accessToken = "access_token"
    case idToken = "id_token"
    case tokenType = "token_type"
    case expiresIn = "expires_in"
    case refreshToken = "refresh_token"
    case issuedTokenType = "issued_token_type"
    case scope
  }
}

/// The OpenAPI schema `OAuthErrorResponseDto`.
struct OAuthErrorResponse: Codable, Equatable, Sendable {
  let error: String
  let errorDescription: String

  enum CodingKeys: String, CodingKey {
    case error
    case errorDescription = "error_description"
  }
}
