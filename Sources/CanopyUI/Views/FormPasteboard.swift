import SwiftUI

#if canImport(UIKit)
  import UIKit
#endif

/// Where Copy puts a value: the device's pasteboard.
enum FormPasteboard {
  static func copy(_ value: String) {
    #if canImport(UIKit)
      UIPasteboard.general.string = value
    #endif
  }
}
