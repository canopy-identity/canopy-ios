import AuthenticationServices
import Foundation

#if canImport(UIKit)
  import UIKit
#elseif canImport(AppKit)
  import AppKit
#endif

/// The browser sheet a sign-in and a sign-out open: the page at `url`, until it is sent to an
/// address matching `callback`. Tests replace it with a scripted sheet.
protocol WebAuthenticator: Sendable {
  /// Open `url` and return the address the sheet was sent back to. Throws `CancellationError`
  /// when the person closes the sheet, and `CanopyError.unsupportedRedirectURI` when `callback`
  /// cannot be received on this device.
  func authenticate(at url: URL, callback: URL) async throws -> URL

  /// `authenticate(at:callback:)`, the sheet presented over `anchor`'s window when one is given
  /// rather than the one the client was made with.
  func authenticate(at url: URL, callback: URL, anchor: PresentationAnchor?) async throws -> URL
}

extension WebAuthenticator {
  /// A sheet that is not presented over a window (a test's) ignores the anchor.
  func authenticate(at url: URL, callback: URL, anchor: PresentationAnchor?) async throws -> URL {
    try await authenticate(at: url, callback: callback)
  }
}

/// The window a system sheet or prompt is presented over, asked for when it opens.
package typealias PresentationAnchor = @MainActor @Sendable () -> ASPresentationAnchor

/// How the sheet recognises the address that ends it.
enum CallbackTarget: Equatable {
  /// A private-use scheme, such as `com.example.app` for `com.example.app:/callback`.
  case scheme(String)
  /// An `https` address on a host the app is associated with; iOS 17.4 and macOS 14.4 only.
  case https(host: String, path: String)

  /// Whether the sheet on this device can end on an `https` address.
  static var httpsSupported: Bool {
    if #available(iOS 17.4, macOS 14.4, *) {
      return true
    }

    return false
  }

  /// The target for the redirect address `url`. Throws `CanopyError.unsupportedRedirectURI`
  /// naming `url` for an `http` address, an `https` address with no host, or an `https` address
  /// when `httpsSupported` is false.
  init(_ url: URL, httpsSupported: Bool = CallbackTarget.httpsSupported) throws {
    guard let scheme = url.scheme?.lowercased(), scheme != "http" else {
      throw CanopyError.unsupportedRedirectURI(url)
    }

    if scheme == "https" {
      guard httpsSupported, let host = url.host, !host.isEmpty else {
        throw CanopyError.unsupportedRedirectURI(url)
      }

      self = .https(host: host, path: url.path.isEmpty ? "/" : url.path)
    } else {
      self = .scheme(scheme)
    }
  }
}

/// The sheet an app gets: `ASWebAuthenticationSession`, sharing the system browser's cookies so
/// the person's Canopy session carries from one sign-in to the next and a sign-out can end it.
struct SystemWebAuthenticator: WebAuthenticator {
  /// The window the sheet is presented over; `nil` uses the app's key window.
  let presentationAnchor: (@MainActor @Sendable () -> ASPresentationAnchor)?

  func authenticate(at url: URL, callback: URL) async throws -> URL {
    try await authenticate(at: url, callback: callback, anchor: nil)
  }

  func authenticate(at url: URL, callback: URL, anchor: PresentationAnchor?) async throws -> URL {
    let target = try CallbackTarget(callback)

    return try await SheetPresentation.present(
      url,
      callback: callback,
      target: target,
      anchor: anchor ?? presentationAnchor
    )
  }
}

/// One presentation of the sheet. Main-actor isolated, as `ASWebAuthenticationSession` and its
/// presentation context are, and kept alive until the sheet ends: the session holds its context
/// provider weakly.
@MainActor
private final class SheetPresentation: NSObject, ASWebAuthenticationPresentationContextProviding {
  private let anchor: ASPresentationAnchor
  private var session: ASWebAuthenticationSession?
  private var continuation: CheckedContinuation<URL, any Error>?

  private init(anchor: ASPresentationAnchor) {
    self.anchor = anchor
  }

  static func present(
    _ url: URL,
    callback: URL,
    target: CallbackTarget,
    anchor: (@MainActor @Sendable () -> ASPresentationAnchor)?
  ) async throws -> URL {
    let presentation = SheetPresentation(anchor: anchor?() ?? DefaultPresentationAnchor.keyWindow())

    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        presentation.start(url, callback: callback, target: target, continuation: continuation)
      }
    } onCancel: {
      Task { @MainActor in presentation.cancel() }
    }
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    anchor
  }

  private func start(
    _ url: URL,
    callback: URL,
    target: CallbackTarget,
    continuation: CheckedContinuation<URL, any Error>
  ) {
    self.continuation = continuation

    let completion: ASWebAuthenticationSession.CompletionHandler = { callbackURL, error in
      let result = Self.result(callbackURL, error)

      Task { @MainActor in self.finish(result) }
    }

    let session: ASWebAuthenticationSession

    switch target {
    case .scheme(let scheme):
      if #available(iOS 17.4, macOS 14.4, *) {
        session = ASWebAuthenticationSession(
          url: url,
          callback: .customScheme(scheme),
          completionHandler: completion
        )
      } else {
        session = ASWebAuthenticationSession(
          url: url,
          callbackURLScheme: scheme,
          completionHandler: completion
        )
      }
    case .https(let host, let path):
      // `CallbackTarget` already refused an `https` target on an older system; the compiler
      // needs the check here too.
      guard #available(iOS 17.4, macOS 14.4, *) else {
        finish(.failure(CanopyError.unsupportedRedirectURI(callback)))

        return
      }

      session = ASWebAuthenticationSession(
        url: url,
        callback: .https(host: host, path: path),
        completionHandler: completion
      )
    }

    session.presentationContextProvider = self
    self.session = session

    if !session.start() {
      // The page's address without its query: the query carries this sign-in's state and PKCE
      // challenge, which an error that may be logged has no use for.
      var page = URLComponents(url: url, resolvingAgainstBaseURL: false)

      page?.query = nil
      finish(
        .failure(
          CanopyError.unreachable(url: page?.url ?? url, reason: "The sheet could not open.")
        )
      )
    }
  }

  private func cancel() {
    session?.cancel()
    finish(.failure(CancellationError()))
  }

  private func finish(_ result: Result<URL, any Error>) {
    continuation?.resume(with: result)
    continuation = nil
    session = nil
  }

  private nonisolated static func result(_ url: URL?, _ error: (any Error)?) -> Result<
    URL, any Error
  > {
    if let url {
      return .success(url)
    }

    if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin {
      return .failure(CancellationError())
    }

    return .failure(error ?? CancellationError())
  }
}

/// The window a system sheet or prompt is presented over when the app names none.
@MainActor
enum DefaultPresentationAnchor {
  /// The app's key window, else its first window, in the foreground scene when there is one.
  static func keyWindow() -> ASPresentationAnchor {
    #if canImport(UIKit)
      let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      let active = scenes.filter { $0.activationState == .foregroundActive }
      let windows = (active.isEmpty ? scenes : active).flatMap(\.windows)

      if let window = windows.first(where: \.isKeyWindow) ?? windows.first {
        return window
      }

      if let scene = active.first ?? scenes.first {
        return UIWindow(windowScene: scene)
      }

      return ASPresentationAnchor()
    #else
      return NSApplication.shared.keyWindow ?? ASPresentationAnchor()
    #endif
  }
}
