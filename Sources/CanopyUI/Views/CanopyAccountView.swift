import Canopy
import SwiftUI

/// The account form: the person's security settings and profile, drawn with the platform's own
/// views in the Environment's look and wording, for the person signed in on a
/// `CanopyDirectClient`.
///
/// The form fills the space it is given, draws its own background and scrolls, so it can be
/// pushed, shown full screen, presented as a sheet or embedded in a layout. It never dismisses
/// itself: when it reports that the session ended, the app moves on.
///
/// ```swift
/// CanopyAccountView(client: client) { outcome in
///   showSignIn()
/// }
/// ```
public struct CanopyAccountView: View {
  let options: CanopyAccountOptions
  let appearance: CanopyFormAppearance
  let onOutcome: @MainActor (CanopyAccountOutcome) -> Void

  @StateObject private var model: AccountModel

  /// A form for the person signed in on `client`.
  ///
  /// - Parameters:
  ///   - client: The client the person is signed in with, the one the rest of the app reads the
  ///     session from.
  ///   - options: The language, the screen it opens on and the return address linking a social
  ///     account comes back to. New options passed as the form is drawn again are used from then
  ///     on: a new language shows the form's words in it, on the screen it is on.
  ///   - appearance: What the app lays over the Environment's look.
  ///   - onOutcome: Called on the main actor, once, when there is no session to show, the session
  ///     ends while the form is open, or the person signs out everywhere. The callback passed as
  ///     the form was last drawn is the one called.
  public init(
    client: CanopyDirectClient,
    options: CanopyAccountOptions = CanopyAccountOptions(),
    appearance: CanopyFormAppearance = CanopyFormAppearance(),
    onOutcome: @escaping @MainActor (CanopyAccountOutcome) -> Void
  ) {
    self.options = options
    self.appearance = appearance
    self.onOutcome = onOutcome
    _model = StateObject(
      wrappedValue: AccountModel(calls: client, options: options, onOutcome: onOutcome))
  }

  /// The form's content.
  public var body: some View {
    let _ = model.follow(options: options, onOutcome: onOutcome)

    content
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(FormWindowReader { model.window = $0 })
      .task {
        await model.load()
      }
      .task(id: options.language) {
        await model.changeLanguage(to: options.language)
      }
      .onAppear {
        model.startFollowingSession()
      }
      .onDisappear {
        model.stopFollowingSession()
      }
  }

  @ViewBuilder private var content: some View {
    Group {
      switch model.phase {
      case .failed(let failure):
        FormStatusView(
          status: .failed(failure, showsCancel: false), theme: model.theme,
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

/// The screen the account form opens on.
public enum CanopyAccountStart: String, Sendable {
  /// The security settings.
  case security
  /// The profile.
  case profile
}

/// How the account form is shown, beyond what the Environment sets.
public struct CanopyAccountOptions: Sendable {
  /// The language to show when the Environment offers it; else the device's first language that
  /// it offers; else its default language. Emails the form sends are written in the language
  /// shown.
  public var language: String?
  /// The screen the form opens on: the security settings, or the profile.
  public var initialScreen: CanopyAccountStart
  /// Where linking a social account comes back: one of the Environment's SSO return URLs, such
  /// as `com.example.app:/sso`. The providers to link are absent without it.
  public var returnURL: URL?
  /// Called on the main actor each time the form moves to another screen.
  public var onScreenChange: (@MainActor @Sendable (CanopyAccountScreen) -> Void)?

  /// Options for the form. With no arguments, the form picks its language from the device, opens
  /// on the security settings and offers no social account to link.
  public init(
    language: String? = nil,
    initialScreen: CanopyAccountStart = .security,
    returnURL: URL? = nil,
    onScreenChange: (@MainActor @Sendable (CanopyAccountScreen) -> Void)? = nil
  ) {
    self.language = language
    self.initialScreen = initialScreen
    self.returnURL = returnURL
    self.onScreenChange = onScreenChange
  }
}

/// Why the account form stopped, as the web form's `AccountSessionEnded` gives it. The form shows
/// that it stopped and goes nowhere; the app decides where to send the person.
public enum CanopyAccountOutcome: String, Sendable {
  /// There was no session to show, or it ended while the form was open.
  case sessionEnded = "ended"
  /// The person signed out everywhere, this device included.
  case signedOutEverywhere = "signed-out-everywhere"
}

/// The screen the account form shows, by the web form's `AccountScreen` names.
public enum CanopyAccountScreen: String, Sendable, CaseIterable {
  /// The security settings.
  case security
  /// The profile.
  case profile
  /// Changing the password.
  case changePassword = "change-password"
  /// Setting a first password.
  case setPassword = "set-password"
  /// Changing the address.
  case changeEmail = "change-email"
  /// The code emailed to the new address.
  case confirmEmail = "confirm-email"
  /// Linking a social account.
  case linkAccount = "link-account"
  /// Unlinking a social account.
  case unlinkAccount = "unlink-account"
  /// Proving who you are before adding a method.
  case verify
  /// Choosing a method to add.
  case addMethod = "add-method"
  /// Setting up an authenticator app.
  case addAuthenticator = "add-authenticator"
  /// Adding a security key.
  case addSecurityKey = "add-security-key"
  /// Adding a passkey to sign in with.
  case addPasskey = "add-passkey"
  /// The recovery codes, shown once.
  case recoveryCodes = "recovery-codes"
  /// Removing a method.
  case removeMethod = "remove-method"
  /// Making new recovery codes.
  case regenerateCodes = "regenerate-codes"
  /// Confirming signing out everywhere else.
  case signOutEverywhere = "sign-out-everywhere"
  /// Confirming no longer trusting any device.
  case stopTrustingDevices = "stop-trusting-devices"
  /// The session ended.
  case sessionEnded = "session-ended"
  /// The person signed out everywhere.
  case signedOutEverywhere = "signed-out-everywhere"
}
