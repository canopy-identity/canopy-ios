import Foundation
import SwiftUI
import Testing

@testable import CanopyUI

#if canImport(AppKit)
  import AppKit

  /// `RowOrColumn` takes the size `ViewThatFits` gives the same subviews in an `HStack` or a
  /// `VStack`, at every width, and the form's views use it rather than `ViewThatFits`: a view that
  /// decides what exists from its layout makes a turn of the device with a field focused stop the
  /// app answering. The freeze itself shows only on a device or simulator turned with the keyboard
  /// up.
  @MainActor
  @Suite("Row or column")
  struct RowOrColumnTests {
    private static let words = ["Don't have an account?", " ", "Create an account"]

    @Test("takes the size ViewThatFits gives the same row and column", arguments: [80, 200, 400])
    func matchesViewThatFits(_ width: Int) {
      guard #available(macOS 13, *) else {
        return
      }

      let laid = Self.size(
        RowOrColumn {
          Text(Self.words[0])
          Text(Self.words[1])
            .rowOnly()
          Text(Self.words[2])
        }, width: width)
      let chosen = Self.size(
        ViewThatFits(in: .horizontal) {
          HStack(spacing: .zero) {
            ForEach(Self.words, id: \.self) { Text($0) }
          }
          VStack(spacing: .zero) {
            Text(Self.words[0])
            Text(Self.words[2])
          }
        }, width: width)

      #expect(laid == chosen)
    }

    @Test("shares the row out equally and stacks the column, as the stacks do")
    func equalWidthsMatchStacks() {
      guard #available(macOS 13, *) else {
        return
      }

      let buttons = ["Copy", "Save or share"]

      for width in [60, 400] {
        let laid = Self.size(
          RowOrColumn(rowSpacing: 8, equalWidths: true, columnSpacing: 8) {
            ForEach(buttons, id: \.self) { Text($0).frame(maxWidth: .infinity) }
          }
          .fixedSize(horizontal: false, vertical: true), width: width)
        let chosen = Self.size(
          ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
              ForEach(buttons, id: \.self) { Text($0).frame(maxWidth: .infinity) }
            }
            .fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) {
              ForEach(buttons, id: \.self) { Text($0).frame(maxWidth: .infinity) }
            }
          }, width: width)

        #expect(laid == chosen, "at \(width) points")
      }
    }

    @Test("no view of the form uses ViewThatFits")
    func noViewThatFits() throws {
      let views = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // CanopyTests
        .deletingLastPathComponent()  // Tests
        .deletingLastPathComponent()
        .appendingPathComponent("Sources/CanopyUI/Views")
      let files = try FileManager.default.contentsOfDirectory(
        at: views, includingPropertiesForKeys: nil
      )
      .filter { $0.pathExtension == "swift" }

      #expect(!files.isEmpty)

      for file in files {
        let source = try String(contentsOf: file, encoding: .utf8)
        let code = source.split(separator: "\n").filter {
          !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//")
        }

        #expect(
          !code.contains { $0.contains("ViewThatFits") },
          "\(file.lastPathComponent) uses ViewThatFits; use RowOrColumn")
      }
    }

    private static func size(_ view: some View, width: Int) -> CGSize {
      NSHostingController(rootView: view.frame(width: CGFloat(width)))
        .sizeThatFits(in: CGSize(width: CGFloat(width), height: 4000))
    }
  }
#endif
