import Foundation
import Testing

@testable import Canopy

/// The error body's `data` is a free-form object: its fields depend on the
/// error's code, so the document names none and it decodes as it arrives.
@Suite("Generated error body")
struct GeneratedErrorBodyTests {
  private static let fields =
    #""statusCode":409,"code":"version_mismatch","message":"The record changed","#
    + #""timestamp":"2026-12-04T12:00:00.000Z","path":"/portal/v1/me","method":"PATCH","#
    + #""correlation_id":null"#

  @Test("the detail a refusal carries decodes, whatever its fields")
  func dataDecodes() throws {
    let json = Data(
      "{\(Self.fields),\"data\":{\"current\":{\"version\":4},\"attempted_version\":3}}".utf8)
    let body = try JSONDecoder().decode(ApiErrorBody.self, from: json)

    #expect(body.statusCode == 409)
    #expect(body.data?["attempted_version"] == .number(3))
    #expect(body.data?["current"]?["version"] == .number(4))
  }

  @Test("an error that carries no detail decodes without it")
  func dataIsOptional() throws {
    let body = try JSONDecoder().decode(ApiErrorBody.self, from: Data("{\(Self.fields)}".utf8))

    #expect(body.data == nil)
    #expect(body.correlationID == nil)
  }
}
