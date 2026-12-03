# AGENTS.md

Guidance for AI coding agents.

## Working in this repository

- One Swift package, `Canopy`, at the root: the `Canopy` library and its
  `CanopyTests`. `CONTRIBUTING.md` covers the checks, the generated files and
  releasing. Run every check it lists before calling a change done.
- The `Canopy` library has no dependencies and must keep none; CI fails if
  `Package.swift` declares one. Never add one without asking.
- `Sources/Canopy/Generated/` and `Tests/CanopyTests/Resources/session-conformance.json`
  are generated from what Canopy publishes; never edit them by hand
  (`swift run --package-path Tools generate`). The generator is the separate
  package under `Tools/`, driven by `Tools/sources.json`.
- Formatting is `swift format` with `.swift-format`; CI runs
  `swift format lint --strict`.
- Every change that reaches an app installing the SDK adds an entry under
  "Unreleased" in `CHANGELOG.md`.
- `CanopySDK.version` is the released version; it changes only when a release
  is prepared, and the release workflow refuses a tag that differs from it.
