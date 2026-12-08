#if canImport(UIKit)
  import Canopy
  import SwiftUI
  import UIKit

  /// The sign-in and sign-up form for a UIKit app: present it, push it or embed it as a child.
  /// It is `CanopySignInView` in a hosting controller, so it draws, scrolls and reports the same.
  /// It never dismisses itself: when it reports `.signedIn` or `.cancelled`, the app moves on.
  ///
  /// ```swift
  /// let form = CanopySignInViewController(
  ///   client: client, options: CanopySignInOptions(showsCancel: true)
  /// ) { [weak self] outcome in
  ///   self?.dismiss(animated: true)
  /// }
  /// present(form, animated: true)
  /// ```
  public final class CanopySignInViewController: UIHostingController<CanopySignInView> {
    /// A form signing people in through `client`; the parameters are `CanopySignInView`'s.
    ///
    /// - Parameters:
    ///   - client: The client the form signs people in with. The session it opens is the
    ///     client's.
    ///   - start: Where the form opens.
    ///   - options: The language, organization and return address the form signs in with, and
    ///     whether it draws Cancel.
    ///   - appearance: What the app lays over the Environment's look.
    ///   - onOutcome: Called on the main actor when the person is signed in, presses Cancel, or
    ///     the form could not load.
    public init(
      client: CanopyDirectClient,
      start: CanopySignInStart = .signIn,
      options: CanopySignInOptions = CanopySignInOptions(),
      appearance: CanopySignInAppearance = CanopySignInAppearance(),
      onOutcome: @escaping @MainActor (CanopySignInOutcome) -> Void
    ) {
      super.init(
        rootView: CanopySignInView(
          client: client, start: start, options: options, appearance: appearance,
          onOutcome: onOutcome))
    }

    @available(
      *, unavailable,
      message: "Make the form with init(client:start:options:appearance:onOutcome:)."
    )
    @MainActor required dynamic init?(coder aDecoder: NSCoder) {
      fatalError("CanopySignInViewController is made in code, not from a storyboard.")
    }
  }
#endif
