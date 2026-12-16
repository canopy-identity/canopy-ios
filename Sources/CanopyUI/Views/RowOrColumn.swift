import SwiftUI

/// Its subviews in a row while the row's ideal width fits the width offered, else in a column, as
/// `ViewThatFits(in: .horizontal) { row; column }` chooses between an `HStack` and a `VStack` of
/// them. The subviews are the same views either way; only where they stand changes with the
/// width.
///
/// `ViewThatFits` decides which of its children exists while the screen is laid out, so what the
/// screen draws depends on its layout. With a text field focused on the screen, a turn of the
/// device then has SwiftUI read the screen's preferences in the middle of laying it out, which
/// never ends, and the app stops answering. This layout only places its subviews, so what the
/// screen draws never depends on its layout.
///
/// Laid out as the stacks lay out what fits: in the row, each subview at its ideal size (or, with
/// `equalWidths`, an equal share of the width and the height of the tallest), aligned on
/// `rowAlignment`; in the column, each subview as wide as offered and as tall as it needs, aligned
/// on `columnAlignment`. A subview marked `rowOnly()` takes no space in the column.
@available(iOS 16, macOS 13, *)
struct RowOrColumn: Layout {
  var rowAlignment: VerticalAlignment = .center
  var rowSpacing: CGFloat = .zero
  /// Each subview takes an equal share of the row and the row's height, as `HStack` shares its
  /// width out among subviews that each fill what they are offered.
  var equalWidths = false
  var columnAlignment: HorizontalAlignment = .center
  var columnSpacing: CGFloat = .zero

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    if fits(proposal, subviews) {
      return row(proposal, subviews).size
    }

    return column(proposal, subviews).size
  }

  func placeSubviews(
    in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
  ) {
    let arrangement =
      fits(proposal, subviews) ? row(proposal, subviews) : column(proposal, subviews)

    for (subview, spot) in zip(subviews, arrangement.spots) {
      subview.place(
        at: CGPoint(x: bounds.minX + spot.origin.x, y: bounds.minY + spot.origin.y),
        proposal: spot.proposal)
    }
  }

  /// Where each subview stands, from the arrangement's top leading corner, with what it is
  /// offered, and the arrangement's size.
  private struct Arrangement {
    var spots: [Spot]
    var size: CGSize
  }

  private struct Spot {
    var origin: CGPoint
    var proposal: ProposedViewSize
  }

  /// Whether the row's ideal width fits the width offered, as `ViewThatFits` measures it: with no
  /// width offered, the row is taken.
  private func fits(_ proposal: ProposedViewSize, _ subviews: Subviews) -> Bool {
    guard let width = proposal.width else {
      return true
    }

    let ideal = subviews.reduce(CGFloat.zero) {
      $0 + $1.sizeThatFits(ProposedViewSize(width: nil, height: proposal.height)).width
    }

    return ideal + rowSpacing * CGFloat(max(subviews.count - 1, 0)) <= width
  }

  private func row(_ proposal: ProposedViewSize, _ subviews: Subviews) -> Arrangement {
    let gaps = rowSpacing * CGFloat(max(subviews.count - 1, 0))
    let share = proposal.width.map { max(($0 - gaps) / CGFloat(max(subviews.count, 1)), .zero) }
    let offers = subviews.map { _ in
      equalWidths ? ProposedViewSize(width: share, height: nil) : .unspecified
    }
    let dimensions = zip(subviews, offers).map { $0.dimensions(in: $1) }
    let height = dimensions.map(\.height).max() ?? .zero
    let line = dimensions.map { $0[rowAlignment] }.max() ?? .zero

    var spots: [Spot] = []
    var x = CGFloat.zero

    for (offer, size) in zip(offers, dimensions) {
      let y = equalWidths ? .zero : line - size[rowAlignment]
      let place =
        equalWidths ? ProposedViewSize(width: size.width, height: height) : offer

      spots.append(Spot(origin: CGPoint(x: x, y: y), proposal: place))
      x += size.width + rowSpacing
    }

    let top = spots.map(\.origin.y).min() ?? .zero

    for index in spots.indices {
      spots[index].origin.y -= top
    }

    let bottom = zip(spots, dimensions).map { $0.origin.y + $1.height }.max() ?? .zero

    return Arrangement(
      spots: spots,
      size: CGSize(width: max(x - rowSpacing, .zero), height: equalWidths ? height : bottom))
  }

  private func column(_ proposal: ProposedViewSize, _ subviews: Subviews) -> Arrangement {
    let offer = ProposedViewSize(width: proposal.width, height: nil)
    let shown = subviews.map { !$0[RowOnly.self] }
    let dimensions = zip(subviews, shown).map { subview, shown in
      shown ? subview.dimensions(in: offer) : nil
    }
    let width = dimensions.compactMap { $0?.width }.max() ?? .zero
    let edge = dimensions.compactMap { $0?[columnAlignment] }.max() ?? .zero

    var spots: [Spot] = []
    var y = CGFloat.zero
    var first = true

    for size in dimensions {
      guard let size else {
        spots.append(Spot(origin: .zero, proposal: .zero))

        continue
      }

      if !first {
        y += columnSpacing
      }

      first = false
      spots.append(Spot(origin: CGPoint(x: edge - size[columnAlignment], y: y), proposal: offer))
      y += size.height
    }

    return Arrangement(spots: spots, size: CGSize(width: width, height: y))
  }
}

/// A subview that stands only in `RowOrColumn`'s row, such as the space between a sentence and the
/// link after it.
@available(iOS 16, macOS 13, *)
private struct RowOnly: LayoutValueKey {
  static let defaultValue = false
}

extension View {
  /// Stands only in `RowOrColumn`'s row; in its column it takes no space.
  @available(iOS 16, macOS 13, *)
  func rowOnly() -> some View {
    layoutValue(key: RowOnly.self, value: true)
  }
}
