#if canImport(UIKit)
  import Canopy
  import Foundation
  import SwiftUI
  import Testing

  @testable import CanopyUI

  /// Every state the form catalog lists, drawn on the phone by the real views as a person sees
  /// it, one PNG per state and variant, at `<variant>/<group>/<state>.png` under the directory
  /// `CANOPY_SNAPSHOTS` names. `CANOPY_SNAPSHOTS_MODE` says what is done with them: `record`
  /// writes them there; `compare` checks them against the approved images there and writes each
  /// state that differs, as drawn, as approved and the difference, under
  /// `CANOPY_SNAPSHOTS_FAILURES`. The brand variant draws the look in the folder
  /// `CANOPY_SNAPSHOTS_FIXTURES` names. Without a mode there is nothing to do.
  @MainActor
  @Suite("Screen snapshots", .serialized)
  struct ScreenSnapshotTests {
    @Test(
      "every catalog state is drawn", .enabled(if: ScreenSnapshots.isOn),
      arguments: ScreenSnapshots.Variant.allCases)
    func everyState(_ variant: ScreenSnapshots.Variant) async throws {
      let mode = try ScreenSnapshots.mode()
      let shots = try ScreenSnapshots.shots(variant)

      #expect(!shots.isEmpty)

      for shot in shots {
        let png = try await ScreenSnapshots.render(shot, variant)
        let path = ScreenSnapshots.path(variant, shot.id)

        switch mode {
        case .record(let directory):
          try ScreenSnapshots.write(png, to: directory.appendingPathComponent(path))
        case .compare(let approved, let failures):
          try ScreenSnapshots.compare(
            png, approved: approved.appendingPathComponent(path), failures: failures, path: path)
        }
      }
    }

    @Test(
      "every approved image is a state the catalog lists",
      .enabled(if: ScreenSnapshots.isComparing))
    func everyApprovedImage() throws {
      guard case .compare(let approved, let failures) = try ScreenSnapshots.mode() else {
        return
      }

      let drawn = Set(
        try ScreenSnapshots.Variant.allCases.flatMap { variant in
          try ScreenSnapshots.shots(variant).map { ScreenSnapshots.path(variant, $0.id) }
        })

      for path in try ScreenSnapshots.images(under: approved) where !drawn.contains(path) {
        Issue.record("\(ScreenSnapshots.name(path)): an approved image of no state")
        try ScreenSnapshots.write(
          Data(contentsOf: approved.appendingPathComponent(path)),
          to: ScreenSnapshots.failure(failures, path, "expected"))
      }
    }
  }

  /// The states the catalog lists, each as the screen the catalog shows full screen with its
  /// toolbar hidden, and the ways each is drawn.
  @MainActor
  enum ScreenSnapshots {
    /// How a state is drawn: in light or dark; in light at the largest text size; in light with
    /// right-to-left wording; or in light with a customized Environment's look.
    enum Variant: String, CaseIterable, Sendable {
      case light
      case dark
      case largestText = "largest-text"
      case rtl
      case brand

      var look: CatalogLook {
        CatalogLook(dark: self == .dark, bare: true)
      }

      var traits: ScreenCapture.Traits {
        ScreenCapture.Traits(dark: self == .dark, largestText: self == .largestText)
      }
    }

    /// One state the catalog lists, by its catalog id: the screen it draws, and whether that
    /// screen shows the brand mark, whose logo loads after the screen is first drawn.
    struct Shot {
      let id: String
      let screen: AnyView
      let showsBrand: Bool
    }

    /// What is done with the images, and where.
    enum Mode {
      /// Write them into the directory.
      case record(URL)
      /// Check them against the approved images, writing each state that differs under
      /// `failures`.
      case compare(approved: URL, failures: URL)
    }

    enum Failure: Error {
      case unknownMode(String)
      case missing(String)
      case unreadableTheme
    }

    /// The variables, read without `TEST_RUNNER_`, the prefix that passes each through
    /// `xcodebuild` to the tests.
    nonisolated private static func variable(_ name: String) -> String? {
      ProcessInfo.processInfo.environment[name].flatMap { $0.isEmpty ? nil : $0 }
    }

    /// Whether a mode is set.
    nonisolated static var isOn: Bool {
      variable("CANOPY_SNAPSHOTS_MODE") != nil
    }

    /// Whether the mode set is comparing.
    nonisolated static var isComparing: Bool {
      variable("CANOPY_SNAPSHOTS_MODE") == "compare"
    }

    /// The mode the variables set, failing on a mode it does not know or a directory not named.
    static func mode() throws -> Mode {
      func directory(_ name: String) throws -> URL {
        guard let path = variable(name) else {
          throw Failure.missing(name)
        }

        return URL(fileURLWithPath: path, isDirectory: true)
      }

      switch variable("CANOPY_SNAPSHOTS_MODE") {
      case "record":
        return .record(try directory("CANOPY_SNAPSHOTS"))
      case "compare":
        return .compare(
          approved: try directory("CANOPY_SNAPSHOTS"),
          failures: try directory("CANOPY_SNAPSHOTS_FAILURES"))
      case let other:
        throw Failure.unknownMode(other ?? "")
      }
    }

    /// A state's image under the images directory: `<variant>/<group>/<state>.png`.
    static func path(_ variant: Variant, _ id: String) -> String {
      "\(variant.rawValue)/\(id).png"
    }

    /// An image's path without its extension, `<variant>/<group>/<state>`, as issues name it.
    static func name(_ path: String) -> String {
      String(path.dropLast(".png".count))
    }

    /// Where a failing state's `kind` of image (`actual`, `expected` or `diff`) is written.
    static func failure(_ failures: URL, _ path: String, _ kind: String) -> URL {
      failures.appendingPathComponent("\(name(path)).\(kind).png")
    }

    /// Every PNG under `directory`, by its path from there.
    static func images(under directory: URL) throws -> [String] {
      let root = directory.standardizedFileURL.path + "/"
      let files = FileManager.default.enumerator(
        at: directory, includingPropertiesForKeys: nil)

      return (files?.allObjects as? [URL] ?? [])
        .map { $0.standardizedFileURL.path }
        .filter { $0.hasPrefix(root) && $0.hasSuffix(".png") }
        .map { String($0.dropFirst(root.count)) }
        .sorted()
    }

    static func write(_ png: Data, to file: URL) throws {
      try FileManager.default.createDirectory(
        at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
      try png.write(to: file)
    }

    /// `png`, the state drawn at `path`, checked against its approved image: an issue naming the
    /// state and what differs when it has none or it differs, with the drawn image, the
    /// approved one and their difference written under `failures`.
    static func compare(_ png: Data, approved: URL, failures: URL, path: String) throws {
      guard let expected = try? Data(contentsOf: approved) else {
        Issue.record("\(name(path)): no approved image")
        try write(png, to: failure(failures, path, "actual"))

        return
      }

      let comparison = try ImageComparison(actual: png, expected: expected)

      guard let difference = comparison.difference else {
        return
      }

      Issue.record("\(name(path)): \(difference)")
      try write(png, to: failure(failures, path, "actual"))
      try write(expected, to: failure(failures, path, "expected"))
      try write(comparison.diffPNG(), to: failure(failures, path, "diff"))
    }

    /// `shot` drawn in `variant`, as PNG bytes, once its logo, where it shows one, has loaded.
    static func render(_ shot: Shot, _ variant: Variant) async throws -> Data {
      try await ScreenCapture.png(
        of: shot.screen, traits: variant.traits, bitmaps: shot.showsBrand ? 1 : 0)
    }

    /// Every state as `variant` draws it: the sign-in form's, the account form's, then the
    /// loading and failed-load states, as the catalog draws each.
    static func shots(_ variant: Variant) throws -> [Shot] {
      let catalog = try CatalogCoverage.catalog(rightToLeft: variant == .rtl)
      let theme = variant == .brand ? try brandTheme() : catalog.theme
      let look = variant.look
      let brands = variant == .brand

      func framed(_ id: String, _ text: DirectAuthText, _ form: some View) -> AnyView {
        AnyView(
          CatalogFrame(
            id: id, text: text, theme: theme, look: .constant(look), hasBrand: false, close: {}
          ) {
            form
          })
      }

      let signIn = catalog.entries.map { entry in
        Shot(
          id: entry.id,
          screen: framed(
            entry.id, entry.flow.words.text,
            CatalogScreen(entry: entry, theme: theme, look: look)),
          showsBrand: brands)
      }
      let account = catalog.accountEntries.map { entry in
        Shot(
          id: entry.id,
          screen: framed(
            entry.id, entry.words.text,
            CatalogAccountScreen(entry: entry, theme: theme, look: look)),
          showsBrand: brands)
      }
      let loads = catalog.loads.map { load in
        Shot(
          id: load.id,
          screen: framed(
            load.id, catalog.text,
            FormStatusView(
              status: load.status, theme: load.themed ? theme : nil,
              appearance: CanopyFormAppearance(colorScheme: look.dark ? .dark : .light),
              perform: { _ in })),
          showsBrand: brands && load.themed && load.status != .loading)
      }

      return signIn + account + loads
    }

    /// The customized Environment's look, `brand-theme.json` in the folder
    /// `CANOPY_SNAPSHOTS_FIXTURES` names, with its logo addresses pointing at `brand-logo.png`
    /// beside it, so the logo is read from the file rather than the API that served the theme.
    static func brandTheme() throws -> DirectAuthTheme {
      guard let folder = variable("CANOPY_SNAPSHOTS_FIXTURES") else {
        throw Failure.missing("CANOPY_SNAPSHOTS_FIXTURES")
      }

      let fixtures = URL(fileURLWithPath: folder, isDirectory: true)
      let logo = fixtures.appendingPathComponent("brand-logo.png")
      let answer = try Data(contentsOf: fixtures.appendingPathComponent("brand-theme.json"))

      guard var json = try JSONSerialization.jsonObject(with: answer) as? [String: Any],
        var brand = json["brand"] as? [String: Any],
        var mark = brand["logo"] as? [String: Any]
      else {
        throw Failure.unreadableTheme
      }

      mark["url"] = logo.absoluteString
      mark["dark_url"] = logo.absoluteString
      brand["logo"] = mark
      json["brand"] = brand

      return try JSONDecoder().decode(
        DirectAuthTheme.self, from: JSONSerialization.data(withJSONObject: json))
    }
  }
#endif
