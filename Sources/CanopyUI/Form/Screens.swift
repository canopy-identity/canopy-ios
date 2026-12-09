import Canopy
import Foundation

/// What the form is doing while a request is out: the action pressed, and whether it is still
/// solving the CAPTCHA before sending it.
struct Activity: Equatable, Sendable {
  var action: FormAction
  var solvingCaptcha = false
}

/// What every form's describers share: the words, the request out, and what a busy button says
/// beyond a spinner. The sign-in form's `Screens` and the account form's `AccountScreens` build
/// their fields, buttons and links with the same pieces.
protocol Describing: Sendable {
  var words: Words { get }
  /// The request out, if any.
  var activity: Activity? { get }
  /// What the button for `action` says while it is busy, when it says more than a spinner.
  func busyLabel(_ action: FormAction) -> String?
}

/// The describers: one pure function per screen, from the state, the configuration, the words,
/// what has been typed and what the device and the app allow, to the `ScreenContent` the views
/// draw. Each mirrors the web form's function of the same name.
struct Screens: Describing {
  let flow: SignInFlow
  let fields: FormFields
  /// The request out, if any.
  let activity: Activity?
  /// The app asked for a Cancel control.
  let showsCancel: Bool
  /// Who the client holds a session for now, which an invitation for someone else names.
  let signedInEmail: String?
  /// The time now, which decides whether an invitation's access has started.
  let now: Date

  init(
    flow: SignInFlow, fields: FormFields, activity: Activity? = nil, showsCancel: Bool = false,
    signedInEmail: String? = nil, now: Date = Date()
  ) {
    self.flow = flow
    self.fields = fields
    self.activity = activity
    self.showsCancel = showsCancel
    self.signedInEmail = signedInEmail
    self.now = now
  }

  var words: Words { flow.words }
  var config: DirectAuthConfig { flow.config }
  var ways: SignInWays { flow.ways }

  /// The screen for `state`.
  func describe(_ state: SignInState) -> ScreenContent {
    var content: ScreenContent

    switch state.page {
    case .login(let page):
      content = login(page, alert: state.alert)
    case .register(let page):
      content = register(page, alert: state.alert)
    case .verifyFirst(let page):
      content = verifyFirst(page, alert: state.alert)
    case .verifyEmail(let page):
      content = verifyEmail(page, alert: state.alert)
    case .forgotPassword:
      content = forgotPassword(alert: state.alert)
    case .resetPassword(let page):
      content = resetPassword(page, alert: state.alert)
    case .resetPasswordCode(let page):
      content = resetPasswordCode(page, alert: state.alert)
    case .signedIn(let identity):
      content = signedIn(identity)
    case .mfaChallenge(let page):
      content = mfaChallenge(page, alert: state.alert)
    case .mfaEnroll(let page):
      content = mfaEnroll(page, alert: state.alert)
    case .mfaEnrollmentCodes(let page):
      content = recoveryCodes(page, alert: state.alert)
    case .finishProfile(let page):
      content = finishProfile(page, alert: state.alert)
    case .acceptInvite(let page):
      content = acceptInvite(page, alert: state.alert)
    }

    content = marked(content, state.invalid)
    content.cancel = cancel(words.get(.commonCancel))
    content.footer = FormFooter(branding: config.branding, words: words)

    return content
  }

  /// The Cancel control, when the app asked for one.
  func cancel(_ label: String) -> LinkBlock? {
    showsCancel ? link(label, .cancel) : nil
  }

  /// What a busy button says: the CAPTCHA being solved, or the address being checked.
  func busyLabel(_ action: FormAction) -> String? {
    if activity?.solvingCaptcha == true {
      return t(.captchaVerifying)
    }

    switch action {
    case .continueWithSso:
      return t(.loginCheckingEmail)
    case .verifyMfaWebAuthn:
      return t(.mfaChallengeWebauthnWaiting)
    case .enrollWebAuthn:
      return t(.mfaEnrollWebauthnWaiting)
    default:
      return nil
    }
  }
}

// MARK: - Shared pieces

extension Describing {
  func t(_ key: WordingKey, _ vars: WordVars = [:]) -> String {
    words.get(key, vars)
  }

  /// A text or code field, disabled while a request is out, read aloud by its label and
  /// described by its error and its lines.
  func field(
    _ key: FieldKey,
    _ role: FieldRole,
    label: String,
    placeholder: String? = nil,
    hint: String? = nil,
    note: String? = nil,
    error: String? = nil,
    optional: String? = nil,
    readOnly: Bool = false,
    maxLength: Int? = nil,
    count: CharacterCount? = nil,
    under: LinkBlock? = nil,
    submit: FormAction? = nil
  ) -> FieldBlock {
    FieldBlock(
      key: key,
      role: role,
      label: label,
      placeholder: placeholder,
      hint: hint,
      note: note,
      error: error,
      optional: optional,
      readOnly: readOnly,
      disabled: activity != nil,
      maxLength: maxLength,
      count: count,
      reveal: role.secure ? RevealControl(show: t(.shellShow), hide: t(.shellHide)) : nil,
      under: under,
      submit: submit,
      accessibilityLabel: Self.spoken(label, optional),
      accessibilityHint: Self.described(error, hint, note)
    )
  }

  /// A button: busy when it is the one pressed, and, like every button, not pressable while a
  /// request is out.
  func button(
    _ label: String,
    _ action: FormAction,
    style: ButtonStyle = .primary,
    isMain: Bool = true,
    mark: ProviderMark? = nil,
    icon: FormIcon? = nil
  ) -> ButtonBlock {
    let busy = activity?.action == action

    return ButtonBlock(
      label: label,
      action: action,
      style: style,
      isMain: isMain,
      mark: mark,
      icon: icon,
      busy: busy,
      busyLabel: busy ? busyLabel(action) : nil,
      disabled: activity != nil,
      accessibilityLabel: label
    )
  }

  /// A link. Links stay live while a request is out, as the hosted page's do; one pressed then
  /// does nothing, as every action does.
  func link(_ label: String, _ action: FormAction, back: Bool = false) -> LinkBlock {
    LinkBlock(label: label, action: action, back: back, accessibilityLabel: label)
  }

  /// A label as a screen reader says it, with the word that marks it optional.
  static func spoken(_ label: String, _ optional: String?) -> String {
    optional.map { "\(label), \($0)" } ?? label
  }

  /// The lines that describe a control, error first, as one hint.
  static func described(_ lines: String?...) -> String? {
    let said = lines.compactMap { $0 }.filter { !$0.isEmpty }

    return said.isEmpty ? nil : said.joined(separator: " ")
  }
}
