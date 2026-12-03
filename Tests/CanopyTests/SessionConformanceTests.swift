import Foundation
import Testing

/// The session conformance cases Canopy publishes at
/// `https://canopy-io.com/conformance/session.json`: what a client signing a
/// person in through the hosted login must do, as cases a test suite replays.
///
/// `Resources/session-conformance.json` is generated, never edited by hand:
/// `swift run --package-path Tools generate` writes it, and
/// `swift run --package-path Tools generate --check` fails when it is stale.
@Suite("Session conformance bundle")
struct SessionConformanceTests {
  /// Only what these tests read. The case format itself is specified by Canopy
  /// and is read by the replay harness.
  private struct Bundle: Decodable {
    struct Case: Decodable {
      let name: String
    }

    let version: Int
    let cases: [Case]
  }

  private func loadBundle() throws -> Bundle {
    let url = try #require(
      Foundation.Bundle.module.url(forResource: "session-conformance", withExtension: "json")
    )

    return try JSONDecoder().decode(Bundle.self, from: Data(contentsOf: url))
  }

  /// A replayer refuses a version of the format it does not know, so a new
  /// version is a change this SDK must be taught before it can pass.
  @Test("the bundle is version 1 of the format")
  func versionIsOne() throws {
    #expect(try loadBundle().version == 1)
  }

  /// A case is reported by its name, so two cases sharing one would make a
  /// failure ambiguous.
  @Test("every case has a unique name")
  func caseNamesAreUnique() throws {
    let names = try loadBundle().cases.map(\.name)

    #expect(!names.isEmpty)
    #expect(Set(names).count == names.count)
  }
}
