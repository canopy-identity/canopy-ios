# Contributing

Run every check before every push, not the pieces: CI runs the same steps in
the same order (`.github/workflows/ci.yml`), and skipping one locally is how a
pull request goes red on the first run.

```bash
swift format lint --strict --recursive Sources Tests Tools Package.swift
swift build
swift test
swift build --package-path Tools
swift run --package-path Tools generate --check
xcodebuild build -scheme Canopy -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
xcodebuild build -scheme CanopyUI -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO
```

`swift format` ships with the toolchain; `swift format format --in-place --recursive Sources Tests Tools Package.swift`
fixes what the lint reports. The configuration is `.swift-format`.

The last two commands build for iOS and need the iOS Simulator platform installed
in Xcode (Settings > Components). Without it, the same compile can be done with:

```bash
swift build --triple arm64-apple-ios15.0-simulator --sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)"
```

CI adds one guard the commands above do not: it fails if `Package.swift` ever
declares a dependency. The SDK must have none; anything it depends on is
resolved into every app that installs it.

## The sign-in form

The package has two products. `Canopy` is the client; `CanopyUI`
(`Sources/CanopyUI`) is the sign-in form drawn with the platform's own views,
a target of its own so an app that draws its own form compiles none of it. It
depends on `Canopy` only, and reaches what `Canopy` keeps from apps through
`package` access, never `public`.

The form is built in three layers, each tested on its own with no simulator:

- **The model** (`Form/SignInModel*.swift`, `Form/SignInFlow.swift`) holds the
  screen and runs each action, through `SignInCalls`, the client calls the
  form makes. The model tests (`SignInModelTests`, `SignInHandOffsTests` and
  the invitation ones) stand `StubCalls` in front of it. The system's sheets
  and prompts are behind the same protocol, so a test answers for them; what
  the sheet itself shows can only be seen on a device or simulator.
- **The describers** (`Form/*Screen.swift`) turn a state into `ScreenContent`,
  the blocks a screen draws. The state tests (`SignInScreensTests`,
  `SignInFactorScreensTests`, `SignInInvitationScreensTests`) build one state
  at a time from the recorded configuration, with stand-in words, and read
  the blocks.
- **The views** (`Views/`) draw the blocks. `FormViewsTests` checks every
  block kind is drawn and that the layout constants match the web
  stylesheet; every layout number a view uses is a constant in
  `ResolvedTheme+Stylesheet.swift` naming the CSS rule it mirrors.

**The form replay.** `FormReplayTests` plays the Direct API conformance cases
through the form, as a person would: each case whose calls are all ones the
form makes is driven through the model, over a real `CanopyDirectClient` and
the case's recorded exchanges, and every call the form sends must be the
case's. A case the form plays differently is listed in `notPlayable` with
why; a new case is either played or listed there.

**The catalog.** `Previews/FormCatalog.swift` lists every state the state tests
draw, by name (`<group>/<state>`), built with the same describers, and
`FormCatalogView` shows them on a device with switches for dark, right to
left, a branded look and the card. A state test that draws a state the
catalog does not list fails (`Support/CatalogCoverage.swift`), so a new state
is added to the catalog in the same change. The catalog is compiled in debug
builds only.

**The screen snapshots.** `ScreenSnapshotTests` draws every state the catalog
lists with the real views on an iPhone SE (3rd generation) simulator, five
ways (`ScreenSnapshots.Variant`), and compares each with its approved image,
pixel by pixel:

- `light` and `dark`;
- `largest-text`: light at the largest Dynamic Type size;
- `rtl`: light, with both forms' wording set right to left;
- `brand`: light, in a customized Environment's look, the theme and logo in
  the snapshots repository's `fixtures` folder.

The approved images live in their own repository,
[canopy-mobile-snapshots](https://github.com/canopy-identity/canopy-mobile-snapshots),
under `ios/<variant>/<group>/<state>.png`, and `Tests/Snapshots/pin` names the
commit of it this repository is checked against. The check is run by hand:

```bash
Tests/Snapshots/snapshots.sh check
```

It uses a simulator named `Canopy Snapshots` on the runtime the selected Xcode
carries, and creates it when there is none. A state that differs, a state with
no approved image and an approved image of no state each fail the check; the
drawn image, the approved one and their difference are written to
`.build/snapshots/failures`, in the same `<variant>/<group>/` layout.

To accept a changed image, or a new state's:

1. Draw every state into a checkout of the snapshots repository:
   `Tests/Snapshots/snapshots.sh record <path to canopy-mobile-snapshots>`.
   It replaces the `ios` folder, so a removed state's images go with it.
2. Open a pull request there with the changed images.
3. Set `Tests/Snapshots/pin` to that commit in the same pull request here.

`CANOPY_SNAPSHOTS_REFERENCE=<path> Tests/Snapshots/snapshots.sh check` checks
against a local checkout instead of the pinned commit. When the approved images
were drawn on another runtime (`ios/rendered-with.txt`), `check` says so: text
and controls differ between runtimes, so check and record with the Xcode and
runtime that file names.

## Branches

Feature pull requests go into `development`. A release is a pull request from
`development` into `main`, merged with a merge commit, never a squash.

## Generated files

Two kinds of file are generated from what Canopy publishes, and never edited by
hand:

- `Sources/Canopy/Generated/*.swift`: plain `Codable` Swift types for the
  OpenAPI schemas listed in `Tools/sources.json` and every schema they refer
  to, one file per OpenAPI document. A string `enum` in a schema becomes a `RawRepresentable` struct over
  `String` with one static constant per value the document names, never a
  Swift `enum`: a Swift enum fails to decode a value it does not list, so a
  value the API adds would break decoding in apps already shipped. The struct
  decodes any value, and encodes it back unchanged.
- `Tests/CanopyTests/Resources/session-conformance.json`: the session
  conformance cases, what a client signing a person in through Canopy's hosted
  login must do.
- `Tests/CanopyTests/Resources/direct-conformance.json`: the Direct API
  conformance cases, what a client signing a person in through its own form
  must do. The tests replay each case whose capabilities `CanopyDirectClient`
  declares (`body_refresh_token`, `passkey`, `native_form`) and skip, by name, those that
  need one it does not.

```bash
swift run --package-path Tools generate           # write them
swift run --package-path Tools generate --check   # fail if a committed one is stale
```

The generator is its own package under `Tools/`, so an app that installs the
SDK never resolves it. It handles only the schema constructs the listed schemas
use, and stops with the schema and the keyword it does not handle rather than
emit a type that decodes something else. To generate another schema, add its
name to `Tools/sources.json`; the schemas it refers to are generated with it.

**Which types are public.** A generated type is internal unless the SDK hands
it to callers. The `public` map of an OpenAPI source in `Tools/sources.json`
names those: each key is a schema, each value its Swift name. A schema a public
one refers to is public too, named by the map when it is listed there, or else
by its schema name without the `ResponseDto` or `Dto` suffix. A key and a
value that both end in `*` are a prefix rule, for a family of schemas whose
root has a public name of its own: `"IdentityAuthTheme*": "DirectAuthTheme*"`
names every public `IdentityAuthTheme…` schema the map does not list
`DirectAuthTheme…`, so `IdentityAuthThemeColorsDto` is `DirectAuthThemeColors`,
beside its root `DirectAuthTheme`. The longest prefix that matches wins, and a
rule that names no public schema stops the generator. No public name ends in
`Dto`, and none is a `typealias`. When two public schemas would take the same
name, the generator stops: give one a name in the map. Request bodies stay
internal; the client's methods take their fields as parameters.

Beyond objects, arrays and string enums, the generator reads a `$ref` wrapped
in a one-member `allOf` (how a nullable reference is written), a map of
strings (`additionalProperties: { type: string }`), a map of sign-up answers
(a `oneOf` of string, number and boolean, as `SignupAnswer`), and a free-form
object (`additionalProperties: true`, as `JSONValue`), which it refuses in a
public type. A string enum on an array's items becomes an open type named for
one item. A value that is a Swift keyword names its constant in backticks
(`` Transport.`internal` ``).

`--check` fails when a committed file no longer matches what Canopy publishes.
When a source cannot be reached (no network, or a 404 because Canopy has not
published it yet) it prints a `SKIPPED` line and exits 0: unreachable is a
missing precondition, not a sign that the API changed.

### Generating against an unreleased API

Each source is read from its published URL by default. Point one elsewhere,
at a URL or a file path, with its override:

| Source                           | Override                         |
| -------------------------------- | -------------------------------- |
| The OAuth OpenAPI document       | `CANOPY_OAUTH_SPEC_URL`          |
| The portal OpenAPI document      | `CANOPY_PORTAL_SPEC_URL`         |
| The session conformance cases    | `CANOPY_SESSION_CONFORMANCE_URL` |
| The Direct API conformance cases | `CANOPY_DIRECT_CONFORMANCE_URL`  |

```bash
CANOPY_PORTAL_SPEC_URL="$HOME/Development/canopy/apps/canopy-api/spec/openapi.portal.json" \
  swift run --package-path Tools generate
```

A generated Swift file's header names the published URL whatever it was read
from, so generating from a local copy and checking against the URL compare the
content alone.

### Which address CI checks against

CI sets all four overrides to the address that matches the branch:

- A pull request into `development`, and a push to it, read
  `https://staging.canopy-io.com`, which Canopy publishes from its own
  `development` branch on every merge. A change that follows an API change can
  merge here before Canopy releases it.
- Everything else, a pull request into `main` and the release included, reads
  `https://canopy-io.com`. An SDK is released only once production serves what
  it was generated from.

To run the staging check locally, set each override to the same path under
`https://staging.canopy-io.com`, for example
`CANOPY_PORTAL_SPEC_URL=https://staging.canopy-io.com/openapi/portal.json swift run --package-path Tools generate --check`.

## After a Canopy deploy

A Canopy deploy that changes what this SDK reads makes the committed files
stale, and nothing in either repository says so on its own. Two things cover
that gap.

- The **Spec drift** workflow (`.github/workflows/spec-drift.yml`) runs every
  Monday against `development` and opens an issue labelled `spec-drift` when a
  generated file has moved. Run it by hand from the Actions tab right after a
  deploy rather than waiting for the schedule. A run that could not reach a
  source shows a warning, not a failure.
- **Regenerating is a normal pull request.** On a branch off `development`,
  run the generator and read the diff of the generated files: it is the record
  of what changed. Add an entry under "Unreleased" in `CHANGELOG.md` when the
  change reaches callers, run the checks, and open the pull request into
  `development`.

## Releasing

Swift Package Manager installs a package from its repository at a tag, so the
tag is the release. A version is a plain `MAJOR.MINOR.PATCH` with no `v`
prefix (that is the form Swift Package Manager reads), and stays below 1.0
until the SDK is declared stable.

1. **Every pull request that changes what an app sees adds an entry under
   "Unreleased" in `CHANGELOG.md`.** Write it for someone deciding whether to
   take the version: what they gain, and whether anything they write changes.
2. **Prepare the release on a branch off `development`.** Set
   `CanopySDK.version` in `Sources/Canopy/CanopySDK.swift` to the new version
   (a patch when additive, a minor when a caller's code must change), and
   rename the "Unreleased" heading to `## [X.Y.Z] - YYYY-MM-DD` with a new
   empty "Unreleased" above it. Merge it into `development`.
3. **Open a `release:` pull request from `development` into `main` and merge
   it with a merge commit.**
4. **Walk the sandbox on the candidate before tagging.** In the `canopy`
   repository, Claude walks `runbooks/journeys/ios_sandbox_test.md` Parts 0 to
   12 ("Agent walk" in that file says how), with the sandbox pinned to the merge commit on `main` (its Part 0 says how),
   and records the result with its screenshots on the release's OPS ticket.
   A failure is fixed by pull request and the walk repeated. Nothing is
   tagged until the walk passes: it is the only check that runs this SDK on
   a device.
5. **Tag the merge commit on `main` and push the tag:**

   ```bash
   git fetch origin
   git tag X.Y.Z origin/main
   git push origin X.Y.Z
   ```

The **Release** workflow (`.github/workflows/release.yml`) then runs every CI
check on the tagged commit, refuses the tag unless it is on `main`, equals
`CanopySDK.version` and has a section in `CHANGELOG.md`, and creates a GitHub
Release whose notes are that section.

Pushing the tag is the irreversible step: once an app has resolved a version,
moving its tag breaks that app's build. The repository's **Protect version
tags** ruleset therefore refuses to move or delete a version tag, for everyone.

If the workflow refuses a tag, no GitHub Release was created, but the tag is
still there, and Swift Package Manager reads tags, not releases: an app can
resolve it. Remove it straight away. A repository owner turns the **Protect
version tags** ruleset off (Settings, Rules, Rulesets), deletes the tag
(`git push origin :refs/tags/X.Y.Z` and `git tag -d X.Y.Z`), and turns the
ruleset back on. Then fix the cause on `main` by pull request and tag again.
If the workflow failed after its checks passed, re-run it from the Actions
tab: an existing release is left as it is.

The **Protect main and development** ruleset refuses to delete or force-push
either branch.

### After a release

- The Releases page shows the version, with its changelog section as the body.
- A new app resolves the package at the new version.
