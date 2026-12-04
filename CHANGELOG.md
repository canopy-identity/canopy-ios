# Changelog

Every change to the `Canopy` package that reaches an app installing it is
recorded here, in the [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
style. Versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html);
while the major version is 0, a minor version may change what callers write.

Each released version's section is the body of its GitHub Release, verbatim.

## [Unreleased]

## [0.2.2] - 2026-12-04

### Fixed

- A refusal's `error_description` reads as Canopy wrote it. The answer to a
  sign-in arrives form-encoded, with each space as a `+`, and the text was
  kept with the `+` signs in it ("Scope+not+allowed"). It is now decoded, and
  a real plus sign, sent as `%2B`, stays a plus sign. Nothing you write
  changes.

## [0.2.1] - 2026-12-03

### Changed

- The default Keychain service is `com.canopy-io.session`, named after
  Canopy's own domain; it was `io.canopy.session`. A session kept by 0.2.0 is
  not read, so `restoreSession()` finds none once and the person signs in
  again. Nothing you write changes. A `TokenStore` you supply is not affected.

## [0.2.0] - 2026-12-03

### Added

- `CanopyClient`: signs a person in through Canopy's hosted login in the system
  browser sheet, as a public OAuth client with PKCE, checking the answer's
  `state` and the ID token before keeping the session.
- The session is kept in the Keychain (`KeychainTokenStore`), or in any
  `TokenStore` you supply, and restored with `restoreSession()`. The access
  token is refreshed within 60 seconds of expiring, concurrent callers share one
  refresh, and `onSessionEnd` reports a session Canopy ended.
- `signOut()` revokes the refresh token and ends the Canopy session through its
  end-session endpoint. A sign-out made while a sign-in is finishing, or while
  a refresh is out, is never undone: `signIn()` and `refresh()` then throw
  `session_changed` and keep nothing (the late sign-in's refresh token is
  revoked), while `getAccessToken()` answers for whatever session is held by
  then.
- `checkPermission`, `checkPermissions`, `listPermissions` and
  `getPermissionState`, answered from the access token where it can say and
  otherwise by the API in batches of up to 100 checks. Every check asked within
  8 milliseconds of the first goes in the same request, so the views of one
  screen, each checking from its own `.task`, share one request.
- `listOrganizations()` and `getOrganizationsState()`, for an organization
  switcher; `SignInOptions(organization:)` switches.
- `getSnapshot()`, `getClaims()`, `getAccessTokenClaims()` and `changes()`, for
  rendering the session.
- `CanopyError`, carrying the error codes Canopy's other SDKs use.

## [0.1.0] - 2026-12-03

### Added

- The package skeleton: the `Canopy` library for iOS 15 and macOS 12, with
  `CanopySDK.version` as its only public declaration.
