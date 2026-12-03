# Canopy SDK for iOS

The official Swift client library for [Canopy](https://canopy-io.com), hierarchical identity and access management for B2B SaaS.

## Status

In development, and not yet ready for production use. Versions stay below 1.0 while the SDK takes shape, and a minor version may change what callers write. Version 0.1.0 holds the package's setup only: the client described below is not in a tagged version yet.

## What it does

`CanopyClient` signs a person in to your app through Canopy's hosted login and holds their session:

- **Sign-in** opens the hosted pages in the system browser sheet (`ASWebAuthenticationSession`) as a public OAuth client with PKCE: no client secret ships in the app. It checks the answer's `state` and the ID token's issuer, audience, nonce and expiry before keeping anything. The redirect address is a private-use scheme (`com.example.app:/callback`), or an `https` address on a domain associated with the app on iOS 17.4 and later.
- **The session** is kept in the Keychain, readable after the device's first unlock and never moved to another device. The access token is refreshed when it is within 60 seconds of expiring, calls made at the same time share one refresh, and the session ends on its own only when Canopy refuses a refresh; `onSessionEnd` tells you when it does.
- **Sign-out** forgets the session, revokes its refresh token, and ends the person's Canopy session in the browser sheet, so the next sign-in asks for them again.
- **Permission checks** answer whether the person holds a permission, at a node or anywhere, from the access token when it can say and otherwise from Canopy's API, with checks asked for together sent in one request. They decide what a screen shows; your API still authorizes every request.
- **Organizations** lists the organizations the person belongs to, for a switcher; signing in again with one switches to it.

Failures are `CanopyError` values carrying the same error codes as Canopy's other SDKs. Closing the browser sheet throws `CancellationError`.

## Requirements

- iOS 15 or later (macOS 12 or later is supported too, for running the tests on a Mac)
- Swift 6 (Xcode 16 or later)

The package has no dependencies: installing it adds nothing else to your app.

## Installation

Once a version with the client is tagged, add the package by its repository address. In Xcode, use **File > Add Package Dependencies** with `https://github.com/canopy-identity/canopy-ios`. In a `Package.swift`:

```swift
dependencies: [
  .package(url: "https://github.com/canopy-identity/canopy-ios", .upToNextMinor(from: "0.1.0"))
],
targets: [
  .target(name: "YourApp", dependencies: [.product(name: "Canopy", package: "canopy-ios")])
]
```

`.upToNextMinor` keeps you on one 0.x minor version until you choose to move, since a minor version may change what callers write while the SDK is below 1.0.

## Usage

Register a public OAuth client in the Developer Console with your redirect address, then create one client for the app:

```swift
import Canopy

let canopy = CanopyClient(
  issuer: URL(string: "https://auth.canopy-io.com/environments/<environment-id>")!,
  clientID: "<client-id>",
  redirectURI: URL(string: "com.example.app:/callback")!,
  postLogoutRedirectURI: URL(string: "com.example.app:/signed-out")!,
  onSessionEnd: { error in
    // The session ended on its own: show the sign-in screen.
  }
)

// At launch: read the session kept from the last run.
try await canopy.restoreSession()

// Sign in. Throws CancellationError if the person closes the sheet.
try await canopy.signIn()

// Call your API with a current access token; nil when nobody is signed in.
if let token = try await canopy.getAccessToken() {
  var request = URLRequest(url: URL(string: "https://api.example.com/projects")!)
  request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
}

// Decide what to show.
let canEdit = try await canopy.checkPermission("projects.edit", nodeID: "<node-id>")

// Re-render when the session or an answer changes.
for await _ in await canopy.changes() {
  let snapshot = await canopy.getSnapshot()
}

try await canopy.signOut()
```

## How it stays in step with the API

The types the SDK reads from and sends to Canopy are generated from the same [OpenAPI documents](https://canopy-io.com/openapi) that render Canopy's API reference, and CI fails when the committed types no longer match them, so the SDK cannot silently describe an API that has moved on. The session conformance cases Canopy publishes are committed beside the tests in the same way.

## Developing

```bash
swift build
swift test
```

See [CONTRIBUTING.md](CONTRIBUTING.md) for the full set of checks, regenerating the generated files, and releasing.

## License

MIT © Canopy Identity Inc.
