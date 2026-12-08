import CryptoKit
import Foundation

/// Canopy's CAPTCHA: a proof-of-work challenge the API signs (ALTCHA, `PBKDF2/SHA-256`). The
/// answer is the counter whose derived key starts with the challenge's key prefix; finding it
/// takes the device some work, and checking it takes the API one derivation.
enum CaptchaSolver {
  /// The one algorithm the API issues.
  static let algorithm = "PBKDF2/SHA-256"

  /// The `captcha_token` that answers `challenge`: standard base64 of the JSON
  /// `{ "challenge": { "parameters", "signature" }, "solution": { "counter", "derivedKey" } }`,
  /// with the parameters sent back exactly as they arrived, since the API checks their signature.
  ///
  /// Checks for cancellation at each counter tried, and throws `CancellationError` when the task
  /// is cancelled.
  static func token(answering challenge: JSONValue) throws -> String {
    guard let parameters = challenge["parameters"], let signature = challenge["signature"],
      let algorithm = parameters["algorithm"]?.stringValue,
      let nonce = parameters["nonce"]?.stringValue.flatMap(hexBytes),
      let salt = parameters["salt"]?.stringValue.flatMap(hexBytes),
      let prefix = parameters["keyPrefix"]?.stringValue.flatMap(hexBytes),
      let cost = parameters["cost"]?.numberValue, cost >= 1, cost <= 10_000_000,
      let keyLength = parameters["keyLength"]?.numberValue, keyLength >= 1, keyLength <= 1024,
      !prefix.isEmpty, prefix.count <= Int(keyLength)
    else {
      throw CanopyError.clientRefusal(
        "captcha_unsupported", "The CAPTCHA challenge could not be read.")
    }

    guard algorithm == Self.algorithm else {
      throw CanopyError.clientRefusal(
        "captcha_unsupported", "The CAPTCHA challenge uses \(algorithm), which is not handled.")
    }

    let (counter, derivedKey) = try solve(
      nonce: nonce, salt: salt, cost: Int(cost), keyLength: Int(keyLength), prefix: prefix)
    let payload = JSONValue.object([
      "challenge": .object(["parameters": parameters, "signature": signature]),
      "solution": .object([
        "counter": .number(Double(counter)),
        "derivedKey": .string(hex(derivedKey)),
      ]),
    ])

    return try JSONEncoder().encode(payload).base64EncodedString()
  }

  /// The first counter, from zero, whose key derived from `nonce` followed by the counter as a
  /// big-endian 32-bit number starts with `prefix`, and that key.
  static func solve(nonce: [UInt8], salt: [UInt8], cost: Int, keyLength: Int, prefix: [UInt8])
    throws -> (counter: Int, derivedKey: [UInt8])
  {
    for counter in 0...Int(UInt32.max) {
      try Task.checkCancellation()

      let value = UInt32(counter)
      let password =
        nonce + [
          UInt8(value >> 24), UInt8(value >> 16 & 0xff), UInt8(value >> 8 & 0xff),
          UInt8(value & 0xff),
        ]
      let key = pbkdf2(password: password, salt: salt, iterations: cost, length: keyLength)

      if key.starts(with: prefix) {
        return (counter, key)
      }
    }

    throw CanopyError.clientRefusal("captcha_unsupported", "No answer to the CAPTCHA was found.")
  }

  /// PBKDF2 with HMAC-SHA256 (RFC 8018), built on CryptoKit, which has no PBKDF2 of its own.
  static func pbkdf2(password: [UInt8], salt: [UInt8], iterations: Int, length: Int) -> [UInt8] {
    let key = SymmetricKey(data: password)
    let keyed = HMAC<SHA256>(key: key)
    var output: [UInt8] = []
    var block: UInt32 = 1

    while output.count < length {
      var first = keyed

      first.update(data: salt)
      first.update(data: [
        UInt8(block >> 24), UInt8(block >> 16 & 0xff), UInt8(block >> 8 & 0xff),
        UInt8(block & 0xff),
      ])

      var previous = Array(first.finalize())
      var result = previous

      for _ in 1..<max(iterations, 1) {
        var next = keyed

        next.update(data: previous)
        previous = Array(next.finalize())

        for index in result.indices {
          result[index] ^= previous[index]
        }
      }

      output += result
      block += 1
    }

    return Array(output.prefix(length))
  }

  static func hexBytes(_ text: String) -> [UInt8]? {
    let characters = Array(text.utf8)

    guard characters.count.isMultiple(of: 2) else {
      return nil
    }

    var bytes: [UInt8] = []

    bytes.reserveCapacity(characters.count / 2)

    for index in stride(from: 0, to: characters.count, by: 2) {
      guard let high = nibble(characters[index]), let low = nibble(characters[index + 1]) else {
        return nil
      }

      bytes.append(high << 4 | low)
    }

    return bytes
  }

  static func hex(_ bytes: [UInt8]) -> String {
    let digits = Array("0123456789abcdef")

    return String(bytes.flatMap { [digits[Int($0 >> 4)], digits[Int($0 & 0x0f)]] })
  }

  private static func nibble(_ character: UInt8) -> UInt8? {
    switch character {
    case UInt8(ascii: "0")...UInt8(ascii: "9"):
      return character - UInt8(ascii: "0")
    case UInt8(ascii: "a")...UInt8(ascii: "f"):
      return character - UInt8(ascii: "a") + 10
    case UInt8(ascii: "A")...UInt8(ascii: "F"):
      return character - UInt8(ascii: "A") + 10
    default:
      return nil
    }
  }
}
