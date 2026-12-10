#if canImport(UIKit)
  import Canopy
  import SwiftUI
  import UIKit

  /// The account form for a UIKit app: present it, push it or embed it as a child. It is
  /// `CanopyAccountView` in a hosting controller, so it draws, scrolls and reports the same. It
  /// never dismisses itself: when it reports that the session ended, the app moves on.
  ///
  /// ```swift
  /// let account = CanopyAccountViewController(client: client) { [weak self] _ in
  ///   self?.showSignIn()
  /// }
  /// navigationController?.pushViewController(account, animated: true)
  /// ```
  public final class CanopyAccountViewController: UIHostingController<CanopyAccountView> {
    /// A form for the person signed in on `client`; the parameters are `CanopyAccountView`'s.
    ///
    /// - Parameters:
    ///   - client: The client the person is signed in with.
    ///   - options: The language, the screen it opens on and the return address linking a
    ///     social account comes back to.
    ///   - appearance: What the app lays over the Environment's look.
    ///   - onOutcome: Called on the main actor, once, when there is no session to show, the
    ///     session ends while the form is open, or the person signs out everywhere.
    public init(
      client: CanopyDirectClient,
      options: CanopyAccountOptions = CanopyAccountOptions(),
      appearance: CanopyFormAppearance = CanopyFormAppearance(),
      onOutcome: @escaping @MainActor (CanopyAccountOutcome) -> Void
    ) {
      super.init(
        rootView: CanopyAccountView(
          client: client, options: options, appearance: appearance, onOutcome: onOutcome))
    }

    @available(
      *, unavailable,
      message: "Make the form with init(client:options:appearance:onOutcome:)."
    )
    @MainActor required dynamic init?(coder aDecoder: NSCoder) {
      fatalError("CanopyAccountViewController is made in code, not from a storyboard.")
    }
  }
#endif
