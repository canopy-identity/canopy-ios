// swift-tools-version: 6.0

import PackageDescription

// The Canopy SDK for iOS. The library has no dependencies, and must keep none:
// every package it depends on would be resolved into every app that installs
// it. The code generator lives in its own package under Tools/ so that its
// needs never reach this manifest.
let package = Package(
  name: "Canopy",
  platforms: [
    .iOS(.v15),
    // macOS is supported so that `swift test` runs on a plain Mac, with no
    // simulator, locally and in CI.
    .macOS(.v12),
  ],
  products: [
    .library(name: "Canopy", targets: ["Canopy"])
  ],
  targets: [
    .target(name: "Canopy"),
    .testTarget(
      name: "CanopyTests",
      dependencies: ["Canopy"],
      resources: [
        .copy("Resources/session-conformance.json"),
        .copy("Resources/direct-conformance.json"),
      ]
    ),
  ],
  swiftLanguageModes: [.v6]
)
