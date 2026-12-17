# Changelog

Every change to the `Canopy` package that reaches an app installing it is
recorded here, in the [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
style. Versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html);
while the major version is 0, a minor version may change what callers write.

Each released version's section is the body of its GitHub Release, verbatim.

## [Unreleased]

## [0.5.0] - 2026-12-17

### Changed

- The SDK no longer follows a redirect. When Canopy's address answers with
  one, the call throws `CanopyError.unreachable`, whose `reason` names the
  origin the redirect pointed to (never its path or query) and asks you to set
  the `issuer` or `baseURL` to that final address. Before, a redirect was
  followed, and a request's body and headers, such as a refresh token or a
  step-up proof, went to the address it named. A refresh that meets a
  redirect keeps the session. If your `issuer` or `baseURL` is an address
  that redirects, set it to the final address.
- `signOut()` on `CanopyClient` forgets the session first. With no network
  the person is now signed out of the app; before, `signOut()` threw before
  forgetting anything and the person stayed signed in. It throws
  `unreachable` when the discovery document cannot be read, or when the
  revocation gets no answer and the sheet is closed before it comes back on
  `postLogoutRedirectURI`, as the session may still stand at Canopy. Without
  a `postLogoutRedirectURI`, closing the sheet is how it ends, so the app
  cannot be told whether Canopy ended the session. A refresh still under way
  when the person signs out has the refresh token it was issued revoked, on
  `CanopyClient` and `CanopyDirectClient` alike.
- `signOut()` on either client signs the person out even when the Keychain
  cannot be read or cannot delete the session. When the deletion fails,
  `signOut()` throws the store's error (`KeychainTokenStore.Failure`) once
  every other step is done, the deletion is tried again before the Keychain
  is next read or written, and the next launch starts signed out rather than
  restoring the session the person ended. Before, the failure was silent and
  the next launch restored the session.

### Fixed

- `CanopyDirectClient`'s single sign-on and social sign-in are bound to the
  app that started them. Each start now carries a PKCE challenge, and only
  the verifier the client keeps with it can finish the sign-in, so another
  app that claims the same custom URL scheme and receives the return cannot
  sign in with it. Nothing you write changes. A sign-in started by an earlier
  version and still waiting for its return when the app updates is answered
  with `state_mismatch`; the person starts it again.
- A `Retry-After` of more than a day is read as one day. A huge value, such
  as `1e300`, no longer stops the app when the sign-in form says how many
  minutes to wait.
- When the Keychain cannot save a refreshed session, the write is tried again
  at the next call and the next refresh. Before, it was not tried again, and
  the next launch could find a refresh token Canopy had already replaced,
  which ends the session.
- In `CanopyUI`, recovery codes and an authenticator app's key are hidden
  while the app is not active, so the picture of the screen iOS keeps for
  the app switcher no longer shows them, and are marked privacy sensitive.
  The screen does not move when they are hidden, and screenshots still show
  them.
- In `CanopyUI`, **Copy** puts recovery codes and an authenticator app's key
  on this device's pasteboard only, so they no longer reach the person's
  other devices through Universal Clipboard, and the pasteboard forgets them
  after ten minutes.
- In `CanopyUI`, the account form keeps showing that the session ended once
  it has. Before, a request still out when the session ended, such as new
  recovery codes or a save, could show the signed-out person's account again
  when it answered, the new recovery codes included.

## [0.4.1] - 2026-12-16

### Fixed

- In `CanopyUI`, turning the phone while a field has focus no longer stops the
  app answering. On a screen with a sentence and its link under a rule (such
  as **Don't have an account? Create an account**), a row of buttons, the
  line naming who is signed in with its link, or a title with badges, the
  turn could hold the app at full use of the processor until it was quit.
  These parts still go from one line to two where one is too narrow.
- In `CanopyUI`, after the phone turns with the keyboard up, the focused field
  and the button its Return presses come back into view, where they fit, once
  the keyboard has risen again, rather than the field standing half under it
  until a character is typed.
- In `CanopyUI`, an alert's title, its message and the message's wrapped lines
  are evenly spaced. Before, the message sat closer to the title than its own
  lines did to each other. The ways to verify a sign-in take the theme's line
  height too, as they do on the web, so each row is a little taller.
- In `CanopyUI`, the account form names a new authenticator app
  **Authenticator app** and a new security key **Security key** in **Name
  this method**, in the language shown, as setting one up during sign-in
  does, so the person may keep the name or change it. A passkey's name still
  starts empty.
- In `CanopyUI`, the account form's **Discard** and **Save** stay in reach
  while **Profile** has changes to save: where the save bar's place is below
  the room the screen shows, the bar is drawn at the foot of that room, above
  the keyboard while it is up, with the focused field above it, and goes back
  to its place once the changes are saved or discarded. Where the bar would
  take more than half the room, at the largest text sizes or in landscape on
  a small phone, it stays in its place and is reached by scrolling.
- The sign-in form no longer puts focus in **Work email** when it opens the
  single sign-on step with the address already filled in, as it does when
  leaving **Email** finds an organization that signs in with single sign-on
  only. No field takes the keyboard then, so a password typed straight after
  the address is never entered, and shown, in that plain-text field.
- In `CanopyUI`, the focused field stays above the keyboard. The form scrolls
  so the field, its error and the button its Return presses all show where
  they fit, and the error banner at the top of the form where the screen
  shows its error there. Where they do not fit (the largest text sizes,
  landscape on a small phone), the box being typed in and its error show,
  and a text area keeps its cursor line in view. The buttons in a row of
  actions, such as **Update password**, count as the field's button too.
- In `CanopyUI`, the first and last name fields keep focus, and the keyboard,
  when the phone turns.
- In `CanopyUI`, at the accessibility text sizes the method picker and the
  tabs wrap by whole words with the icon above the words, badges wrap rather
  than push the page past the screen's edge, and the unsaved-change dot sits
  on the first line of its note.
- `CanopyDirectClient`'s `listSessions`, `revokeOtherSessions`,
  `revokeAllSessions`, `listTrustedDevices` and `revokeAllTrustedDevices` are
  described as covering the person's sessions and remembered devices in the
  client's Environment, as Canopy does; their sessions in the Account's other
  Environments go on. `revokeAllSessions` ends the session here with the
  message "Every session in this Environment was ended, this one with them."

## [0.4.0] - 2026-12-09

### Added

- Every request carries a `User-Agent` naming the app, the device and the
  SDK, `<app name>/<app version> (<device>; <system> <system version>)
  Canopy-iOS/<SDK version>`, so the sessions and remembered devices
  `CanopyDirectClient` signs in are named for the device ("iOS" on an
  iPhone) rather than as an unknown device.
- `CanopyUI`, a second library in the package: the sign-in and sign-up form
  drawn with the platform's own views in the Environment's look and wording,
  over a `CanopyDirectClient`. `CanopySignInView` in SwiftUI and
  `CanopySignInViewController` in UIKit cover signing in by password, emailed
  code, passkey (and from the email field's keyboard on iOS 16), single
  sign-on and social providers in the browser sheet, signing up, verifying the
  address, resetting the password, second factors and setting one up,
  recovery codes, profile answers and invitations, and solve the CAPTCHA on
  the device. `CanopySignInOptions` sets the language, the organization, the
  `returnURL` single sign-on and social sign-in need, and a Cancel control;
  `CanopyFormAppearance` lays the app's colors, corner radius, fonts and
  logo over the Environment's look; `onOutcome` reports `.signedIn`,
  `.cancelled` or `.failed`. Options and an `onOutcome` passed as the view is
  drawn again are the ones used from then on. The branding's support, terms and privacy links
  and the attribution mark are drawn under the form; only its notice and
  footer content are not. An app that draws its own form leaves the library
  out and compiles none of it.
- `CanopyAccountView` and `CanopyAccountViewController` in `CanopyUI`: the
  account form for the person signed in on a `CanopyDirectClient`, drawn like
  the sign-in form. It shows the security settings and the profile, and
  changes the password or sets a first one, changes the address with the
  code emailed to it, adds and removes sign-in passkeys, authenticator apps
  and security keys, makes new recovery codes, links and unlinks social
  accounts, signs out other sessions or every one, and stops trusting
  devices, asking the person to prove it's them first as the hosted pages
  do. `CanopyAccountOptions` sets the language, the screen it opens on, the
  `returnURL` linking comes back to and `onScreenChange`; `onOutcome` reports
  `.sessionEnded` or `.signedOutEverywhere`. Options and an `onOutcome` passed
  as the view is drawn again are the ones used from then on. When Canopy
  answers that passkeys cannot run for the app, every passkey and security
  key control is withdrawn; closing the browser sheet while linking leaves
  the person on the screen to prove it's them again; names and key names are
  sent without the spaces and line breaks around them.
- `CanopyDirectClient`, for an app that draws its own sign-in form and signs
  people in through Canopy's Direct API with a publishable key marked native.
  It signs in with a password, an emailed code, single sign-on, a social
  provider or an invitation, takes each next step (`SignInStep`: a second
  factor, a factor to enrol, profile answers, a verified address), and keeps
  the session in the same session layer as `CanopyClient`, with the refresh
  token in the Keychain. Signed in, it reads and changes the person's own
  account: profile, password, email, sessions, second factors, trusted
  devices, linked accounts, and the step-up a sensitive change asks for.
- `getConfig()`, `getText(language:form:)` and `getTheme()` on
  `CanopyDirectClient` read what a native form needs to look and read like the
  hosted one.
- `solveCaptcha()` answers Canopy's proof-of-work CAPTCHA on the device.
- Passkeys and security keys on `CanopyDirectClient`, through the system's
  prompt: `signInWithPasskey`, `verifyMfaWebAuthn` for a second factor,
  `enrollWebAuthn` for a sign-in that requires one, and, for the person
  signed in, `addSecurityKey`, `addSignInPasskey` and `stepUpWithPasskey`. A
  dismissed prompt throws `passkey_cancelled`, and a device that cannot run
  it `passkey_failed`. The app lists the Environment's passkey domain under
  its Associated Domains entitlement as `webcredentials:<domain>`.
- `DirectAuthConfig.nativePasskeysAvailable`, read through `getConfig()`, says
  whether an app holding the native key can run a passkey prompt in the
  Environment: it needs a relying party a phone app can use and an active
  OAuth client naming an iOS or Android app. While it is `false`, every
  passkey call throws `CanopyError.refused` with the code
  `auth.native_passkeys_unavailable` and status 403 before the system's
  prompt opens, and a second factor offers no `webauthn`, so hide the
  passkey buttons.
- `CanopyDirectClient` keeps the remembered device a second factor answered
  with `rememberDevice` gives it, in a Keychain item of its own apart from the
  session, and sends it with every password, emailed-code, passkey and single
  sign-on sign-in, so the second factor is skipped on this device. Signing
  out, the session ending and the app quitting leave it; it is forgotten when
  its time runs out, when a newer one replaces it, and when
  `revokeAllTrustedDevices()` succeeds.
- `CanopyError.signupFieldProblems` names each sign-up field a sign-up,
  profile completion, invitation or profile change refused, as
  `SignupFieldProblem`s.
- `RefusalDetails.effectiveTo`: when the access an invitation offered ended,
  as an ISO 8601 time, for an invitation refused with `invite.window_ended`.
- Public types for what the Direct API answers, such as `DirectIdentity`,
  `DirectAuthConfig`, `AccountProfile` and `AccountSession`, generated from
  Canopy's OpenAPI document, and `SignupAnswer` for a sign-up field's answer.

### Changed

- `CanopyError.refused` carries a fifth value, `details` (`RefusalDetails`),
  with what else a refusal named, such as the sign-up fields it refused. A
  `switch` or `if case` that binds `.refused` lists five values:
  `case .refused(let code, _, let status, _, _)`. Code that reads `code`,
  `status` and `retryAfterSeconds` is unchanged.
- `SessionSnapshot` carries `identity`, the person `CanopyDirectClient` last
  heard Canopy name. It is `nil` on `CanopyClient`.

### Fixed

- With `CanopyFormAppearance(accent:)`, the forms' main button's pressed fill,
  the secondary button's pressed fill and the selected and tinted panels are
  derived from the app's accent on the card in use, as Canopy derives them
  from the Environment's own color, rather than keeping the Environment's.
- In the forms, a button's, a link's and a method row's words wrap only
  between words: at the largest text sizes a word too wide for its button is
  drawn smaller, down to half its size, rather than broken across two lines
  ("Contin" over "ue"). Words that fit are drawn as before.
- In the forms, a heading's words (the screen's heading, a section's title, a
  setup step's title and the title over a list of problems) wrap only between
  words the same way, and the account form's Security and Profile tab labels
  stay whole on their one line, drawn as much smaller as they must be to fit,
  rather than stopping at half their size and being cut short with an
  ellipsis. The icon beside a tab's label keeps its size. At the default text
  size nothing changes.

## [0.3.0] - 2026-12-05

### Changed

- `SignInOptions.Prompt.none` is now `SignInOptions.Prompt.silent`. Written
  as `prompt: .none`, the old case read as Swift's own "no value" for an
  optional, so no `prompt` was sent and the sign-in form showed. Replace
  `SignInOptions.Prompt.none` with `.silent`; it still sends `prompt=none`.
  An app that wrote a bare `prompt: .none` keeps compiling and keeps showing
  the form: change it to `.silent` for a sign-in with no page.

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
