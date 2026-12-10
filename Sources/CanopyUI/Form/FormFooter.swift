import Canopy
import Foundation

/// What the form draws under its card, as the web form's `footerLinks` does: the support, terms
/// and privacy links the branding sets, in that order, each only when its address is one the API
/// takes for its field, then the attribution mark while the branding keeps it. `nil` when there is
/// none of it, and without the words, which the web form also needs to draw any of it.
struct FormFooter: Equatable, Sendable {
  /// A link that opens outside the form.
  struct Link: Equatable, Sendable {
    let label: String
    let url: URL
  }

  /// One thing in the footer's row, in the order it is drawn.
  enum Item: Equatable, Sendable {
    case link(Link)
    /// The attribution mark, with what a screen reader says for it.
    case attribution(String)
  }

  let items: [Item]

  init?(branding: DirectAuthBranding?, words: Words?) {
    guard let branding, let words else {
      return nil
    }

    let entries: [(String?, WordingKey, FooterAddress)] = [
      (branding.supportURL, .shellNeedHelp, .support),
      (branding.termsURL, .shellTerms, .policy),
      (branding.privacyURL, .shellPrivacy, .policy),
    ]
    var items: [Item] = entries.compactMap { address, key, rule in
      guard let address, rule.admits(address), let url = URL(string: address) else {
        return nil
      }

      return .link(Link(label: words.get(key), url: url))
    }

    if branding.attribution {
      items.append(.attribution(words.get(.shellAttribution)))
    }

    guard !items.isEmpty else {
      return nil
    }

    self.items = items
  }

  var links: [Link] {
    items.compactMap { item in
      if case .link(let link) = item {
        return link
      }

      return nil
    }
  }

  /// What a screen reader says for the attribution mark, when it is drawn.
  var attribution: String? {
    items.lazy.compactMap { item -> String? in
      if case .attribution(let label) = item {
        return label
      }

      return nil
    }.first
  }
}

/// The addresses the API takes for a footer link, as the web form checks them before drawing one.
enum FooterAddress {
  /// `support_url`: an https address or a `mailto:` address (`SUPPORT_ADDRESS`).
  case support
  /// `terms_url` and `privacy_url`: an absolute https address, `https` in any case, with no space,
  /// `<` or `>` (`POLICY_ADDRESS`).
  case policy

  // `\z` where the web's pattern ends in `$`: without the multiline flag JavaScript's `$` is the
  // end of the address, where ICU's would also stand before a final line break.
  private static let supportRule = try? NSRegularExpression(
    pattern: #"^(https://\S+|mailto:[^\s@]+@[^\s@]+\.[^\s@]+)\z"#)
  private static let policyRule = try? NSRegularExpression(
    pattern: #"^https://[^\s<>/?#][^\s<>]*\z"#, options: .caseInsensitive)

  func admits(_ address: String) -> Bool {
    let rule = self == .support ? FooterAddress.supportRule : FooterAddress.policyRule
    let whole = NSRange(address.startIndex..., in: address)

    return rule?.firstMatch(in: address, range: whole) != nil
  }
}
