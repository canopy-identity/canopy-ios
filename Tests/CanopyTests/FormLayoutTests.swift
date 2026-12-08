import Foundation
import SwiftUI
import Testing

@testable import Canopy
@testable import CanopyUI

#if canImport(AppKit)
  import AppKit

  /// Every block, and the column of a screen's parts, is as tall as what it holds: offered more
  /// height than it needs, it takes none of it. A view that stretched would swallow the space
  /// below a short screen, as a password field's Show button once did.
  @MainActor
  @Suite("Form layout")
  struct FormLayoutTests {
    private static let width: CGFloat = 375
    private static let tall: CGFloat = 4000

    @Test(
      "no block and no column grows to the height it is offered", arguments: ["block", "column"])
    func nothingStretches(_ what: String) throws {
      let catalog = try CatalogCoverage.catalog()
      let theme = ResolvedTheme(
        theme: catalog.theme, environmentScheme: .light, width: Self.width)

      for entry in catalog.entries {
        let sections = entry.content(entry.fields, showsCancel: true).drawnSections
        let pieces: [[[Block]]] =
          what == "column" ? [sections] : sections.flatMap { $0 }.map { [[$0]] }

        for piece in pieces {
          let offered = Self.height(LayoutHarness(theme: theme, sections: piece, fixed: false))
          let needed = Self.height(LayoutHarness(theme: theme, sections: piece, fixed: true))

          #expect(
            offered <= needed + 1,
            "\(entry.id): \(Self.kinds(piece)) takes \(offered) of \(Self.tall), needs \(needed)")
        }
      }
    }

    private static func height(_ view: LayoutHarness) -> CGFloat {
      NSHostingController(rootView: view)
        .sizeThatFits(in: CGSize(width: width, height: tall)).height
    }

    private static func kinds(_ sections: [[Block]]) -> String {
      sections.map { $0.map { "\($0)".prefix(24) }.joined(separator: " ") }.joined(separator: " | ")
    }
  }

  /// A screen's parts as the screen draws them, with the focus and fields they bind to, either
  /// offered whatever height it is given or held to the height it needs.
  private struct LayoutHarness: View {
    let theme: ResolvedTheme
    let sections: [[Block]]
    let fixed: Bool

    @State private var fields = SignInFields()
    @FocusState private var focus: FieldKey?
    @AccessibilityFocusState private var spoken: SpokenTarget?

    var body: some View {
      if fixed {
        drawn.fixedSize(horizontal: false, vertical: true)
      } else {
        drawn
      }
    }

    /// One block on its own is drawn by its own view, so the column's hold cannot hide it.
    @ViewBuilder private var drawn: some View {
      let context = BlockContext(
        theme: theme, fields: $fields, focus: $focus, spoken: $spoken, returns: [:],
        perform: { _ in })

      if sections.count == 1, sections[0].count == 1 {
        BlockView(block: sections[0][0], context: context)
      } else {
        SectionColumn(sections: sections, context: context)
      }
    }
  }
#endif
