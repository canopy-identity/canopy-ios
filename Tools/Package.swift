// swift-tools-version: 6.0

import PackageDescription

// The tools this repository is maintained with. A separate package from the
// SDK at the repository root, so that nothing here is ever resolved by an app
// that installs the SDK.
//
//   swift run --package-path Tools generate            write the generated files
//   swift run --package-path Tools generate --check    fail if a committed one is stale
let package = Package(
  name: "CanopyTools",
  platforms: [
    .macOS(.v13)
  ],
  targets: [
    .executableTarget(name: "generate")
  ],
  swiftLanguageModes: [.v6]
)
