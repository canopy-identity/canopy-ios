import Foundation
import Testing

@testable import CanopyUI

/// The states the form catalog lists, so every state a screen test draws is checked to be in it:
/// a test that draws a state the catalog does not name fails, which keeps the catalog covering
/// every state with a test.
enum CatalogCoverage {
  /// The catalog over the recorded reads, with both forms' words set right to left where asked,
  /// as an Environment's wording sets its direction.
  static func catalog(rightToLeft: Bool = false) throws -> FormCatalog {
    func data(_ call: String, _ caseName: String) throws -> Data {
      try JSONSerialization.data(
        withJSONObject: FormFixtures.recordedAnswer(call, inCase: caseName))
    }

    func words(_ text: Data) -> Data {
      rightToLeft ? FormCatalogView.rightToLeft(text) : text
    }

    return try FormCatalog(
      config: data("get_config", "config-reads"), text: words(data("get_text", "config-reads")),
      theme: data("get_theme", "config-theme-reads"),
      accountText: words(data("get_text", "config-reads-account")))
  }

  /// Every state name the catalog lists, without its variant.
  static let names: Set<String> = {
    guard let catalog = try? catalog() else {
      return []
    }

    return Set(
      (catalog.entries.map(\.id) + catalog.accountEntries.map(\.id)).map {
        String($0.split(separator: "~")[0])
      })
  }()
}

extension AccountState {
  /// This state, after checking the catalog lists a state of its name.
  func inCatalog(sourceLocation: SourceLocation = #_sourceLocation) -> AccountState {
    let name = FormCatalog.accountStateName(self)

    #expect(
      CatalogCoverage.names.contains(name), "the form catalog has no state \(name)",
      sourceLocation: sourceLocation)

    return self
  }
}

extension SignInState {
  /// This state, after checking the catalog lists a state of its name.
  func inCatalog(sourceLocation: SourceLocation = #_sourceLocation)
    -> SignInState
  {
    let name = FormCatalog.stateName(self)
    let listed = CatalogCoverage.names.contains(name)

    #expect(
      listed, "the form catalog has no state \(name)",
      sourceLocation: sourceLocation)

    return self
  }
}
