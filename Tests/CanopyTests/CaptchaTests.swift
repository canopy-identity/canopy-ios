import CryptoKit
import Foundation
import Testing

@testable import Canopy

/// The CAPTCHA answer, checked against a challenge made the way Canopy's API makes one, with its
/// answer worked out by the same code the API uses to check it.
@Suite("CAPTCHA")
struct CaptchaTests {
  static let parameters: JSONValue = .object([
    "algorithm": .string("PBKDF2/SHA-256"),
    "cost": .number(1000),
    "expiresAt": .number(4_102_444_800),
    "keyLength": .number(32),
    "keyPrefix": .string("c39204c1a98841eef7d11cec3d24c6f3"),
    "keySignature": .string("2c5ed169b896131fe26e46b7d21660c88cc03281ad56c18dff5b880920dbcfb4"),
    "nonce": .string("ce969fb72a9fecaba942e5da0fb787fb"),
    "salt": .string("955907a02b96353f877361c7bbac7749"),
  ])
  static let signature = "016745fbd3f13b11f1e112f20f191764efd99d6b4af20a873894151b77bfb9f8"
  static let derivedKey = "c39204c1a98841eef7d11cec3d24c6f3474b52429d8bd4f3caf0053896f50e18"

  @Test("finds the counter Canopy expects")
  func solves() throws {
    let (counter, key) = try CaptchaSolver.solve(
      nonce: CaptchaSolver.hexBytes("ce969fb72a9fecaba942e5da0fb787fb") ?? [],
      salt: CaptchaSolver.hexBytes("955907a02b96353f877361c7bbac7749") ?? [],
      cost: 1000,
      keyLength: 32,
      prefix: CaptchaSolver.hexBytes("c39204c1a98841eef7d11cec3d24c6f3") ?? []
    )

    #expect(counter == 37)
    #expect(CaptchaSolver.hex(key) == Self.derivedKey)

    // The API's check: the key, signed with its secret, is the challenge's key signature.
    let signed = HMAC<SHA256>.authenticationCode(
      for: key, using: SymmetricKey(data: Data("conformance-key-secret".utf8)))

    #expect(CaptchaSolver.hex(Array(signed)) == Self.parameters["keySignature"]?.stringValue)
  }

  @Test("PBKDF2 matches RFC 7914's HMAC-SHA256 vector")
  func pbkdf2() {
    let key = CaptchaSolver.pbkdf2(
      password: Array("passwd".utf8), salt: Array("salt".utf8), iterations: 1, length: 64)

    #expect(
      CaptchaSolver.hex(key)
        == "55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc"
        + "49ca9cccf179b645991664b39d77ef317c71b845b1e30bd509112041d3a19783")
  }

  @Test("the token sends the challenge back as it came, with the answer")
  func token() throws {
    let challenge = JSONValue.object([
      "parameters": Self.parameters, "signature": .string(Self.signature),
    ])
    let token = try CaptchaSolver.token(answering: challenge)
    let decoded = try JSONDecoder().decode(
      JSONValue.self, from: try #require(Data(base64Encoded: token)))

    #expect(decoded["challenge"]?["parameters"] == Self.parameters)
    #expect(decoded["challenge"]?["signature"]?.stringValue == Self.signature)
    #expect(decoded["solution"]?["counter"]?.numberValue == 37)
    #expect(decoded["solution"]?["derivedKey"]?.stringValue == Self.derivedKey)
  }

  @Test("an algorithm it does not know is refused")
  func unknownAlgorithm() {
    let challenge = JSONValue.object([
      "parameters": .object([
        "algorithm": .string("SHA-256"), "cost": .number(1), "keyLength": .number(32),
        "keyPrefix": .string("00"), "nonce": .string("00"), "salt": .string("00"),
      ]),
      "signature": .string("00"),
    ])

    #expect {
      try CaptchaSolver.token(answering: challenge)
    } throws: { error in
      (error as? CanopyError)?.code == "captcha_unsupported"
    }
  }

  @Test("cancelling the task stops the work")
  func cancels() async {
    let work = Task {
      try CaptchaSolver.solve(
        nonce: [0], salt: [0], cost: 1, keyLength: 32, prefix: Array(repeating: 0xff, count: 32))
    }

    work.cancel()

    await #expect(throws: CancellationError.self) { try await work.value }
  }
}
