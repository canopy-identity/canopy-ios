import CoreGraphics
import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// The links and the mark under the card, as the web form's `footerLinks` draws them: the support,
/// terms and privacy links the branding sets, each only when its address is one the API takes,
/// then the attribution mark while the branding keeps it, and nothing when there is none.
@Suite("Form footer")
struct FormFooterTests {
  private static let support = "mailto:help@example.test"
  private static let terms = "https://example.test/terms"
  private static let privacy = "https://example.test/privacy"

  private static func flow(
    _ links: [String: Any?] = [:], attribution: Bool = false
  ) throws -> SignInFlow {
    let config = try FormFixtures.config { config in
      var branding = config["branding"] as? [String: Any] ?? [:]

      for key in ["support_url", "terms_url", "privacy_url"] {
        branding[key] = NSNull()
      }

      for (key, address) in links {
        branding[key] = address ?? NSNull()
      }

      branding["attribution"] = attribution
      config["branding"] = branding
    }

    return SignInFlow(
      config: config, words: Words(try FormFixtures.standInText()),
      platform: FormPlatform(passkeys: true, webAuthn: true), hasReturnURL: true)
  }

  /// The footer under `state`, as what each item draws: `link <words> <address>` or
  /// `mark <what a screen reader says>`; empty when nothing is drawn.
  private static func footer(
    _ flow: SignInFlow, _ state: SignInState = SignInState(.login(LoginPage(view: .password)))
  ) -> [String] {
    let content = Screens(flow: flow, fields: SignInFields()).describe(state.inCatalog())

    return (content.footer?.items ?? []).map(describe)
  }

  private static func describe(_ item: FormFooter.Item) -> String {
    switch item {
    case .link(let link): "link \(link.label) \(link.url.absoluteString)"
    case .attribution(let label): "mark \(label)"
    }
  }

  @Test("every link the branding sets, in order, then the mark")
  func everything() throws {
    let flow = try Self.flow(
      ["privacy_url": Self.privacy, "terms_url": Self.terms, "support_url": Self.support],
      attribution: true)

    #expect(
      Self.footer(flow) == [
        "link T(authHosted.shell.needHelp) \(Self.support)",
        "link T(authHosted.shell.terms) \(Self.terms)",
        "link T(authHosted.shell.privacy) \(Self.privacy)",
        "mark T(authHosted.shell.attribution)",
      ])
  }

  @Test("only the links the branding sets, and no mark when it is removed")
  func some() throws {
    #expect(
      Self.footer(try Self.flow(["privacy_url": Self.privacy])) == [
        "link T(authHosted.shell.privacy) \(Self.privacy)"
      ])
    #expect(
      Self.footer(try Self.flow(["support_url": "https://help.example.test"])) == [
        "link T(authHosted.shell.needHelp) https://help.example.test"
      ])
  }

  @Test("the mark alone while the branding keeps it")
  func markAlone() throws {
    #expect(
      Self.footer(try Self.flow(attribution: true)) == ["mark T(authHosted.shell.attribution)"])
  }

  @Test("nothing at all: no footer is drawn")
  func nothing() throws {
    #expect(Self.footer(try Self.flow()).isEmpty)
    #expect(try Self.flow().config.branding.attribution == false)
  }

  @Test("an address the API would not take for its field is not drawn")
  func refused() throws {
    let refused: [(String, String)] = [
      ("support_url", "help@example.test"),
      ("support_url", "http://example.test/help"),
      ("support_url", "mailto:help@example"),
      ("support_url", "mailto:help@example.test\n"),
      ("terms_url", "http://example.test/terms"),
      ("terms_url", "mailto:legal@example.test"),
      ("terms_url", "https:///terms"),
      ("terms_url", "https://example.test/a b"),
      ("privacy_url", "https://example.test/<privacy>"),
      ("privacy_url", "/privacy"),
    ]

    for (key, address) in refused {
      #expect(Self.footer(try Self.flow([key: address])).isEmpty, "\(key) \(address)")
    }
  }

  @Test("a policy address is https in any case, as the API reads it")
  func policyCase() throws {
    #expect(
      Self.footer(try Self.flow(["terms_url": "HTTPS://example.test/terms"])) == [
        "link T(authHosted.shell.terms) HTTPS://example.test/terms"
      ])
  }

  @Test("the same footer under every screen")
  func everyScreen() throws {
    let flow = try Self.flow(["terms_url": Self.terms], attribution: true)
    let expected = [
      "link T(authHosted.shell.terms) \(Self.terms)", "mark T(authHosted.shell.attribution)",
    ]
    let states: [SignInState] = [
      SignInState(.login(LoginPage(view: .password))),
      SignInState(.register(RegisterPage())),
      SignInState(.forgotPassword),
      SignInState(
        .signedIn(
          identity:
            DirectIdentity(
              id: "00000000-0000-4000-8000-000000000001", email: "ada@example.test",
              firstName: "Ada", lastName: "Lovelace"))),
    ]

    for state in states {
      #expect(Self.footer(flow, state) == expected, "\(FormCatalog.stateName(state))")
    }
  }

  @Test("a failed load draws the footer read before it failed, and none without the words")
  func failedLoad() throws {
    let config = try Self.flow(["terms_url": Self.terms]).config
    let words = Words(try FormFixtures.standInText())
    var failure = LoadFailure(
      error: .unreachable(url: URL(fileURLWithPath: "/"), reason: "offline"), message: "m",
      retry: "r", cancel: "c")

    #expect(failure.content(showsCancel: false).footer == nil)

    failure.footer = FormFooter(branding: config.branding, words: words)

    #expect(
      failure.content(showsCancel: false).footer?.items.map(Self.describe) == [
        "link T(authHosted.shell.terms) \(Self.terms)"
      ])
    #expect(FormFooter(branding: config.branding, words: nil) == nil)
    #expect(FormFooter(branding: nil, words: words) == nil)
  }

  /// In item order whatever the language: the web's row follows the page's direction and
  /// reverses nothing, so a right-to-left language runs the same rows from the right, as the
  /// layout direction draws them.
  @Test("rows fill in order and wrap where the next item does not fit")
  func rows() {
    let widths: [CGFloat?] = [80, 60, 70, 18]

    #expect(FooterRows.rows(widths: widths, available: 400, gap: 18) == [0..<4])
    #expect(FooterRows.rows(widths: widths, available: 220, gap: 18) == [0..<2, 2..<4])
    #expect(FooterRows.rows(widths: widths, available: 158, gap: 18) == [0..<2, 2..<4])
    #expect(FooterRows.rows(widths: widths, available: 157, gap: 18) == [0..<1, 1..<3, 3..<4])
  }

  @Test("an item wider than the row stands alone, and one row before anything is measured")
  func rowsEdges() {
    #expect(FooterRows.rows(widths: [300, 20], available: 200, gap: 18) == [0..<1, 1..<2])
    #expect(FooterRows.rows(widths: [80, nil], available: 100, gap: 18) == [0..<2])
    #expect(FooterRows.rows(widths: [80, 60], available: nil, gap: 18) == [0..<2])
    #expect(FooterRows.rows(widths: [], available: 100, gap: 18).isEmpty)
  }

  @Test("the catalog shows the footer's states")
  func catalog() throws {
    let catalog = try CatalogCoverage.catalog()
    let ids = Set(catalog.entries.map(\.id))

    let variants = [
      "footer", "footer-terms", "footer-links", "footer-attribution", "footer-refused",
    ]

    for variant in variants {
      #expect(ids.contains("sign-in/login-password~\(variant)"), "\(variant)")
    }

    #expect(
      catalog.loads.first { $0.id == "load/failed-footer" }.map { load in
        guard case .failed(let failure, _) = load.status else {
          return false
        }

        return failure.content(showsCancel: false).footer?.items.count == 4
      } == true)
  }
}
