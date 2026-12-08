import AuthenticationServices

#if canImport(UIKit)
  import UIKit
#endif

/// The system share sheet, for a device without `ShareLink` (iOS 15): presented over the
/// controller on top in the form's window, holding the text as plain text.
enum FormShareSheet {
  @MainActor
  static func present(_ text: String, over window: ASPresentationAnchor?) {
    #if canImport(UIKit)
      var top = window?.rootViewController

      while let presented = top?.presentedViewController {
        top = presented
      }

      guard let top else {
        return
      }

      let sheet = UIActivityViewController(activityItems: [text], applicationActivities: nil)

      // On iPad the sheet is a popover: it points at the middle of the form, with no arrow.
      if let popover = sheet.popoverPresentationController {
        let bounds = top.view.bounds

        popover.sourceView = top.view
        popover.sourceRect = CGRect(origin: CGPoint(x: bounds.midX, y: bounds.midY), size: .zero)
        popover.permittedArrowDirections = []
      }

      top.present(sheet, animated: true)
    #endif
  }
}
