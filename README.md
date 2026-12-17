# Canopy SDK for iOS

Sign people in to an iPhone app with [Canopy](https://canopy-io.com), through Canopy's hosted login in the system browser or a form of your own, keep their session in the Keychain, and decide what each screen shows from the person's permissions.

## Which package

- **A native iPhone app:** this package, the Swift package `Canopy`.
- **A native Android app:** the [Android SDK](https://github.com/canopy-identity/canopy-android), `com.canopy-io:canopy-android`.
- **A Flutter app:** the [Flutter plugin](https://github.com/canopy-identity/canopy-flutter), `canopy_flutter`, which is built on the iOS and Android SDKs.
- **A web app:** [`@canopy-io/browser`](https://www.npmjs.com/package/@canopy-io/browser), whose README names the package for each kind of web app.

## Install

Add the package by its repository address, `https://github.com/canopy-identity/canopy-ios`, at an exact version. In a `Package.swift`:

```swift
.package(url: "https://github.com/canopy-identity/canopy-ios", exact: "0.5.0")

// and in your target's dependencies:
.product(name: "Canopy", package: "canopy-ios")
// and, for the ready-made sign-in form:
.product(name: "CanopyUI", package: "canopy-ios")
```

In an Xcode project, add the same address with Xcode's Add Package Dependencies command and an exact version rule.

iOS 15 or later, and Swift 6 (Xcode 16 or later). The package has no dependencies, so installing it adds nothing else to your app.

## Hosted Login

The person signs in on Canopy's hosted pages in the system browser sheet (`ASWebAuthenticationSession`) and comes back to your app. The app is a **public** OAuth client: it has a client ID and nothing else to keep, PKCE binds each sign-in to the app that started it, and the answer's `state` and the ID token's issuer, audience, nonce and expiry are checked before anything is kept. The session is kept in the Keychain, readable after the device's first unlock and never moved to another device.

**Setup**

1. In the Developer Console, open **Access Control → Integrations → OAuth Clients** and click **Register OAuth Client**. Set **Client Type** to **Public**, give the client a **Name**, add your redirect address under **Redirect URIs** with **Add URI**, and click **Register**. Copy the **Client ID** the dialog shows; a public client has no secret.
2. Click the client's row to open its **OAuth Client Details** drawer, click **Edit client**, add your sign-out address under **Post-logout redirect URLs** with **Add URL**, and click **Save Changes**.
3. The drawer's **Credentials** show the **Issuer** to configure the app with. The SDK reads every other endpoint from its discovery document.

Each address is matched exactly. Use a private-use scheme in reverse-domain form, such as `com.example.app:/callback` and `com.example.app:/signed-out`, on a domain you control such as your app's bundle identifier, so no other app receives the answer; the scheme takes letters, digits, `+`, `-` and `.` only, so leave an underscore out of it. It needs no other setup: the browser sheet receives the answer on that scheme itself. An `https` address on a domain associated with your app works too, on iOS 17.4 and later.

**Example**

```swift
import Canopy

let canopy = CanopyClient(
  issuer: URL(string: "https://auth.canopy-io.com/environments/<environment_id>")!,
  clientID: "<public client_id>",
  redirectURI: URL(string: "com.example.app:/callback")!,
  postLogoutRedirectURI: URL(string: "com.example.app:/signed-out")!,
  onSessionEnd: { error in
    // The session ended on its own: show the sign-in screen.
  }
)

// At launch: read the session kept from the last run.
try await canopy.restoreSession()

// From your sign-in button.
do {
  try await canopy.signIn()
} catch is CancellationError {
  // The person closed the sheet: show the sign-in button again.
}

// From your sign-out button.
try await canopy.signOut()
```

Create one client when the app starts and keep it for the app's life. Every method may be called from any task.

**A reinstalled app starts signed in.** The session is a Keychain item, and so is the remembered device of a [Direct API](#direct-api) client. iOS keeps an app's Keychain items when the app is deleted, so an app installed again starts signed in as the person who used it last. An app that wants a fresh start on each install deletes them on its first launch, before it restores the session (`restoreSession()`, or `start()` on a Direct API client). The SDK keeps every item it writes under the Keychain service `com.canopy-io.session`, and deleting them needs no network:

```swift
import Security
import UIKit

/// Delete the session and remembered device a previous install left, once per install.
@MainActor
func forgetPreviousInstall() {
  let defaults = UserDefaults.standard
  let installed = "installedBefore"

  guard UIApplication.shared.isProtectedDataAvailable, !defaults.bool(forKey: installed) else {
    return
  }

  let query: [String: Any] = [
    kSecClass as String: kSecClassGenericPassword,
    kSecAttrService as String: "com.canopy-io.session",
    kSecUseDataProtectionKeychain as String: true,
  ]
  let status = SecItemDelete(query as CFDictionary)

  if status == errSecSuccess || status == errSecItemNotFound {
    defaults.set(true, forKey: installed)
  }
}
```

Read the marker only once protected data is available: before the device's first unlock, `UserDefaults` reads as empty, which would sign out a person who has used the app all along. An app launched in the background before that unlock calls it again from `applicationProtectedDataDidBecomeAvailable(_:)`, before it restores the session; the session cannot be read before then either. Added to an app people already have, it signs everyone out once, on the first launch of that update, since the marker is not there yet. Call it from the app, not from an app extension, which has its own `UserDefaults`. An app that passes its own `tokenStore` calls that store's `delete()` instead.

## API

**Client** (`CanopyClient`)

- `issuer` is the Environment's issuer, or your custom auth domain once one is active. `clientID` is the public client's **Client ID**. `redirectURI` and `postLogoutRedirectURI` are addresses registered on the client; without a `postLogoutRedirectURI`, the person closes Canopy's signed-out page themselves.
- `scopes` is `openid`, `profile` and `email` when left out, and each must be registered on the client. Ask for `permissions` too once the client holds it (it is added to a client's scopes through the API), so the access token can answer permission checks itself.
- `tokenStore` replaces the Keychain with a `TokenStore` of your own. `presentationAnchor` names the window the browser sheet opens over, the app's key window when left out.
- `onSessionEnd` is called once when the session ends on its own: Canopy refused a refresh (the session's lifetime ran out or it was revoked) or answered one with tokens that fail their checks. A refresh that could not finish (no answer, a server fault, a rate limit) ends nothing.

**Session**

- `restoreSession()` reads the session kept from the last run. Until it, or the first call that needs a token, has read the Keychain, the session's status is `loading`.
- `signIn(_:)` opens the hosted sign-in in the browser sheet. iOS first asks the person to allow your app to use the sign-in host to sign in, naming both; the sheet then opens over the app and closes by itself once the person has signed in. A sign-in replaces any session held.
- `signOut()` forgets the session, revokes its refresh token, then opens Canopy's end-session page in the browser sheet with the ID token as the hint, so the next sign-in asks for the person again. iOS asks the person to allow the sign-in host again first, and the sheet comes back to the app by itself on `postLogoutRedirectURI`. The session is forgotten first, so the person is signed out of the app even with no network. `signOut()` throws `unreachable` when the discovery document could not be read, or when the revocation got no answer and the sheet was closed before it came back on `postLogoutRedirectURI`; the session may then still stand at Canopy. Without a `postLogoutRedirectURI`, closing the sheet is how it ends, so the app cannot be told whether Canopy ended the session. Once the session is forgotten it stays forgotten, even when a later step fails, and a sign-in or a refresh that finishes after a sign-out keeps nothing, its refresh token revoked. When the Keychain cannot delete the session, `signOut()` throws the store's error once every other step is done; the deletion is tried again before the Keychain is next read or written, and the next launch starts signed out.
- `getAccessToken()` returns a current access token for your own API, or `nil` when nobody is signed in. It is refreshed when a call needs one that is about to expire, not on a timer, and calls made at the same time share one refresh. A refresh that could not finish throws its error and keeps the session, so the next call tries again. `refresh()` trades the refresh token for new tokens now.
- `getSnapshot()` gives the session now: its `status` (`loading`, `signedIn` or `signedOut`), the ID token's `claims` while signed in, and the `error` that ended the last sign-in or the session. `changes()` yields each time the session, a permission answer or the organizations change, so read what you render again when it does.

```swift
for await _ in await canopy.changes() {
  let snapshot = await canopy.getSnapshot()

  // snapshot.status is .loading, .signedIn or .signedOut, and
  // snapshot.claims?.email names the person who is signed in.
}

if let token = try await canopy.getAccessToken() {
  var request = URLRequest(url: URL(string: "https://api.example.com/projects")!)
  request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
}
```

**Claims**

- `getClaims()` reads the ID token's claims (`email`, `name`, `organizationID` and the rest), and `getAccessTokenClaims()` the access token's (`permissions`, `organizationID`, `organizationPermissions` and the rest), for display and gating only. `decode(_:)` on either reads custom claims into a `Decodable` type of your own.

**Organizations**

- `listOrganizations()` returns the organizations the signed-in person belongs to, for an organization switcher: each `Organization` carries its `id`, `name` and `slug` and the person's `roles` there. It is read once and held like a check, until the token is refreshed, the organization changes or the person signs out. `getOrganizationsState()` says what is held without asking.
- To switch, sign in again with the organization's id: the browser sheet opens again, and the answer replaces the session with one acting in that organization.

```swift
let organizations = try await canopy.listOrganizations()

// Switch to the organization the person picked.
try await canopy.signIn(SignInOptions(organization: organization.id))
```

**Sign-in options** (`SignInOptions`)

- `prompt: .login` shows the form even when the browser holds a Canopy session.
- `prompt: .silent` shows no sign-in page: it answers at once from the browser's Canopy session, or fails with an error whose `needsSignIn` is true, as it always does when an `organization` is given too. It is sent as `prompt=none`.
- `organization` signs straight into an organization, by its id. `loginHint` is an email address to put in the form. `uiLocales` is the languages to show the hosted pages in, most preferred first (`"es fr"`).

```swift
try await canopy.signIn(SignInOptions(prompt: .login))
```

## Direct API

When the app draws its own sign-in form, `CanopyDirectClient` signs the person in through Canopy's Direct API instead of the browser. It needs a publishable key marked native, which receives the refresh token in the response body ([Native & Mobile Apps](https://canopy-io.com/docs/authentication/native-apps) shows how to register one). The refresh token is kept in the Keychain, readable after the device's first unlock and never moved to another device; the access token is held in memory only. Like the Hosted Login session, it outlives the app being deleted: [A reinstalled app starts signed in](#hosted-login) says how to start afresh.

```swift
import Canopy

let canopy = CanopyDirectClient(
  publishableKey: "<native publishable key>",
  baseURL: URL(string: "https://auth.canopy-io.com")!,
  onSessionEnd: { error in
    // The session ended on its own: show the sign-in screen.
  }
)

// At launch: restore the session kept from the last run.
_ = try await canopy.start()

// From your sign-in form.
switch try await canopy.signInWithPassword(email: email, password: password) {
case .signedIn(let identity, _, _, _):
  print("Signed in as \(identity.email)")
case .mfaRequired(let challengeToken, _, _, _):
  // Ask for a code, then:
  _ = try await canopy.verifyMfaCode(challengeToken: challengeToken, factor: .totp, code: code)
case .mfaEnrollmentRequired, .profileCompletionRequired, .verifyEmail:
  break  // Show the step's screen.
}
```

**Drawing the form**

- `getConfig()` reads the Environment's sign-in methods, sign-up fields, languages and branding. `getText(language:form:)` reads the form's wording in a language, and `getTheme()` its colors, fonts and corner radius, so a native form can look like the hosted one. Each is read once and held, and asked again with its `ETag`.
- `solveCaptcha()` answers Canopy's proof-of-work CAPTCHA on the device and returns the `captchaToken` a sign-in, sign-up or emailed code takes when the configuration requires one. The work takes a moment, off the main actor; cancelling the task stops it.

**Signing in**

- Each step answers a `SignInStep`: `signedIn` once a session is open, or the next thing the person owes: `mfaRequired` (answer with `verifyMfaCode`, or `sendMfaEmailCode` first, or `verifyMfaWebAuthn` with a security key or passkey), `mfaEnrollmentRequired` (`enrollTotp`, or `enrollWebAuthn` for a new key), `profileCompletionRequired` (`completeProfile`) or `verifyEmail`. A refusal throws a `CanopyError`.
- `signInWithPassword`, `requestEmailCode` and `signInWithEmailCode`, `signInWithPasskey`, `signUp`, and `signInWithSsoRecoveryCode` start a sign-in. `organization` starts the session inside an organization, and `switchOrganization(_:)` moves a session into another.
- Single sign-on and social sign-in leave the app: `signInWithSso` and `signInWithSocial` open the browser sheet and finish the sign-in, answering a `DirectSignInResult`. To open the address yourself, `ssoSignInURL` and `socialSignInURL` return it, and `start(url:)` finishes the sign-in from the address the app is opened with. The `state` is checked either way, and each start is bound to the app with PKCE: the address carries a `code_challenge`, and only the `code_verifier` kept with the `state` (in the Keychain, on this device only, for a day at most) redeems the return. Another app that claims the same custom URL scheme can receive the return but cannot sign in with it, though it can still keep the return from reaching your app. An `https` return URL on a domain associated with your app (a universal link) cannot be claimed by another app, so it is the stronger return address where the device supports it. Linking a social account (`linkSocialAccount`) needs no challenge: its code is claimed only with the signed-in person's own session. `resolveSso(email:)` says whether an address signs in through single sign-on.
- A refused sign-up, profile completion, invitation or profile change names each field it refused in `signupFieldProblems`: the field's `key`, why (`code`, such as `required` or `tooLong`) and the limit it broke, so the form can mark each one.
- `verifyEmail`, `verifyEmailCode`, `resendVerificationEmail`, `requestPasswordReset`, `requestPasswordResetCode`, `resetPassword` and `resetPasswordWithCode` cover the email links and codes. `getInvitation` and `acceptInvitation` take an invitation.
- `signOut()` forgets the session, then asks Canopy to end it with the refresh token. Whatever Canopy answers, the person is signed out here; only no answer at all throws, since the session may still stand at Canopy. A refresh that finishes after the sign-out keeps nothing, and its session is ended at Canopy too. When the Keychain cannot read or delete the session, the person is signed out all the same and `signOut()` throws the store's error once Canopy has answered; the deletion is tried again before the Keychain is next read or written, and the next launch starts signed out.

**The remembered device.** When the person answers a second factor with `rememberDevice: true` (`verifyMfaCode`, `verifyMfaWebAuthn`), Canopy remembers the device for the Environment's trusted-device days, and the SDK keeps that remembered device for the app, in a Keychain item of its own apart from the session. It goes with every password, emailed-code, passkey and single sign-on sign-in, so the person is not asked for the second factor again; it is one per app, sent whoever signs in, and Canopy honours it only for the person it was given to. Signing out, the session ending and the app quitting leave it. It is forgotten when its time runs out, when a newer remembered device replaces it, and when `revokeAllTrustedDevices()` succeeds; revoking one device with `revokeTrustedDevice(id:)` forgets nothing here.

**Passkeys and security keys.** `signInWithPasskey`, `verifyMfaWebAuthn`, `enrollWebAuthn`, `addSecurityKey`, `addSignInPasskey` and `stepUpWithPasskey` open the system's prompt, which offers the person's passkeys and security keys together. The person dismissing it, or holding no key that answers, throws `passkey_cancelled`; a device that cannot run it throws `passkey_failed`. Passkeys saved in iCloud Keychain need iOS 16; on iOS 15 a security key is the key the person can use.

With the native key, Canopy runs each passkey call under the domain iOS trusts your app with, and accepts an answer only from your own apps:

- **Which domain.** The Environment's own **Relying-party id**, once its domain serves the files that name your apps and you turn on **Use this domain for passkeys in phone apps** beside it; otherwise its active custom auth domain, which serves those files itself. For the iOS app, the file is the domain's `/.well-known/apple-app-site-association`, naming the app under `webcredentials`; **Phone app files**, under the Environment's **Passkey relying party**, shows what to add to it. Add `webcredentials:<that domain>` to the app's Associated Domains entitlement too: without it, the system refuses every prompt and the call throws `passkey_failed`.
- **Which apps.** Fill in **iOS team ID** and **iOS bundle ID** in the **Phone app** group of one of the Environment's active public OAuth clients. Canopy accepts a passkey answer only from an app named there.
- **Whether to offer them.** `getConfig().nativePasskeysAvailable` is `true` when the Environment has a domain for its phone apps and an active public OAuth client names one. Offer passkeys in your form only while it is `true`. Otherwise every passkey call throws `CanopyError.refused` with the code `auth.native_passkeys_unavailable` (`status` 403), and a second-factor challenge offers no passkey.
- **Which passkeys.** A passkey works only on the domain it was made for, so the app is offered the person's passkeys made for its domain, such as one made on your website when its **Relying-party id** is the same domain, and not one made for another domain.

**The session.** `getAccessToken()`, `refresh()`, `getSnapshot()`, `changes()`, `getAccessTokenClaims()`, the permission checks and `listOrganizations()` work as they do on `CanopyClient`. `getIdentity()` returns the person Canopy last named, and the snapshot carries it as `identity`.

**The person's account.** Signed in, the client reads and changes the person's own account: `getProfile` and `updateProfile` (with the profile's `version`), `getSecurity`, `changePassword`, `setPassword`, `requestEmailChange` and `confirmEmailChange`, `listSessions` and the `revoke…Session…` calls, `listMfaFactors`, `startTotpEnrollment`, `verifyTotpEnrollment`, `removeMfaFactor` and `regenerateRecoveryCodes`, `addSecurityKey` and `addSignInPasskey`, the trusted devices, and `listLinkedAccounts`, `linkSocialAccount` and `unlinkSocialAccount`. A sensitive change can ask for a recent second factor: `stepUpWithTotp`, `stepUpWithRecoveryCode`, `stepUpWithPassword`, `stepUpWithEmailCode` or `stepUpWithPasskey` proves one, and the client sends the proof with the calls that ask for one until it expires.

## Sign-in form

`CanopyUI` is a second library in the package: the sign-in and sign-up form, drawn with the platform's own views in the Environment's look and wording, signing people in through a `CanopyDirectClient`. It covers what the hosted pages do in an app: signing in by password, emailed code, passkey, single sign-on or a social provider, signing up, verifying the address, resetting the password, a second factor and setting one up, recovery codes, the profile answers owed, and invitations. An app that draws its own form leaves the library out and compiles none of it.

```swift
import Canopy
import CanopyUI

struct SignInScreen: View {
  let client: CanopyDirectClient

  var body: some View {
    CanopySignInView(client: client) { outcome in
      if case .signedIn = outcome {
        // Show the app.
      }
    }
  }
}
```

The form fills the space it is given, draws its own background and scrolls, so it can be pushed, shown full screen, presented as a sheet or placed in a layout. It never dismisses itself. In a UIKit app, `CanopySignInViewController` is the same form in a hosting controller:

```swift
let form = CanopySignInViewController(
  client: client, options: CanopySignInOptions(showsCancel: true)
) { [weak self] _ in
  self?.dismiss(animated: true)
}
present(form, animated: true)
```

- **Where it opens.** `start` is `.signIn`, `.signUp`, or `.link(url)` for an email verification, password reset or invitation link the app was opened with. Changing it starts the form over there.
- **Options.** `CanopySignInOptions` sets the `language` (else the device's first language the Environment offers, else its default), the `organization` to sign straight into, the `returnURL` for single sign-on and social sign-in, `showsCancel` to draw a Cancel control for a sheet, and `onScreenChange`, called with each `CanopySignInScreen` the form moves to.
- **Appearance.** The form wears the Environment's branding. `CanopyFormAppearance` lays the app's own values over it: `colorScheme` to force the light or dark look, `accent`, `buttonText`, `background`, `surface` and `text` as `CanopyColorPair`s, `controlRadius` and `cardRadius`, `headingFontFamily` and `bodyFontFamily` (families the app bundles), and a `logo`.
- **The outcome.** `onOutcome` is called on the main actor with `.signedIn(identity:mfaEnrollmentPending:)` once a session is open, `.cancelled` when the person presses Cancel, or `.failed(error)` when the form could not load its configuration, wording or look; it then shows a way to try again. Every other refusal stays inside the form. The session is the client's, kept as for any other sign-in.
- **What it reads from the Environment.** `getConfig()` for the ways in, the sign-up fields, the languages and whether a CAPTCHA is required, which the form solves on the device before each request that needs one; `getText` for the wording, with right-to-left languages drawn mirrored; and `getTheme()` for the colors, fonts, corner radius and logo. Changing any of them in the Developer Console changes the form with no app release.
- **Single sign-on and social sign-in.** These open the system browser sheet and need `returnURL`: one of the Environment's SSO return URLs, such as `com.example.app:/sso`. Without it the form leaves those buttons out, and a debug build stops on an assertion naming `CanopySignInOptions.returnURL`. Closing the sheet returns to the same screen.
- **Passkeys.** The form offers a passkey button, and the person's passkeys above the keyboard of the email field, when the Environment signs in with passkeys, `nativePasskeysAvailable` is `true` and the device runs iOS 16 or later; the app needs the Associated Domains entry described under [Direct API](#direct-api). A second factor and setting one up take a security key on iOS 15 too.
- **Secrets on the screen.** Recovery codes and an authenticator app's key are hidden while the app is not active, so the picture of the screen iOS keeps for the app switcher does not show them, and they come back, in the same place, when the person returns. They are marked privacy sensitive too. A screenshot or a screen recording the person makes still shows them. **Copy** puts them on this device's pasteboard only, never on the person's other devices through Universal Clipboard, and the pasteboard forgets them after ten minutes: time to paste the codes into a password manager, or to switch to the authenticator app and type the key.
- **Under the card.** The support, terms and privacy links the branding sets (`supportURL`, `termsURL`, `privacyURL`) are drawn under the form as on the hosted pages, each opening in the browser or in Mail, followed by the attribution mark while `attribution` is `true`. The branding's notice and footer content (`noticeHtml`, `footerHtml`) alone are not drawn: put what they say in your own screen around the form.

## Account form

`CanopyAccountView` is the account form from the same library: the person's security settings and profile, drawn like the sign-in form for the person signed in on a `CanopyDirectClient`. It covers what the hosted account pages do in an app: changing the password or setting a first one, changing the address with the code emailed to it, adding and removing a passkey to sign in with, second factors (an authenticator app, a security key) and new recovery codes, linking and unlinking social accounts, the sessions and trusted devices, and the profile with the Environment's own fields.

```swift
struct AccountScreen: View {
  let client: CanopyDirectClient

  var body: some View {
    CanopyAccountView(
      client: client, options: CanopyAccountOptions(returnURL: URL(string: "com.example.app:/sso"))
    ) { _ in
      // The session ended: show sign-in.
    }
  }
}
```

In a UIKit app, `CanopyAccountViewController` is the same form in a hosting controller. Like the sign-in form it fills the space it is given, scrolls, and never dismisses itself.

- **Options.** `CanopyAccountOptions` sets the `language`, the `initialScreen` (`.security` or `.profile`), the `returnURL` linking a social account comes back to, and `onScreenChange`, called with each `CanopyAccountScreen` the form moves to. Without `returnURL` no provider is offered to link.
- **The outcome.** `onOutcome` is called once, on the main actor, with `.sessionEnded` when there is no session to show or it ends while the form is open, and `.signedOutEverywhere` when the person signs out everywhere with this device included. The form then shows that it stopped and goes nowhere. Every refusal, a lost connection included, stays inside the form.
- **Proving it's you.** A sensitive change asks first, as on the hosted pages: a second factor the person holds (a passkey through the system's prompt, a code from the authenticator app or a recovery code), else the current password, else a code emailed to their address. The proof is kept for the changes that follow and dropped when the form leaves the screen.
- **Passkeys and security keys.** Adding a passkey to sign in with is offered only while `nativePasskeysAvailable` is `true` and the device runs iOS 16 or later; a security key works on iOS 15 too. The app needs the Associated Domains entry described under [Direct API](#direct-api).
- **An authenticator app.** Setting one up opens the authenticator app on this device with its `otpauth://` link, or gives the key to copy into it; there is no QR code to scan on the phone that would read it.
- **Recovery codes.** New codes are shown once, with Copy and the share sheet, and the form moves on only when the person ticks that they saved them. Here too the codes and the authenticator app's key are hidden from the app switcher and copied to this device only, for ten minutes, as described under [Sign-in form](#sign-in-form).
- **Profile saves.** A save sends the version the profile was read at, so a profile changed elsewhere in the meantime is said rather than overwritten.
- **What it reads from the Environment.** `getConfig()`, `getText(form: .account)` for the account form's wording, and `getTheme()`, as the sign-in form does; `CanopyFormAppearance` lays the app's own values over the look.

## Permissions

```swift
let canEdit = try await canopy.checkPermission("projects.edit", nodeID: project.nodeID)

// What is held now, without asking.
let state = await canopy.getPermissionState("projects.edit", nodeID: project.nodeID)
```

- `checkPermission(_:nodeID:)` answers whether the signed-in person holds a permission at a node, walking its ancestors, or anywhere in the Environment without a node. `checkPermissions(_:)` asks several at once and answers in their order. With nobody signed in the answer is `false`.
- `getPermissionState(_:nodeID:)` says what is known without asking: `loading`, `allowed`, `denied` or `error`. Show a gated control only on `allowed`.
- `listPermissions()` lists every key the person holds anywhere.

**How the checks are sent.** The access token answers what it can at once, with no request: with the `permissions` scope it carries what the person holds anywhere and, in a session inside an organization, what they hold at that organization. The rest go to Canopy's API, and the checks asked within 8 milliseconds of the first, from any task, go together, up to 100 checks a request, so the views of a screen share one. Each answer is held until the access token is refreshed, the organization changes or the person signs out, a check already held or on its way is never sent again, and nothing is asked again on a timer. A failed check is held for 30 seconds, or longer when the answer's `Retry-After` asks for longer, before a new call asks again.

**A lazy list asks for its rows in one call.** A `List` or a `LazyVStack` builds its rows as they scroll into view, on different frames, so rows that each ask for themselves fall outside one window and can send a request each. When the list's data arrives, ask for every row with one `checkPermissions` call, and let each row read its answer with `getPermissionState`, which asks nothing.

```swift
let checks = projects.map { PermissionCheck("projects.edit", nodeID: $0.nodeID) }
let answers = try await canopy.checkPermissions(checks)
```

These checks decide what a screen shows. Your API still verifies the access token and authorizes every request it receives.

## The device the session names

Every request the SDK makes carries a `User-Agent` naming the app, the device and the SDK: `<app name>/<app version> (<device>; <system> <system version>) Canopy-iOS/<SDK version>`, such as `FieldNotes/2.4 (iPhone; iOS 18.2) Canopy-iOS/0.5.0`. The app's name is its display name, else its bundle name, else its bundle identifier, with spaces and anything an HTTP header cannot hold left out. Canopy records it on the sessions and remembered devices `CanopyDirectClient` signs in, so the account form, the hosted account pages and your own lists of sessions name the phone's own session ("iOS", on a phone's icon) rather than an unknown device.

## Errors

A failure is a `CanopyError`, carrying the same error codes as Canopy's other SDKs, with two exceptions: closing the browser sheet throws `CancellationError`, and a Keychain that cannot be read, as before the device's first unlock, or cannot delete the session at sign-out, throws `KeychainTokenStore.Failure`. Branch on `code`, never on a description.

- `refused`: Canopy answered and refused, or the client refused what it was handed. `code` is an OAuth error (`invalid_grant`, `login_required`), the API's error code (`request.rate_limited`), or the client's own (`state_mismatch`, `invalid_token`, `invalid_issuer`, `server_error`, `session_changed`, and on `CanopyDirectClient` `session_revoked`, `login_required`, `captcha_unsupported`, `passkey_cancelled` and `passkey_failed`). `status` and `retryAfterSeconds` come from the response, `details` carries what else the refusal named (read it through `signupFieldProblems`), and `needsSignIn` is true when the person has to sign in through the hosted pages: show your sign-in button rather than trying again silently.
- `unreachable`: no answer could be read from Canopy. A redirect is one: the SDK never follows a redirect, so a refresh token, a password or a step-up proof never reaches another address. The `reason` names the origin the redirect pointed to; set the `issuer` or `baseURL` to that final address. A refresh that meets a redirect keeps the session.
- `unsupportedRedirectURI`: the redirect or sign-out address cannot receive an answer on this device, such as an `https` address before iOS 17.4.

## Learn more

- [Native & Mobile Apps](https://canopy-io.com/docs/authentication/native-apps#ios)
- [SDKs and Libraries](https://canopy-io.com/docs/sdks-and-libraries)

## Contributing

```bash
swift build
swift test
```

`swift test` runs on a Mac with no simulator: the package supports macOS 12 and later for that. [CONTRIBUTING.md](CONTRIBUTING.md) has the full set of checks, regenerating the generated files, and releasing.

**How it stays in step with the API.** The types the SDK reads from and sends to Canopy are generated from the same [OpenAPI documents](https://canopy-io.com/openapi) that render Canopy's API reference, and CI fails when the committed types no longer match them. The session conformance cases Canopy publishes are committed beside the tests the same way, and the tests replay each one through `CanopyClient`; the Direct API conformance cases are replayed through `CanopyDirectClient`.

## License

MIT © Canopy IO
