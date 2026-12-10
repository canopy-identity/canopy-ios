import Foundation
import Testing

@testable import CanopyUI

/// The form shows the language the app asks for when the Environment offers it, else the device's
/// first that it offers, else the Environment's default, as the web form chooses; and writes
/// numbers, lists and dates in the language it shows.
@Suite("Form language")
struct FormLanguageTests {
  @Test("the language the app asks for wins when the Environment offers it")
  func requested() {
    let chosen = chooseLanguage(
      requested: "fr", offered: ["en", "fr", "de"], defaultLanguage: "en", device: ["de-DE"])

    #expect(chosen == "fr")
  }

  @Test("a language the Environment does not offer is passed over for the device's")
  func requestedNotOffered() {
    let chosen = chooseLanguage(
      requested: "ja", offered: ["en", "de"], defaultLanguage: "en", device: ["de"])

    #expect(chosen == "de")
  }

  @Test("the device's language matches exactly, whatever its case, in the Environment's spelling")
  func exactDeviceMatch() {
    let chosen = chooseLanguage(
      requested: nil, offered: ["en", "pt-BR", "pt"], defaultLanguage: "en", device: ["pt-br"])

    #expect(chosen == "pt-BR")
  }

  @Test("the part before the first hyphen matches when the whole tag does not")
  func baseLanguageMatch() {
    let chosen = chooseLanguage(
      requested: nil, offered: ["en", "fr"], defaultLanguage: "en", device: ["fr-CA", "en-US"])

    #expect(chosen == "fr")
  }

  @Test("an Apple script subtag is dropped before matching")
  func scriptSubtag() {
    let region = chooseLanguage(
      requested: nil, offered: ["en", "zh-CN"], defaultLanguage: "en", device: ["zh-Hans-CN"])
    let base = chooseLanguage(
      requested: nil, offered: ["en", "zh"], defaultLanguage: "en", device: ["zh-Hant-TW"])
    let scriptOffered = chooseLanguage(
      requested: nil, offered: ["en", "zh-Hant"], defaultLanguage: "en", device: ["zh-Hant"])

    #expect(region == "zh-CN")
    #expect(base == "zh")
    #expect(scriptOffered == "zh-Hant")
  }

  @Test("the Environment's default when nothing asked for is offered")
  func defaultLanguage() {
    let chosen = chooseLanguage(
      requested: "ja", offered: ["en", "fr"], defaultLanguage: "fr", device: ["de-DE", "es"])

    #expect(chosen == "fr")
    #expect(
      chooseLanguage(requested: "", offered: ["en"], defaultLanguage: "en", device: []) == "en")
  }

  @Test("numbers and \"or\" lists are written in the language shown")
  func numbersAndLists() {
    let english = Formats(language: "en")

    #expect(english.number(5000) == "5,000")
    #expect(english.number(2.5) == "2.5")
    #expect(english.orList(["a password", "a code", "SSO"]) == "a password, a code, or SSO")
  }

  @Test("an invitation's day is written day first in English, in UTC")
  func inviteDate() {
    let english = Formats(language: "en")

    #expect(english.inviteDate("2026-11-03T23:30:00.000Z") == "3 November 2026")
    #expect(english.inviteDate("2026-11-03T00:00:00Z") == "3 November 2026")
    #expect(english.inviteDate("not a date") == "not a date")
  }
}
