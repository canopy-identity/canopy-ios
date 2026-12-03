# Canopy SDK for iOS

The official Swift client library for [Canopy](https://canopy-io.com), hierarchical identity and access management for B2B SaaS.

## Status

In development, and not yet ready for production use. Versions stay below 1.0 while the SDK takes shape, and a minor version may change what callers write.

What exists today is the package itself: the `Canopy` library, whose only public declaration is `CanopySDK.version`, and the tooling that keeps it in step with Canopy's API. Signing a person in, holding their session and checking their permissions are not built yet. No version has been tagged.

## Requirements

- iOS 15 or later (macOS 12 or later is supported too, for running the tests on a Mac)
- Swift 6 (Xcode 16 or later)

The package has no dependencies: installing it adds nothing else to your app.

## Installation

Once a version is tagged, add the package by its repository address. In Xcode, use **File > Add Package Dependencies** with `https://github.com/canopy-identity/canopy-ios`. In a `Package.swift`:

```swift
dependencies: [
  .package(url: "https://github.com/canopy-identity/canopy-ios", .upToNextMinor(from: "0.1.0"))
],
targets: [
  .target(name: "YourApp", dependencies: [.product(name: "Canopy", package: "canopy-ios")])
]
```

`.upToNextMinor` keeps you on one 0.x minor version until you choose to move, since a minor version may change what callers write while the SDK is below 1.0.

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
