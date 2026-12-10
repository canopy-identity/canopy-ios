import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// The Direct API conformance cases played through the form, as a person would: every case
/// whose calls are all ones the form makes, and whose capabilities `CanopyDirectClient` has, is
/// either replayed here or listed below with why the form cannot play it.
@Suite("Form conformance")
struct FormReplayTests {
  /// The cases the form plays differently from a bare call, by name, with why.
  static let notPlayable: [String: String] = [
    "sign-in-captcha":
      "the form solves the CAPTCHA itself whenever the Environment requires one, so it never "
      + "sends a sign-in without a token, nor the case's unsolved one",
    "sign-in-email-code-captcha":
      "the form solves the CAPTCHA itself whenever the Environment requires one, so it never "
      + "asks for a code without a token, nor the case's unsolved one",
    "sign-up-captcha":
      "the form solves the CAPTCHA itself whenever the Environment requires one, so it never "
      + "signs up without a token, nor the case's unsolved one",
    "sign-in-email-code-invalid":
      "its last step signs in with a code for an address the form sent no code to",
    "sign-in-email-code-disabled":
      "it signs in with a code after asking for one was refused; the form then has no code field",
    "sign-up-verify-with-code":
      "its last step verifies the address again after it was verified; the form has moved to "
      + "signing in",
    "password-reset-code-refused":
      "it resets with a code before asking for one, and again after the password changed; the "
      + "form takes a code only between the two",
    "sign-in-validation-refused":
      "it signs in with an address that holds no @; the form stops that before sending, as the "
      + "browser's own check of an email field does",
    "next-steps-validation-refused":
      "every step answers a challenge, a setup or a profile no sign-in in the case reached",
    "next-steps-rate-limited":
      "every step answers a challenge, a setup or a profile no sign-in in the case reached",
    "security-key-enrollment-not-allowed":
      "it sets up a security key where the setup does not offer one; the form shows only the "
      + "ways offered",
    "mfa-remember-device-kept-native":
      "it reopens the app partway (a reload), which this driver does not play",
    "start-restores-session-native":
      "it reopens the app partway (a reload), which this driver does not play",
    "revoke-all-sessions-native":
      "it reopens the app partway (a reload), which this driver does not play",
    "verify-email-link-refused":
      "its last step resends a link the API called not valid; the form offers only signing in "
      + "there",
    "email-routes-custom-domain-key-mismatch":
      "it signs in with a code after asking for one was refused; the form then has no code field",
    "email-routes-validation-refused":
      "it signs in with a code after asking for one was refused; the form then has no code field",
    "email-routes-rate-limited":
      "it signs in with a code after asking for one was refused; the form then has no code field",
    "email-routes-unknown-publishable-key":
      "it verifies an address with a code on no screen that asks for one",
    "invitation-identity-refused":
      "it accepts invitations it never read; the form reads an invitation before it offers "
      + "Accept",
    "invitation-not-available":
      "it accepts an invitation it never read; the form reads an invitation before it offers "
      + "Accept",
    "invitation-validation-refused":
      "it reads an invitation with no token, which the form answers as not valid without "
      + "asking, and accepts naming a language that is no tag; the form names the language it "
      + "shows",
  ]

  /// The cases the form plays only in part: the steps, by index, it cannot make, and why. The
  /// rest of each case is played, so what the form can reach of it is checked.
  static let partlyPlayable: [String: (steps: Set<Int>, reason: String)] = [
    "mfa-challenge-locked": (
      [7, 8, 9],
      "its last steps answer the challenge after it locked; the form then offers only the way back"
    ),
    "mfa-security-key-locked": (
      [2, 3, 4, 5, 6],
      "it answers again after the key's answer was refused as not valid, which ends the "
        + "challenge as expired; the form then offers only the way back"
    ),
    "mfa-factor-not-available": (
      [1, 2],
      "it asks for, and answers with, an emailed code on a challenge that does not offer one; "
        + "the form shows only the factors offered"
    ),
    "mfa-security-key-not-available": (
      [1],
      "it answers with a security key on a challenge that does not offer one; the form shows "
        + "only the factors offered"
    ),
    "next-steps-membership-required": (
      [7, 8, 9, 10],
      "it answers steps of sign-ins the case started earlier; the form holds only the latest"
    ),
    "next-steps-staff-entry-refused": (
      [7, 8, 9, 10],
      "it answers steps of sign-ins the case started earlier; the form holds only the latest"
    ),
    "next-steps-removed-from-environment": (
      [7, 8, 9, 10],
      "it answers steps of sign-ins the case started earlier; the form holds only the latest"
    ),
    "invitation-activate-sign-up-fields": (
      [1, 2],
      "its first acceptances leave a required answer and then the password empty, which the "
        + "form's own checks stop before anything is sent"
    ),
    "invitation-add-to-app": (
      [3],
      "it accepts again after the invitation was accepted; the form then offers only signing in"
    ),
    "invitation-link-refused": (
      [1, 3, 5, 7],
      "it accepts each invitation the API refused to read; the form then says why and offers "
        + "no Accept"
    ),
    "invitation-offer-withdrawn": (
      [1, 3, 5],
      "it accepts each invitation the API refused to read; the form then says why and offers "
        + "no Accept"
    ),
    "invitation-answered-by-hand": (
      [1, 2],
      "it accepts an invitation the API refused to read; the form then says why and offers "
        + "no Accept"
    ),
    "passkeys-next-steps-refused": (
      [2, 6, 10],
      "it answers each challenge after a later sign-in moved on to a setup; the form holds only "
        + "the latest"
    ),
  ]

  /// Every case the form's calls cover and the client's capabilities reach.
  static var covered: [String] {
    DirectConformanceTests.cases.compactMap { testCase in
      guard let name = testCase["name"]?.string,
        Set((testCase["requires"]?.array ?? []).compactMap(\.string)).isSubset(
          of: DirectConformanceTests.capabilities)
      else {
        return nil
      }

      let steps = (testCase["steps"]?.array ?? []).filter {
        $0["advance_clock_seconds"] == nil && $0["reload"] == nil
      }
      let calls = steps.map { $0["call"]?["name"]?.string }
      let made = FormReplay.playable.union(FormReplay.appCalls)

      guard calls.allSatisfy({ $0.map(made.contains) ?? false }),
        calls.contains(where: { $0.map(FormReplay.playable.contains) ?? false })
      else {
        return nil
      }

      return name
    }
  }

  static var played: [String] {
    covered.filter { notPlayable[$0] == nil }
  }

  static var skipReason: Comment {
    Comment(
      rawValue: "Not played, because the form makes these calls differently: "
        + notPlayable.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(
          separator: "; ")
        + ". Played in part: "
        + partlyPlayable.sorted { $0.key < $1.key }.map {
          "\($0.key), steps \($0.value.steps.sorted()) left out: \($0.value.reason)"
        }.joined(separator: "; "))
  }

  /// Listed, and reported as skipped with the reason, so a case the form cannot play is never
  /// counted as run.
  @Test(
    "case skipped",
    .disabled(FormReplayTests.skipReason),
    arguments: FormReplayTests.notPlayable.keys.sorted()
  )
  func skipped(_ name: String) {}

  /// Listed, and reported with the steps left out and why, so a step the form cannot make is
  /// never counted as run.
  @Test(
    "steps left out",
    .disabled(FormReplayTests.skipReason),
    arguments: FormReplayTests.partlyPlayable.keys.sorted()
  )
  func partlySkipped(_ name: String) {}

  @Test("every case the form's calls cover is played or explained")
  func everyCoveredCaseIsAccountedFor() {
    #expect(Set(Self.notPlayable.keys).isSubset(of: Set(Self.covered)))
    #expect(Set(Self.partlyPlayable.keys).isSubset(of: Set(Self.played)))
    #expect(Self.played.count > 30)
  }

  @Test("case", arguments: FormReplayTests.played)
  func replay(_ name: String) async throws {
    let testCase = try #require(DirectConformanceTests.cases.first { $0["name"]?.string == name })
    let replay = try await FormReplay(testCase, skipping: Self.partlyPlayable[name]?.steps ?? [])

    await replay.run()

    let problems = await replay.problems

    #expect(problems.isEmpty, "\(problems.joined(separator: "\n"))")
  }
}
