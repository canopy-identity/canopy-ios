#if DEBUG
  import SwiftUI

  /// A state of the catalog, on the recorded reads, for Xcode's canvas.
  private struct CatalogPreview: View {
    let id: String
    var dark = false

    var body: some View {
      if let recorded = try? FormCatalog.recorded(),
        let catalog = try? FormCatalog(
          config: recorded.config, text: recorded.text, theme: recorded.theme,
          accountText: recorded.accountText),
        let entry = catalog.entry(id)
      {
        CatalogScreen(entry: entry, theme: catalog.theme, look: CatalogLook(dark: dark))
      } else {
        Text(verbatim: "No state \(id)")
      }
    }
  }

  @available(iOS 17, macOS 14, *)
  #Preview("Sign in") {
    CatalogPreview(id: "sign-in/login-password~every-way")
  }

  @available(iOS 17, macOS 14, *)
  #Preview("Sign in refused") {
    CatalogPreview(id: "sign-in/login-password-alert-error")
  }

  @available(iOS 17, macOS 14, *)
  #Preview("Sign up, every field") {
    CatalogPreview(id: "sign-up/register")
  }

  @available(iOS 17, macOS 14, *)
  #Preview("Sign up refused fields") {
    CatalogPreview(id: "sign-up/register-problems")
  }

  @available(iOS 17, macOS 14, *)
  #Preview("Verify, dark") {
    CatalogPreview(id: "verify/code-sign_up", dark: true)
  }

  @available(iOS 17, macOS 14, *)
  #Preview("Reset by code") {
    CatalogPreview(id: "reset/code")
  }

  @available(iOS 17, macOS 14, *)
  #Preview("Recovery codes") {
    CatalogPreview(id: "set-up/codes-then-signed-in-verified")
  }
#endif
