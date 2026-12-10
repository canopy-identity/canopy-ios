import Foundation
import SwiftUI
import Testing

@testable import Canopy
@testable import CanopyUI

#if canImport(AppKit)
  import AppKit

  /// A button's, a link's, a method row's or a heading's words at the largest text size: they
  /// wrap between words, and a word wider than the space shrinks the words until it fits, never
  /// breaking inside it; a tab's label stays whole on its one line, shrinking as far as it must.
  /// Text that fits is drawn as it was.
  @MainActor
  @Suite("Whole words")
  struct FormWholeWordsTests {
    /// iOS's largest text size: the body's 53 points over its 17. The Mac draws no text size of
    /// its own, so these tests set the theme's sizes as `FormScale` does on an iPhone.
    private static let largest = 53.0 / 17.0
    private static let tall: CGFloat = 4000

    @Test("at the largest size a word wider than its button stays on one line, drawn smaller")
    func longWordShrinks() throws {
      let theme = try Self.theme(scale: Self.largest)
      let buttons = theme.metrics.buttons
      let padding = 2 * CGFloat(buttons.paddingInline)
      let word = "Continue"
      let font = theme.body(CGFloat(buttons.fontSize), buttons.fontWeight)
      let full = Self.size(Text(word).font(font), width: nil)
      let space = (full.width * 0.75).rounded(.down)

      // The words alone: one line, as wide as the space, at three quarters of their size.
      let fitted = Self.size(Text(word).font(font).wholeWords(word), width: space)

      #expect(fitted.width <= space)
      #expect(fitted.height < full.height)
      #expect(fitted.height > full.height * ResolvedTheme.Button.leastScale)

      // The button: as tall as one line of smaller words, where breaking the word would take two
      // lines at its size.
      let narrow = Self.size(Self.button(theme, word), width: space + padding)
      let wide = Self.size(Self.button(theme, word), width: full.width + padding + 40)

      #expect(narrow.height < wide.height)
    }

    @Test("at the largest size a two-word label wraps between its words at its size")
    func twoWordsWrap() throws {
      let theme = try Self.theme(scale: Self.largest)
      let buttons = theme.metrics.buttons
      let padding = 2 * CGFloat(buttons.paddingInline)
      let font = theme.body(CGFloat(buttons.fontSize), buttons.fontWeight)
      // Room for "Use a" and for "code", but not for both on one line.
      let space = Self.size(Text("Use a").font(font), width: nil).width + 2
      let label = "Use a code"

      #expect(Self.size(Text(label).font(font), width: nil).width > space)
      #expect(
        Self.size(Text(label).font(font).wholeWords(label), width: space)
          == Self.size(Text(label).font(font), width: space))
      #expect(
        Self.size(Self.button(theme, label), width: space + padding)
          == Self.size(Self.button(theme, "Use a\ncode"), width: space + padding))
    }

    @Test("a word too wide for the space shrinks no further than the least scale")
    func leastScale() throws {
      let theme = try Self.theme(scale: Self.largest)
      let buttons = theme.metrics.buttons
      let font = theme.body(CGFloat(buttons.fontSize), buttons.fontWeight)
      let word = "Authentication"
      let full = Self.size(Text(word).font(font), width: nil)
      let space = (full.width * 0.3).rounded(.down)
      let fitted = Self.size(Text(word).font(font).wholeWords(word), width: space)

      // At half its size the word is still wider than the space, so it takes more than a line.
      #expect(fitted.height > full.height * ResolvedTheme.Button.leastScale * 1.5)
    }

    @Test(
      "at the default size every button, link and method row in the catalog draws as it did",
      arguments: [CGFloat(320), CGFloat(375)])
    func defaultSizeUnchanged(_ screen: CGFloat) throws {
      let catalog = try CatalogCoverage.catalog()
      let theme = ResolvedTheme(theme: catalog.theme, environmentScheme: .light, width: screen)
      let metrics = theme.metrics
      let card = screen - 2 * CGFloat(metrics.compact.cardPaddingInline)
      let buttonSpace = card - 2 * CGFloat(metrics.buttons.paddingInline)
      let rows = metrics.methodRows
      let rowSpace =
        card - 2 * CGFloat(rows.paddingInline) - CGFloat(rows.iconSize) - CGFloat(rows.contentGap)
      let contents =
        catalog.entries.map { $0.content($0.fields, showsCancel: true) as Any }
        + catalog.accountEntries.map { $0.content($0.fields) as Any }
      var labels: [(text: String, font: Font, space: CGFloat)] = []

      for content in contents {
        Self.walk(content) { value in
          switch value {
          case let button as ButtonBlock:
            let font = theme.body(CGFloat(metrics.buttons.fontSize), metrics.buttons.fontWeight)

            for text in [button.label, button.busyLabel, button.doneLabel].compactMap({ $0 }) {
              labels.append((text, font, buttonSpace))
            }
          case let link as LinkBlock:
            labels.append(
              (
                link.label, theme.body(CGFloat(metrics.links.fontSize), metrics.links.fontWeight),
                card
              ))
          case let row as MethodRow:
            labels.append(
              (row.title, theme.body(CGFloat(rows.titleFontSize), rows.titleFontWeight), rowSpace))
            labels.append((row.detail, theme.body(CGFloat(rows.detailFontSize)), rowSpace))
          default:
            break
          }
        }
      }

      #expect(labels.count > 50)

      for label in labels {
        let plain = Self.size(Text(label.text).font(label.font), width: label.space)
        let fitted = Self.size(
          Text(label.text).font(label.font).wholeWords(label.text), width: label.space)

        #expect(fitted == plain, "\(label.text) at \(screen)")
      }
    }

    @Test("at the largest size a heading with a word wider than the card keeps it whole")
    func longHeadingWordShrinks() throws {
      let theme = try Self.theme(scale: Self.largest, width: 320)
      let size = theme.headingFontSize
      let font = theme.heading(size, theme.metrics.heading.fontWeight)
      let word = "verification"
      let heading = "Two-step \(word)"
      let longest = Self.size(Text(word).font(font), width: nil)
      let space = (longest.width * 0.75).rounded(.down)
      let plain = Self.size(Text(heading).font(font), width: space)
      let fitted = Self.size(Text(heading).font(font).wholeWords(heading), width: space)

      // Broken inside the long word, the heading takes a line more than with the word kept
      // whole and drawn smaller.
      #expect(fitted.width <= space)
      #expect(fitted.height < plain.height)
    }

    @Test("at the largest size both tab labels are whole on one line on a phone-width form")
    func tabLabelsWhole() throws {
      let theme = try Self.theme(scale: Self.largest, width: 320)
      let tabs = theme.metrics.tabs
      let font = theme.body(CGFloat(tabs.fontSize), tabs.fontWeight)
      let labels = try Self.tabLabels()
      let space = Self.tabLabelSpace(theme, screen: 320)

      #expect(labels.count == 2)

      for label in labels {
        let full = Self.size(Text(label).font(font), width: nil)
        let fitted = Self.size(Text(label).font(font).wholeLine(), width: space)

        // On one line, as wide as the space at most, drawn smaller: a label cut short with an
        // ellipsis would keep its full height.
        #expect(full.width > space, "\(label)")
        #expect(fitted.width <= space, "\(label)")
        #expect(fitted.height < full.height, "\(label)")
      }

      // A label too wide even at half its size shrinks further rather than being cut.
      let security = try #require(labels.first)
      let full = Self.size(Text(security).font(font), width: nil)
      let tight = (full.width * 0.3).rounded(.down)
      let fitted = Self.size(Text(security).font(font).wholeLine(), width: tight)

      #expect(fitted.width <= tight)
      #expect(fitted.height < full.height * ResolvedTheme.Button.leastScale)
    }

    @Test(
      "at the default size every heading and tab label in the catalog draws as it did",
      arguments: [CGFloat(320), CGFloat(375)])
    func defaultSizeHeadingsUnchanged(_ screen: CGFloat) throws {
      let catalog = try CatalogCoverage.catalog()
      let theme = ResolvedTheme(theme: catalog.theme, environmentScheme: .light, width: screen)
      let metrics = theme.metrics
      let card = screen - 2 * CGFloat(metrics.compact.cardPaddingInline)
      let headingFont = theme.heading(theme.headingFontSize, metrics.heading.fontWeight)
      let tabFont = theme.body(CGFloat(metrics.tabs.fontSize), metrics.tabs.fontWeight)
      let tabSpace = Self.tabLabelSpace(theme, screen: screen)
      var headings: [String] = []
      var tabs: [String] = []

      for entry in catalog.entries {
        let content = entry.content(entry.fields, showsCancel: true)

        headings.append(contentsOf: [content.heading].compactMap { $0 })
      }

      for entry in catalog.accountEntries {
        let content = entry.content(entry.fields)

        headings.append(contentsOf: [content.heading].compactMap { $0 })
        tabs.append(contentsOf: content.tabs?.tabs.map(\.label) ?? [])
      }

      #expect(headings.count > 20)
      #expect(!tabs.isEmpty)

      for heading in Set(headings) {
        #expect(
          Self.size(Text(heading).font(headingFont).wholeWords(heading), width: card)
            == Self.size(Text(heading).font(headingFont), width: card), "\(heading) at \(screen)")
      }

      for label in Set(tabs) {
        #expect(
          Self.size(Text(label).font(tabFont).wholeLine(), width: tabSpace)
            == Self.size(Text(label).font(tabFont).lineLimit(1), width: tabSpace),
          "\(label) at \(screen)")
      }
    }

    /// The account form's two tab labels, as the catalog's account screens show them.
    private static func tabLabels() throws -> [String] {
      let catalog = try CatalogCoverage.catalog()
      let tabs = catalog.accountEntries.lazy.compactMap { $0.content($0.fields).tabs }.first

      return try #require(tabs).tabs.map(\.label)
    }

    /// The space a tab's label has on a `screen` points wide phone: half the tab bar, past the
    /// tab's padding and its icon.
    private static func tabLabelSpace(_ theme: ResolvedTheme, screen: CGFloat) -> CGFloat {
      let metrics = theme.metrics
      let card = screen - 2 * CGFloat(metrics.compact.cardPaddingInline)
      let tab = (card - 2 * CGFloat(metrics.tabs.padding) - CGFloat(metrics.tabs.gap)) / 2

      return tab - 2 * ResolvedTheme.Tabs.paddingInline - ResolvedTheme.Tabs.iconSize
        - ResolvedTheme.Tabs.iconGap
    }

    /// The catalog's theme with its button, link, method row, heading and tab sizes `scale` times
    /// larger, for a `width` points wide screen.
    private static func theme(scale: Double, width: CGFloat = 375) throws -> ResolvedTheme {
      var answer = try FormFixtures.recordedAnswer("get_theme", inCase: "config-theme-reads")
      var metrics = try #require(answer["metrics"] as? [String: Any])

      func scaled(_ group: String, _ keys: [String]) throws {
        var values = try #require(metrics[group] as? [String: Any])

        for key in keys {
          values[key] = try #require(values[key] as? Double) * scale
        }

        metrics[group] = values
      }

      try scaled("buttons", ["font_size"])
      try scaled("links", ["font_size"])
      try scaled("method_rows", ["title_font_size", "detail_font_size"])
      try scaled("heading", ["font_size"])
      try scaled("compact", ["heading_font_size"])
      try scaled("tabs", ["font_size"])
      answer["metrics"] = metrics

      func data(_ call: String, _ caseName: String) throws -> Data {
        try JSONSerialization.data(
          withJSONObject: FormFixtures.recordedAnswer(call, inCase: caseName))
      }

      let catalog = try FormCatalog(
        config: data("get_config", "config-reads"), text: data("get_text", "config-reads"),
        theme: JSONSerialization.data(withJSONObject: answer))

      return ResolvedTheme(theme: catalog.theme, environmentScheme: .light, width: width)
    }

    private static func button(_ theme: ResolvedTheme, _ label: String) -> some View {
      ButtonBlockView(
        theme: theme,
        block: ButtonBlock(
          label: label, action: .openSignIn, style: .primary, isMain: true,
          accessibilityLabel: label),
        perform: { _ in })
    }

    /// `view`'s size offered `width`, or its own width where `width` is `nil`.
    private static func size<V: View>(_ view: V, width: CGFloat?) -> CGSize {
      NSHostingController(rootView: view.fixedSize(horizontal: width == nil, vertical: true))
        .sizeThatFits(in: CGSize(width: width ?? tall, height: tall))
    }

    /// Calls `visit` with `value` and every value inside it.
    private static func walk(_ value: Any, _ visit: (Any) -> Void) {
      visit(value)

      for child in Mirror(reflecting: value).children {
        walk(child.value, visit)
      }
    }
  }
#endif
