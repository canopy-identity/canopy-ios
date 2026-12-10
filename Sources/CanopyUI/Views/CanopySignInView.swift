import Canopy
import SwiftUI

/// The sign-in and sign-up form, drawn with the platform's own views in the Environment's look
/// and wording, signing people in through a `CanopyDirectClient`.
///
/// The form fills the space it is given, draws its own background and scrolls, so it can be
/// pushed, shown full screen, presented as a sheet or embedded in a layout. It never dismisses
/// itself: when it reports `.signedIn` or `.cancelled`, the app moves on.
///
/// ```swift
/// CanopySignInView(client: client) { outcome in
///   if case .signedIn = outcome {
///     showHome()
///   }
/// }
/// ```
public struct CanopySignInView: View {
  let start: CanopySignInStart
  let options: CanopySignInOptions
  let appearance: CanopyFormAppearance
  let onOutcome: @MainActor (CanopySignInOutcome) -> Void

  @StateObject private var model: SignInModel

  /// A form signing people in through `client`.
  ///
  /// - Parameters:
  ///   - client: The client the form signs people in with. The session it opens is the client's:
  ///     follow `client.changes()` or call `client.getIdentity()` as for any other sign-in.
  ///   - start: Where the form opens. Changing it starts the form over there.
  ///   - options: The language, organization and return address the form signs in with. New
  ///     options passed as the form is drawn again are used from then on: a new language shows
  ///     the form's words in it, on the screen it is on.
  ///   - appearance: What the app lays over the Environment's look.
  ///   - onOutcome: Called on the main actor when the person is signed in, presses Cancel, or the
  ///     form could not load. The callback passed as the form was last drawn is the one called.
  public init(
    client: CanopyDirectClient,
    start: CanopySignInStart = .signIn,
    options: CanopySignInOptions = CanopySignInOptions(),
    appearance: CanopyFormAppearance = CanopyFormAppearance(),
    onOutcome: @escaping @MainActor (CanopySignInOutcome) -> Void
  ) {
    self.start = start
    self.options = options
    self.appearance = appearance
    self.onOutcome = onOutcome
    _model = StateObject(
      wrappedValue: SignInModel(
        calls: client, start: start, options: options,
        missingReturnURL: { assertionFailure($0) }, onOutcome: onOutcome))
  }

  /// The form's content.
  public var body: some View {
    let _ = model.follow(options: options, onOutcome: onOutcome)

    content
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(FormWindowReader { model.window = $0 })
      .task(id: start) {
        await model.begin(at: start)
      }
      .task(id: options.language) {
        await model.changeLanguage(to: options.language)
      }
      // The invitation screen follows who is signed in, only while the form is shown.
      .onAppear {
        model.startFollowingSession()
        model.offerPasskeyAutoFill()
      }
      .onDisappear {
        model.stopFollowingSession()
        model.stopPasskeyAutoFill()
      }
  }

  @ViewBuilder private var content: some View {
    Group {
      switch model.phase {
      case .failed(let failure):
        FormStatusView(
          status: .failed(failure, showsCancel: model.options.showsCancel), theme: model.theme,
          appearance: appearance, perform: model.perform)
      case .ready:
        if let screen = model.content, let theme = model.theme {
          ScreenView(
            content: screen, theme: theme, appearance: appearance, fields: $model.fields,
            focusRequest: model.focusRequest, perform: model.perform)
        } else {
          loading
        }
      case .loading:
        loading
      }
    }
    .modifier(FormLanguage(text: model.words?.text))
  }

  private var loading: some View {
    FormStatusView(
      status: .loading, theme: model.theme, appearance: appearance, perform: model.perform)
  }
}

/// The words' language and direction, set on the form's views only: a right-to-left language
/// mirrors the form, and dates and lists read in the language.
struct FormLanguage: ViewModifier {
  let text: DirectAuthText?

  func body(content: Content) -> some View {
    if let text {
      content
        .environment(\.layoutDirection, text.direction == .rtl ? .rightToLeft : .leftToRight)
        .environment(\.locale, Locale(identifier: text.language))
    } else {
      content
    }
  }
}

/// Where the form opens.
public enum CanopySignInStart: Sendable, Equatable {
  /// On signing in.
  case signIn
  /// On signing up.
  case signUp
  /// On an emailed link the app was opened with: an email verification, password reset or
  /// invitation link, told apart by its path's last segment.
  case link(URL)
}

/// How the form signs people in, beyond what the Environment sets.
public struct CanopySignInOptions: Sendable {
  /// The language to show when the Environment offers it; else the device's first language that
  /// it offers; else its default language.
  public var language: String?
  /// Sign straight into this organization (its id), on every way in that takes one.
  public var organization: String?
  /// Where a social or single sign-on sign-in comes back: one of the Environment's SSO return
  /// URLs, such as `com.example.app:/sso`. Social and single sign-on buttons are absent without
  /// it.
  public var returnURL: URL?
  /// Draw a Cancel control that reports `.cancelled`, for a sheet the app presents.
  public var showsCancel: Bool
  /// Called on the main actor each time the form moves to another screen.
  public var onScreenChange: (@MainActor @Sendable (CanopySignInScreen) -> Void)?

  /// Options for the form. With no arguments, the form picks its language from the device, signs
  /// into no particular organization, offers no social or single sign-on buttons and draws no
  /// Cancel control.
  public init(
    language: String? = nil,
    organization: String? = nil,
    returnURL: URL? = nil,
    showsCancel: Bool = false,
    onScreenChange: (@MainActor @Sendable (CanopySignInScreen) -> Void)? = nil
  ) {
    self.language = language
    self.organization = organization
    self.returnURL = returnURL
    self.showsCancel = showsCancel
    self.onScreenChange = onScreenChange
  }
}

/// What the form reports to the app.
public enum CanopySignInOutcome: Sendable {
  /// The person is signed in. The client holds the session (in the Keychain by default), so
  /// there is nothing for the app to store. `mfaEnrollmentPending` is the end of the grace period
  /// while the Environment requires a second factor the person has not enrolled yet; else `nil`.
  case signedIn(identity: DirectIdentity, mfaEnrollmentPending: String?)
  /// The person pressed Cancel, which the form draws only with `showsCancel`.
  case cancelled
  /// The form could not load its configuration, wording or look. It shows a way to try again;
  /// every later refusal stays inside the form.
  case failed(CanopyError)
}

/// The screen the form shows.
public enum CanopySignInScreen: String, Sendable {
  /// Signing in, by password, emailed code, single sign-on or another account.
  case login
  /// Signing up.
  case register
  /// The emailed code that verifies an address before signing in.
  case verifyFirst
  /// An email verification link the app was opened with.
  case verifyEmail
  /// Asking for a password reset.
  case forgotPassword
  /// Choosing a new password.
  case resetPassword
  /// Answering a second-factor challenge.
  case mfaChallenge
  /// Setting up a second factor.
  case mfaEnroll
  /// The recovery codes of a second factor just set up.
  case mfaEnrollmentCodes
  /// Answering the sign-up fields the person still owes.
  case finishProfile
  /// Accepting an invitation.
  case acceptInvite
  /// Signed in, until the app moves on.
  case signedIn
}
