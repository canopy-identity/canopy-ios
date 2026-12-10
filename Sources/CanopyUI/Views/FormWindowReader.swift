import AuthenticationServices
import SwiftUI

/// Reports the window the form is drawn in, which the system's sheets and prompts are presented
/// over. It draws nothing and takes no space.
struct FormWindowReader: View {
  let found: @MainActor (ASPresentationAnchor?) -> Void

  var body: some View {
    FormWindowProbe(found: found)
      .frame(width: .zero, height: .zero)
      .accessibilityHidden(true)
      .allowsHitTesting(false)
  }
}

#if canImport(UIKit)
  import UIKit

  private struct FormWindowProbe: UIViewRepresentable {
    let found: @MainActor (ASPresentationAnchor?) -> Void

    func makeUIView(context: Context) -> ProbeView {
      ProbeView(found: found)
    }

    func updateUIView(_ view: ProbeView, context: Context) {
      view.found = found
    }

    final class ProbeView: UIView {
      var found: @MainActor (ASPresentationAnchor?) -> Void

      init(found: @escaping @MainActor (ASPresentationAnchor?) -> Void) {
        self.found = found
        super.init(frame: .zero)
        isUserInteractionEnabled = false
      }

      @available(*, unavailable)
      required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
      }

      override func didMoveToWindow() {
        super.didMoveToWindow()
        found(window)
      }
    }
  }
#elseif canImport(AppKit)
  import AppKit

  private struct FormWindowProbe: NSViewRepresentable {
    let found: @MainActor (ASPresentationAnchor?) -> Void

    func makeNSView(context: Context) -> ProbeView {
      ProbeView(found: found)
    }

    func updateNSView(_ view: ProbeView, context: Context) {
      view.found = found
    }

    final class ProbeView: NSView {
      var found: @MainActor (ASPresentationAnchor?) -> Void

      init(found: @escaping @MainActor (ASPresentationAnchor?) -> Void) {
        self.found = found
        super.init(frame: .zero)
      }

      @available(*, unavailable)
      required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
      }

      override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        found(window)
      }
    }
  }
#endif
