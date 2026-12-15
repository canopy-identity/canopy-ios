#if canImport(UIKit)
  import SwiftUI
  import UIKit

  /// A SwiftUI view drawn on the phone the tests run on, in a window of its own, into a PNG: the
  /// device's width in points at its scale, and the screen's height or, where the view scrolls
  /// further, as tall as everything it scrolls to. The test process has no app, so the window is
  /// on no screen: its layers are drawn (`render(in:)`), as the screen would composite them, and
  /// no field keeps focus, so no cursor or focus ring is drawn.
  @MainActor
  enum ScreenCapture {
    /// How the device is set while a view is drawn.
    struct Traits {
      var dark = false
      var largestText = false
    }

    /// `view` drawn with `traits`, as PNG bytes, once it shows `bitmaps` images drawn from a
    /// bitmap: the images it loads after it is first drawn.
    static func png(of view: some View, traits: Traits, bitmaps: Int = 0) async throws -> Data {
      let window = UIWindow()
      let screen = window.screen.bounds.size
      let host = UIHostingController(
        rootView:
          view
          .environment(\.dynamicTypeSize, traits.largestText ? .accessibility5 : .large)
          .transaction(still)
      )

      window.overrideUserInterfaceStyle = traits.dark ? .dark : .light

      if #available(iOS 17.0, *) {
        window.traitOverrides.preferredContentSizeCategory =
          traits.largestText ? .accessibilityExtraExtraExtraLarge : .large
      }

      window.frame = CGRect(origin: .zero, size: screen)
      window.rootViewController = host
      window.isHidden = false

      defer {
        window.isHidden = true
        window.rootViewController = nil
      }

      await settle(window, for: firstDrawing)
      try await wait(window, showing: bitmaps)

      var height = screen.height

      for _ in 0..<attempts {
        let needed = max(screen.height, contentHeight(window).rounded(.up))

        guard needed != height else {
          break
        }

        height = needed
        window.frame = CGRect(origin: .zero, size: CGSize(width: screen.width, height: height))
        await settle(window, for: redrawing)
      }

      for scroller in scrollViews(window) {
        scroller.setContentOffset(
          CGPoint(x: -scroller.adjustedContentInset.left, y: -scroller.adjustedContentInset.top),
          animated: false)
      }

      await settle(window, for: redrawing)

      return try draw(window, scale: window.screen.scale)
    }

    /// No change animates: a busy button's spinner stands at its first turn rather than wherever
    /// the clock has carried it.
    private static func still(_ transaction: inout Transaction) {
      transaction.disablesAnimations = true
      transaction.animation = nil
    }

    enum Failure: Error {
      case unencodable
      case notShown
    }

    /// How many times the window is grown to the content before the height is taken as it is.
    private static let attempts = 4

    /// The time the first drawing is given to finish: the screen's first update, its tasks (the
    /// focus move tries for a quarter of a second) and the layout they cause.
    private static let firstDrawing: UInt64 = 400_000_000

    /// The time a drawing is given to finish after the window is resized or scrolled.
    private static let redrawing: UInt64 = 100_000_000

    /// Lays `window` out, waits `time` nanoseconds for what that sets off, then takes focus from
    /// any field and lays it out again.
    private static func settle(_ window: UIWindow, for time: UInt64) async {
      window.setNeedsLayout()
      window.layoutIfNeeded()
      try? await Task.sleep(nanoseconds: time)
      window.endEditing(true)
      window.layoutIfNeeded()
    }

    /// How many times, a redrawing apart, the window is looked at for the images it loads
    /// before the capture fails: five seconds in all.
    private static let looks = 50

    /// The class SwiftUI hands a layer an image drawn from a bitmap in, where the system's
    /// symbols, shapes and text reach their layers in others.
    private static let bitmapContents = "_SwiftUIProxyImage"

    /// Waits until `count` layers in `window` hold an image drawn from a bitmap.
    private static func wait(_ window: UIWindow, showing count: Int) async throws {
      for _ in 0..<looks {
        if bitmapLayers(window.layer) >= count {
          return
        }

        await settle(window, for: redrawing)
      }

      throw Failure.notShown
    }

    /// How many layers under `layer` hold an image drawn from a bitmap.
    private static func bitmapLayers(_ layer: CALayer) -> Int {
      let own = layer.contents.map { String(describing: type(of: $0)) == bitmapContents } ?? false

      return (own ? 1 : 0) + (layer.sublayers ?? []).map(bitmapLayers).reduce(0, +)
    }

    /// The vertical scroll views in `window`, the largest first.
    private static func scrollViews(_ window: UIWindow) -> [UIScrollView] {
      func all(_ view: UIView) -> [UIView] {
        [view] + view.subviews.flatMap(all)
      }

      return all(window).compactMap { $0 as? UIScrollView }
        .filter { $0.contentSize.width <= $0.bounds.width + 1 }
        .sorted { $0.bounds.height > $1.bounds.height }
    }

    /// The height the window needs to show all of its largest scroll view's content, or none
    /// where it has no scroll view.
    private static func contentHeight(_ window: UIWindow) -> CGFloat {
      guard let scroller = scrollViews(window).first else {
        return .zero
      }

      let inset = scroller.adjustedContentInset

      return window.bounds.height - scroller.bounds.height + scroller.contentSize.height
        + inset.top + inset.bottom
    }

    private static func draw(_ window: UIWindow, scale: CGFloat) throws -> Data {
      let format = UIGraphicsImageRendererFormat()

      format.scale = scale
      format.opaque = true
      format.preferredRange = .standard

      let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { context in
        window.layer.render(in: context.cgContext)
      }

      guard let png = image.pngData() else {
        throw Failure.unencodable
      }

      return png
    }
  }
#endif
