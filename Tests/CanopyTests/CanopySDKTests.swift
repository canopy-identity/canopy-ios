import Canopy
import Testing

@Suite("CanopySDK")
struct CanopySDKTests {
  /// The release workflow tags `CanopySDK.version` as it is written, and Swift
  /// Package Manager reads only plain semantic-version tags: three numbers,
  /// no `v` prefix, nothing after.
  @Test("version is a plain MAJOR.MINOR.PATCH")
  func versionIsPlainSemanticVersion() {
    let parts = CanopySDK.version.split(separator: ".", omittingEmptySubsequences: false)

    #expect(parts.count == 3)

    for part in parts {
      #expect(!part.isEmpty && part.allSatisfy(\.isASCII) && part.allSatisfy(\.isNumber))
      #expect(part == "0" || !part.hasPrefix("0"))
    }
  }

  /// Every version stays below 1.0 until the SDK is declared stable.
  @Test("version is 0.x")
  func versionIsPreRelease() {
    #expect(CanopySDK.version.hasPrefix("0."))
  }
}
