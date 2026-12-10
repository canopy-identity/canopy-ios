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

    @State private var fields = FormFields()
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

#if canImport(AppKit)
  /// `host` drawn into pixels at twice its size in points, whatever the screen this runs on: a
  /// screen's own scale is 1 on a machine with no display, where a one-point line falls across
  /// two pixel rows, and phones draw at 2 and 3.
  @MainActor
  private func pixels(of host: NSView) throws -> NSBitmapImageRep {
    let scale: CGFloat = 2
    let rep = try #require(
      NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int((host.bounds.width * scale).rounded(.up)),
        pixelsHigh: Int((host.bounds.height * scale).rounded(.up)), bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .calibratedRGB,
        bytesPerRow: 0, bitsPerPixel: 0))

    rep.size = host.bounds.size
    host.cacheDisplay(in: host.bounds, to: rep)

    return rep
  }

  /// The fieldset's legend stands in its top border, as a browser draws a `legend`: the border
  /// runs through the legend's middle, not above it, and breaks for the legend and its padding,
  /// on the leading side in either direction.
  @MainActor
  @Suite("Fieldset drawing")
  struct FieldsetDrawingTests {
    private static let width = 360

    /// The fieldset drawn in `direction`, as pixels.
    private static func drawn(_ direction: LayoutDirection) throws -> NSBitmapImageRep {
      let catalog = try CatalogCoverage.catalog()
      let theme = ResolvedTheme(theme: catalog.theme, environmentScheme: .light, width: 375)
      let block = Block.fieldset(
        FieldsetBlock(legend: "Verify it's you", blocks: [.hint("Confirm with a method.")]))
      let view = FieldsetHarness(theme: theme, block: block)
        .environment(\.layoutDirection, direction)
        .frame(width: CGFloat(width))
      let host = NSHostingView(rootView: view)

      host.frame = CGRect(origin: .zero, size: host.fittingSize)
      host.layoutSubtreeIfNeeded()

      return try pixels(of: host)
    }

    /// The first pixel row, from the top, where the column `x` points in stops being clear.
    private static func edge(_ rep: NSBitmapImageRep, x: Int) -> Int? {
      let scale = rep.pixelsWide / width

      return (0..<rep.pixelsHigh).first { y in
        (rep.colorAt(x: x * scale, y: y)?.alphaComponent ?? 0) > 0.5
      }
    }

    /// Whether the pixel at `x` points on pixel row `y` is the border's color.
    private static func isLine(_ rep: NSBitmapImageRep, x: Int, y: Int, line: NSColor) -> Bool {
      guard let pixel = rep.colorAt(x: x * (rep.pixelsWide / width), y: y) else {
        return false
      }

      return abs(pixel.redComponent - line.redComponent) < 0.02
        && abs(pixel.greenComponent - line.greenComponent) < 0.02
        && abs(pixel.blueComponent - line.blueComponent) < 0.02
        && pixel.alphaComponent > 0.9
    }

    @Test(
      "the border runs through the legend's middle and breaks for it on the leading side",
      arguments: [LayoutDirection.leftToRight, .rightToLeft])
    func legendStandsInTheBorder(_ direction: LayoutDirection) throws {
      let rep = try Self.drawn(direction)
      let ltr = direction == .leftToRight
      let scale = rep.pixelsWide / Self.width
      let trailing = ltr ? Self.width - 40 : 40
      let border = try #require(Self.edge(rep, x: trailing))
      let line = try #require(rep.colorAt(x: trailing * scale, y: border))
      // The legend, 11 points in from the leading edge and wider than 80.
      let legend = (20..<90).map { ltr ? $0 : Self.width - $0 }
      let broken = legend.filter { !Self.isLine(rep, x: $0, y: border, line: line) }

      #expect(border >= 6 * scale, "the border sits \(border / scale) points down, over the legend")
      #expect(broken.count == legend.count, "the border runs through the legend")
      #expect(
        (Self.width / 2..<Self.width - 30).map { ltr ? $0 : Self.width - $0 }
          .allSatisfy { Self.isLine(rep, x: $0, y: border, line: line) },
        "the border is broken away from the legend")
    }
  }

  private struct FieldsetHarness: View {
    let theme: ResolvedTheme
    let block: Block

    @State private var fields = FormFields()
    @FocusState private var focus: FieldKey?
    @AccessibilityFocusState private var spoken: SpokenTarget?

    var body: some View {
      BlockView(
        block: block,
        context: BlockContext(
          theme: theme, fields: $fields, focus: $focus, spoken: $spoken, returns: [:],
          perform: { _ in }))
    }
  }

  /// A row of buttons drawn, measured in pixels: each button as tall as the tallest, as a flex
  /// row stretches its items (`.hp-actions{display:flex}`).
  @MainActor
  @Suite("Actions row drawing")
  struct ActionsRowDrawingTests {
    private static let width = 360

    private static func button(_ label: String, _ style: CanopyUI.ButtonStyle) -> ButtonBlock {
      ButtonBlock(
        label: label, action: .backToSecurity, style: style, isMain: false,
        accessibilityLabel: label)
    }

    /// The top and bottom pixel rows the button drawn under `x` points covers.
    private static func extent(_ rep: NSBitmapImageRep, x: Int) -> ClosedRange<Int>? {
      let column = x * (rep.pixelsWide / width)
      let covered = (0..<rep.pixelsHigh).filter { y in
        (rep.colorAt(x: column, y: y)?.alphaComponent ?? 0) > 0.5
      }

      guard let top = covered.first, let bottom = covered.last else {
        return nil
      }

      return top...bottom
    }

    @Test("a button whose words take two lines makes its neighbour as tall")
    func equalHeights() throws {
      let catalog = try CatalogCoverage.catalog()
      let theme = ResolvedTheme(theme: catalog.theme, environmentScheme: .light, width: 375)
      let view = ActionsBlockView(
        theme: theme,
        buttons: [Self.button("Cancel", .secondary), Self.button("Send a\nnew code", .primary)],
        perform: { _ in }
      )
      .frame(width: CGFloat(Self.width))
      let host = NSHostingView(rootView: view)

      host.frame = CGRect(origin: .zero, size: host.fittingSize)
      host.layoutSubtreeIfNeeded()

      let rep = try pixels(of: host)
      let first = try #require(Self.extent(rep, x: Self.width / 4))
      let second = try #require(Self.extent(rep, x: Self.width * 3 / 4))

      #expect(first == second, "Cancel covers \(first), its neighbour \(second)")
      #expect(second.count > Int(theme.metrics.buttons.height) * rep.pixelsWide / Self.width)
    }
  }
#endif
