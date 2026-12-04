# Canopy SDK for iOS

Sign people in to an iPhone app with [Canopy](https://canopy-io.com), through Canopy's hosted login in the system browser, keep their session in the Keychain, and decide what each screen shows from the person's permissions.

## Which package

- **A native iPhone app:** this package, the Swift package `Canopy`.
- **A native Android app:** the [Android SDK](https://github.com/canopy-identity/canopy-android), `com.canopy-io:canopy-android`.
- **A Flutter app:** the [Flutter plugin](https://github.com/canopy-identity/canopy-flutter), `canopy_flutter`, which is built on the iOS and Android SDKs.
- **A web app:** [`@canopy-io/browser`](https://www.npmjs.com/package/@canopy-io/browser), whose README names the package for each kind of web app.

## Install

Add the package by its repository address, `https://github.com/canopy-identity/canopy-ios`, at an exact version. In a `Package.swift`:

```swift
.package(url: "https://github.com/canopy-identity/canopy-ios", exact: "0.2.1")

// and in your target's dependencies:
.product(name: "Canopy", package: "canopy-ios")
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

## API

**Client** (`CanopyClient`)

- `issuer` is the Environment's issuer, or your custom auth domain once one is active. `clientID` is the public client's **Client ID**. `redirectURI` and `postLogoutRedirectURI` are addresses registered on the client; without a `postLogoutRedirectURI`, the person closes Canopy's signed-out page themselves.
- `scopes` is `openid`, `profile` and `email` when left out, and each must be registered on the client. Ask for `permissions` too once the client holds it (it is added to a client's scopes through the API), so the access token can answer permission checks itself.
- `tokenStore` replaces the Keychain with a `TokenStore` of your own. `presentationAnchor` names the window the browser sheet opens over, the app's key window when left out.
- `onSessionEnd` is called once when the session ends on its own: Canopy refused a refresh (the session's lifetime ran out or it was revoked) or answered one with tokens that fail their checks. A refresh that could not finish (no answer, a server fault, a rate limit) ends nothing.

**Session**

- `restoreSession()` reads the session kept from the last run. Until it, or the first call that needs a token, has read the Keychain, the session's status is `loading`.
- `signIn(_:)` opens the hosted sign-in in the browser sheet. iOS first asks the person to allow your app to use the sign-in host to sign in, naming both; the sheet then opens over the app and closes by itself once the person has signed in. A sign-in replaces any session held.
- `signOut()` forgets the session, revokes its refresh token, then opens Canopy's end-session page in the browser sheet with the ID token as the hint, so the next sign-in asks for the person again. iOS asks the person to allow the sign-in host again first, and the sheet comes back to the app by itself on `postLogoutRedirectURI`. It reads the discovery document before it forgets the session: if Canopy cannot be reached before then, `signOut()` throws and the session stands. Once the session is forgotten it stays forgotten, even when a later step fails, and a sign-in or a refresh that finishes after a sign-out keeps nothing.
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
- `prompt: SignInOptions.Prompt.none` shows no sign-in page: it answers at once from the browser's Canopy session, or fails with an error whose `needsSignIn` is true, as it always does when an `organization` is given too. Write the case in full: a bare `.none` there means no prompt at all in Swift, and the form shows.
- `organization` signs straight into an organization, by its id. `loginHint` is an email address to put in the form. `uiLocales` is the languages to show the hosted pages in, most preferred first (`"es fr"`).

```swift
try await canopy.signIn(SignInOptions(prompt: .login))
```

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

## Errors

A failure is a `CanopyError`, carrying the same error codes as Canopy's other SDKs, with two exceptions: closing the browser sheet throws `CancellationError`, and a Keychain that cannot be read, as before the device's first unlock, throws `KeychainTokenStore.Failure`. Branch on `code`, never on a description.

- `refused`: Canopy answered and refused, or the client refused what it was handed. `code` is an OAuth error (`invalid_grant`, `login_required`), the API's error code (`request.rate_limited`), or the client's own (`state_mismatch`, `invalid_token`, `invalid_issuer`, `server_error`, `session_changed`). `status` and `retryAfterSeconds` come from the response, and `needsSignIn` is true when the person has to sign in through the hosted pages: show your sign-in button rather than trying again silently.
- `unreachable`: no answer could be read from Canopy.
- `unsupportedRedirectURI`: the redirect or sign-out address cannot receive an answer on this device, such as an `https` address before iOS 17.4.

## Learn more

- [Native & Mobile Apps](https://canopy-io.com/docs/authentication/native-apps)
- [iOS SDK](https://canopy-io.com/docs/sdks-and-libraries/ios)
- [Changelog](./CHANGELOG.md)

## Contributing

```bash
swift build
swift test
```

`swift test` runs on a Mac with no simulator: the package supports macOS 12 and later for that. [CONTRIBUTING.md](CONTRIBUTING.md) has the full set of checks, regenerating the generated files, and releasing.

**How it stays in step with the API.** The types the SDK reads from and sends to Canopy are generated from the same [OpenAPI documents](https://canopy-io.com/openapi) that render Canopy's API reference, and CI fails when the committed types no longer match them. The session conformance cases Canopy publishes are committed beside the tests the same way, and the tests replay each one through `CanopyClient`.

## License

MIT © Canopy IO
