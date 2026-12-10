import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// The form reads every string by key from the Environment's text, fills its placeholders the
/// way the hosted pages do, and words every refusal, as the web form's `Words` does.
@Suite("Form words")
struct FormWordsTests {
  private static func words(_ texts: [String: String], refusals: [String: String] = [:]) -> Words {
    Words(DirectAuthText(language: "en", direction: .ltr, texts: texts, refusals: refusals))
  }

  private static func rateLimited(after seconds: Double?) -> CanopyError {
    .refused(
      code: "request.rate_limited", description: nil, status: 429, retryAfterSeconds: seconds,
      details: nil)
  }

  @Test("a key the text does not hold reads as the key itself")
  func missingKeyIsTheKey() {
    let words = Self.words([:])

    #expect(words.get(.loginEmailLabel) == "authHosted.login.emailLabel")
    #expect(words.get(raw: "signupFields.team.label") == "signupFields.team.label")
  }

  @Test("{{name}} is filled, and a placeholder with no value is left as written")
  func placeholders() throws {
    let words = Words(try FormFixtures.text())

    #expect(
      words.get(.profileSignedInAs, ["email": "noor@example.com"])
        == "Signed in as noor@example.com.")
    #expect(words.get(.profileSignedInAs, ["name": "Noor"]) == "Signed in as {{email}}.")
    #expect(words.get(.profileSignedInAs) == "Signed in as {{email}}.")
  }

  @Test("the plural form takes the =1 case for one, and other for the rest")
  func plurals() throws {
    let words = Words(try FormFixtures.text())

    #expect(
      words.get(.mfaChallengeRememberDeviceLabel, ["days": 1]) == "Remember this device for 1 day")
    #expect(
      words.get(.mfaChallengeRememberDeviceLabel, ["days": 30])
        == "Remember this device for 30 days")
    #expect(
      words.get(.mfaChallengeRememberDeviceLabel, ["days": "1"]) == "Remember this device for 1 day"
    )
  }

  @Test("a plural form whose count has no value is left as written")
  func pluralWithoutValue() {
    let text = "Wait {minutes, plural, =1 {# minute} other {# minutes}}."

    #expect(interpolate(text, ["days": 2]) == text)
    #expect(
      interpolate("{{a}} and {n, plural, =2 {two} other {#}}", ["a": "x", "n": 2]) == "x and two")
  }

  @Test("a 429 says how many minutes to wait, rounded up from Retry-After, at least one")
  func tooManyAttempts() throws {
    let words = Words(try FormFixtures.text())
    let twoMinutes = words.refusal(Self.rateLimited(after: 61))

    #expect(twoMinutes.tone == .error)
    #expect(twoMinutes.title == "Too many attempts")
    #expect(twoMinutes.text == "For your security, wait 2 minutes before trying again.")
    #expect(
      words.refusal(Self.rateLimited(after: 30)).text
        == "For your security, wait 1 minute before trying again.")
    #expect(
      words.refusal(Self.rateLimited(after: nil)).text
        == "For your security, wait 1 minute before trying again.")
    #expect(
      words.refusal(Self.rateLimited(after: 600)).text
        == "For your security, wait 10 minutes before trying again.")
  }

  @Test("a refusal whose code the text words reads its sentence")
  func knownRefusal() throws {
    let words = Words(try FormFixtures.text())
    let refused = CanopyError.refused(
      code: "auth.invalid_credentials", description: nil, status: 401, retryAfterSeconds: nil,
      details: nil)

    #expect(
      words.refusal(refused)
        == FormMessage(tone: .error, text: "That email or password is incorrect."))
  }

  @Test("a refusal with no sentence, or an error with no answer, reads the generic error")
  func unknownRefusal() throws {
    let words = Words(try FormFixtures.text())
    let generic = "Something went wrong. Please try again."
    let refused = CanopyError.refused(
      code: "auth.something_new", description: nil, status: 400, retryAfterSeconds: nil,
      details: nil)
    let unreachable = CanopyError.unreachable(
      url: try #require(URL(string: "https://auth.example.test")), reason: "offline")

    #expect(words.refusal(refused) == FormMessage(tone: .error, text: generic))
    #expect(words.refusal(unreachable).text == generic)
    #expect(words.refusal(CancellationError()).text == generic)
  }

  @Test("every key the form reads is in the text the API serves the sign-in form")
  func servedKeysAreServed() throws {
    let texts = try FormFixtures.text().texts
    let missing = WordingKey.allCases.filter { texts[$0.rawValue] == nil }.map(\.rawValue)

    #expect(missing.isEmpty, "The text read does not serve: \(missing)")
  }
}
