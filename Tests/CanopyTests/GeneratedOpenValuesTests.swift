import Foundation
import Testing

@testable import Canopy

/// A string enum in the OpenAPI documents is generated as an open type, so a
/// value the API adds after a release still decodes in an app already shipped.
@Suite("Generated open string values")
struct GeneratedOpenValuesTests {
  @Test("a value the document does not name decodes and encodes back unchanged")
  func unnamedValueRoundTrips() throws {
    let json = Data(#"{"permission":"deals.read","scope":"organization_wide"}"#.utf8)
    let check = try JSONDecoder().decode(IdentityPermissionCheck.self, from: json)

    #expect(check.scope.rawValue == "organization_wide")
    #expect(check.scope != .node)
    #expect(check.scope != .appWide)

    let encoded = try JSONEncoder().encode(check)
    let object = try #require(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])

    #expect(object["scope"] as? String == "organization_wide")
  }

  @Test("a value the document names decodes to its constant")
  func namedValueDecodesToConstant() throws {
    let json = Data(#"{"permission":"deals.read","scope":"app_wide"}"#.utf8)
    let check = try JSONDecoder().decode(IdentityPermissionCheck.self, from: json)

    #expect(check.scope == .appWide)
  }
}
