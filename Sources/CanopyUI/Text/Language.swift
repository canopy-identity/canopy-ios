import Foundation

/// The language a tag asks for, matched to what the Environment offers: the tag itself, then the
/// tag without an Apple script subtag (`zh-Hans-CN` as `zh-CN`), then the part before the first
/// hyphen, each compared without regard to case.
private func offered(_ wanted: String, _ languages: [String]) -> String? {
  for tag in [wanted, withoutScript(wanted)] {
    let lower = tag.lowercased()

    if let exact = languages.first(where: { $0.lowercased() == lower }) {
      return exact
    }
  }

  let base =
    wanted.lowercased().split(separator: "-", omittingEmptySubsequences: false).first
    .map(String.init) ?? ""

  return languages.first { $0.lowercased() == base }
}

/// `tag` without its script subtag: the four-letter part after the language that iOS reports
/// (`zh-Hans-CN`, `sr-Latn`) and an Environment's language tags do not carry.
private func withoutScript(_ tag: String) -> String {
  let parts = tag.split(separator: "-", omittingEmptySubsequences: false)

  guard parts.count > 1, parts[1].count == 4, parts[1].allSatisfy(\.isLetter) else {
    return tag
  }

  return ([parts[0]] + parts.dropFirst(2)).joined(separator: "-")
}

/// The language to show: the one asked for when the Environment offers it, else the device's
/// first that it offers, else its default.
///
/// - Parameters:
///   - requested: the language the app asked for, if any.
///   - offered: the languages the Environment offers (`DirectAuthConfig.languages`).
///   - defaultLanguage: the Environment's default language.
///   - device: the device's languages in order of preference (`Locale.preferredLanguages`).
func chooseLanguage(
  requested: String?,
  offered languages: [String],
  defaultLanguage: String,
  device: [String] = Locale.preferredLanguages
) -> String {
  for wanted in [requested] + device.map(Optional.some) {
    guard let wanted, !wanted.isEmpty else {
      continue
    }

    if let found = offered(wanted, languages) {
      return found
    }
  }

  return defaultLanguage
}
