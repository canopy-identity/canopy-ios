import Foundation

/// What one screen draws, and nothing else: the web form's `Drawn`, as a value. Every word is
/// already read from the wording, every control names the value it edits and the action it
/// triggers, so the views draw this and read nothing of their own.
struct ScreenContent: Equatable, Sendable {
  /// The heading; `nil` only where the form could not load and has no words to head it with.
  var heading: String?
  var subtitle: String?
  /// The line above the heading, such as what an invitation is to.
  var context: String?
  /// The mark above the heading on an outcome screen.
  var mark: ScreenMark?
  /// The message in the alert slot under the heading.
  var alert: FormMessage?
  /// The step indicator above the heading.
  var progress: StepProgress?
  /// What takes focus when the screen is drawn after something the person did; `nil` is the
  /// heading.
  var focus: FocusTarget?
  /// The screen's controls and text, in parts: each part is what the web form draws as one
  /// top-level `.hp-body` (a form, or a group such as the links under it), so the parts stand
  /// further apart than the blocks inside one. A part is never empty.
  var sections: [[Block]]
  /// The Cancel control, drawn when the app asks for one.
  var cancel: LinkBlock?
  /// The links and the mark under the card.
  var footer: FormFooter?

  init(
    heading: String?,
    subtitle: String? = nil,
    context: String? = nil,
    mark: ScreenMark? = nil,
    alert: FormMessage? = nil,
    progress: StepProgress? = nil,
    focus: FocusTarget? = nil,
    sections: [[Block]] = [],
    cancel: LinkBlock? = nil,
    footer: FormFooter? = nil
  ) {
    self.heading = heading
    self.subtitle = subtitle
    self.context = context
    self.mark = mark
    self.alert = alert
    self.progress = progress
    self.focus = focus
    self.sections = sections.filter { !$0.isEmpty }
    self.cancel = cancel
    self.footer = footer
  }

  /// Every block, part after part, with a group's blocks in its place: a group only spaces
  /// what it holds.
  var blocks: [Block] {
    sections.flatMap { $0 }.flatMap { block -> [Block] in
      if case .group(let group) = block {
        return group.blocks
      }

      return [block]
    }
  }

  /// The parts the screen draws: its own, then the Cancel control the app asked for as a part of
  /// its own, as the web form draws each group of links under a form.
  var drawnSections: [[Block]] {
    sections + (cancel.map { [[.links([$0])]] } ?? [])
  }
}

/// An icon the form draws.
enum FormIcon: String, Equatable, Sendable {
  case mail
  case lock
  case clock
  case key
  case phone
  case success
  case user
  case copy
  case back
  /// Single sign-on.
  case sso
  case signOut
  /// Saving or sharing, as the system's share control shows it.
  case share
}

/// The mark above an outcome screen's heading.
struct ScreenMark: Equatable, Sendable {
  enum Tone: String, Equatable, Sendable {
    case quiet
    case success
  }

  var icon: FormIcon
  var tone: Tone?
}

/// Where the person is in a run of steps.
struct StepProgress: Equatable, Sendable {
  /// One step's name and where it stands.
  struct Step: Equatable, Sendable {
    enum Status: String, Equatable, Sendable {
      case done
      case current
      case upcoming
    }

    var title: String
    var status: Status
    /// The name a screen reader hears: a finished step says it is done.
    var accessibilityLabel: String
  }

  var steps: [Step]
  /// The count shown beside the bar ("Step 2 of 3").
  var count: String
  /// What a screen reader calls the indicator ("Progress").
  var accessibilityLabel: String
}

/// What takes focus after the screen is drawn.
enum FocusTarget: Equatable, Sendable {
  case field(FieldKey)
  case button(FormAction)
  /// The list of refused fields.
  case errorSummary
}

/// The value a control edits, in the model's fields.
enum FieldKey: Hashable, Sendable {
  case email
  case password
  case confirmPassword
  case code
  case firstName
  case lastName
  /// The name a person gives a factor they set up.
  case factorLabel
  /// The box that acknowledges the recovery codes.
  case acknowledgement
  /// "Remember this device".
  case rememberDevice
  /// One of the Environment's own sign-up fields, by key.
  case profile(String)
}

/// What a field holds, which decides how the device helps fill it in: the keyboard, the
/// suggestions it offers (saved passwords, a code from Messages or Mail), capitals and
/// corrections.
enum FieldRole: String, Equatable, Sendable {
  /// The address a person signs in with, which also offers saved passwords and passkeys.
  case username
  /// An address for a new account or a reset.
  case email
  case currentPassword
  case newPassword
  /// A six-digit code from an email or an authenticator app.
  case oneTimeCode
  /// A recovery code: letters and digits.
  case recoveryCode
  case givenName
  case familyName
  /// One line of text.
  case text
  /// Several lines of text.
  case longText
  case number
  /// One of a list of choices.
  case choice
  /// A box to tick.
  case check

  /// The keyboard a field takes.
  enum Keyboard: String, Equatable, Sendable {
    case standard
    case email
    case numberPad
    case decimalPad
    case ascii
  }

  /// What the device may offer to fill a field with.
  enum ContentType: String, Equatable, Sendable {
    case username
    case emailAddress
    case password
    case newPassword
    case oneTimeCode
    case givenName
    case familyName
  }

  /// How a field capitalises what is typed.
  enum Capitalization: String, Equatable, Sendable {
    case never
    case words
    case sentences
  }

  var keyboard: Keyboard {
    switch self {
    case .username, .email:
      return .email
    case .oneTimeCode:
      return .numberPad
    case .number:
      return .decimalPad
    case .recoveryCode:
      return .ascii
    default:
      return .standard
    }
  }

  var contentType: ContentType? {
    switch self {
    case .username:
      return .username
    case .email:
      return .emailAddress
    case .currentPassword:
      return .password
    case .newPassword:
      return .newPassword
    case .oneTimeCode:
      return .oneTimeCode
    case .givenName:
      return .givenName
    case .familyName:
      return .familyName
    default:
      return nil
    }
  }

  var capitalization: Capitalization {
    switch self {
    case .givenName, .familyName:
      return .words
    case .text, .longText:
      return .sentences
    default:
      return .never
    }
  }

  /// Whether the keyboard corrects what is typed.
  var autocorrects: Bool {
    self == .text || self == .longText
  }

  /// Whether what is typed is hidden.
  var secure: Bool {
    self == .currentPassword || self == .newPassword
  }
}

/// The most characters a field takes: the line stating it, which the field turns into a live
/// count.
struct CharacterCount: Equatable, Sendable {
  var max: Int
  var limit: String
}

/// The Show and Hide control on a password.
struct RevealControl: Equatable, Sendable {
  var show: String
  var hide: String
}

/// A text field, or a code field.
struct FieldBlock: Equatable, Sendable {
  var key: FieldKey
  var role: FieldRole
  var label: String
  var placeholder: String?
  /// The line between the label and the field.
  var hint: String?
  /// The line under the field, such as the password policy.
  var note: String?
  var error: String?
  /// The word after the label of a field that may be left empty.
  var optional: String?
  var readOnly = false
  /// A request is out: nothing can be typed.
  var disabled = false
  /// The most characters it takes, for a code.
  var maxLength: Int?
  var count: CharacterCount?
  var reveal: RevealControl?
  /// The link under the field, such as "Forgot password?".
  var under: LinkBlock?
  /// What Return does on this field: the action of the form it is in.
  var submit: FormAction?
  var accessibilityLabel: String
  var accessibilityHint: String?
}

/// How a button is drawn.
enum ButtonStyle: String, Equatable, Sendable {
  case primary
  case secondary
  /// A passkey or provider button, with its mark.
  case social
}

/// The mark on a passkey or provider button.
enum ProviderMark: String, Equatable, Sendable {
  case passkey
  case google
  case github
  case microsoft
  case apple
  /// A custom provider, which has no mark of its own: the sign-in arrow.
  case generic
}

struct ButtonBlock: Equatable, Sendable {
  var label: String
  var action: FormAction
  var style: ButtonStyle
  /// The screen's main action, which Return on its last field presses.
  var isMain: Bool
  var mark: ProviderMark?
  /// The icon before the label, such as on Sign out.
  var icon: FormIcon?
  /// This button's request is out.
  var busy = false
  /// What the button says while busy, when it says more than a spinner.
  var busyLabel: String?
  /// What the button says for a moment after it did its work, such as Copied.
  var doneLabel: String?
  /// A request is out: no button can be pressed.
  var disabled = false
  var accessibilityLabel: String
  var accessibilityHint: String?
}

/// A link that moves between screens.
struct LinkBlock: Equatable, Sendable {
  var label: String
  var action: FormAction
  /// Drawn with the back arrow.
  var back = false
  var accessibilityLabel: String
}

/// A line of text with a link at its end: "No account? Create an account".
struct FootnoteBlock: Equatable, Sendable {
  var text: String
  var link: LinkBlock
}

/// The passkey and provider buttons, as one group.
struct ProvidersBlock: Equatable, Sendable {
  var buttons: [ButtonBlock]
  /// What a screen reader calls the group.
  var accessibilityLabel: String
}

/// One way to answer a challenge, among several.
struct MethodRow: Equatable, Sendable {
  var title: String
  var detail: String
  var icon: FormIcon
  var selected: Bool
  var action: FormAction
}

struct MethodRowsBlock: Equatable, Sendable {
  var rows: [MethodRow]
  var accessibilityLabel: String
}

/// A value shown in full with a Copy control.
struct CopyBoxBlock: Equatable, Sendable {
  var value: String
  var copy: String
  var copied: String
  /// The line that names the value above it (`.hp-label`), if any.
  var label: String?
}

/// Codes shown in a grid, such as recovery codes.
struct CodeGridBlock: Equatable, Sendable {
  var codes: [String]
  var accessibilityLabel: String
}

/// A box to tick, such as the acknowledgement of recovery codes.
struct CheckboxBlock: Equatable, Sendable {
  var key: FieldKey
  /// The label, with `[words](https://address)` drawn as links.
  var label: String
  var hint: String?
  var error: String?
  var optional: String?
  var required: Bool
  var disabled = false
  var accessibilityLabel: String
  var accessibilityHint: String?
}

/// Read-only label and value rows, such as what an invitation offers.
struct SummaryBlock: Equatable, Sendable {
  struct Item: Equatable, Sendable {
    var term: String
    var value: String
  }

  var items: [Item]
  var accessibilityLabel: String
}

/// Who is signed in, as a boxed line.
struct WhoLineBlock: Equatable, Sendable {
  var text: String
  var icon: FormIcon
  /// The right person, in the success tone.
  var ok: Bool
  /// The link at the end of the line, such as Sign out.
  var link: LinkBlock?
}

/// The list of refused fields above a form, when more than one is: each moves focus to its
/// field.
struct ErrorSummaryBlock: Equatable, Sendable {
  struct Item: Equatable, Sendable {
    var text: String
    var field: FieldKey
  }

  var title: String
  var items: [Item]
}

/// A choice in a dropdown.
struct ChoiceOption: Equatable, Sendable {
  var value: String
  var label: String
}

/// One of the Environment's sign-up fields, or a name it asks for.
struct SignupFieldBlock: Equatable, Sendable {
  /// The control the field is drawn as.
  enum Control: Equatable, Sendable {
    case text
    case longText
    case number
    case dropdown(choices: [ChoiceOption], placeholder: String)
    case checkbox
  }

  var key: FieldKey
  var role: FieldRole
  var control: Control
  /// The label; a checkbox's may hold `[words](https://address)` links.
  var label: String
  var hint: String?
  /// The line under the field, such as a number's range.
  var note: String?
  var error: String?
  var optional: String?
  var required: Bool
  var disabled = false
  var count: CharacterCount?
  var accessibilityLabel: String
  var accessibilityHint: String?
}

/// A part that opens and closes, such as "Can't use single sign-on?".
/// Blocks that belong together inside a form, as `.hp-group` holds one numbered step: closer
/// to each other than to the blocks around them, and below a rule when another group comes
/// before.
struct GroupBlock: Equatable, Sendable {
  var blocks: [Block]
  /// Another group stands right before this one.
  var ruled: Bool
}

struct DisclosureBlock: Equatable, Sendable {
  var title: String
  var isOpen: Bool
  var toggle: FormAction
  var blocks: [Block]
}

/// One piece of a screen, in the order drawn.
indirect enum Block: Equatable, Sendable {
  case field(FieldBlock)
  case codeField(FieldBlock)
  case button(ButtonBlock)
  /// Buttons of equal weight side by side, such as Copy and Save or share.
  case actions([ButtonBlock])
  /// Links side by side.
  case links([LinkBlock])
  /// A line with a word in it, such as "or".
  case divider(String)
  case providers(ProvidersBlock)
  case methodRows(MethodRowsBlock)
  case footnote(FootnoteBlock)
  case paragraph(String)
  case copyBox(CopyBoxBlock)
  case codeGrid(CodeGridBlock)
  case checkbox(CheckboxBlock)
  case summary(SummaryBlock)
  case whoLine(WhoLineBlock)
  /// A statement the reader agrees to by acting.
  case consent(String)
  case stepIndicator(StepProgress)
  case errorSummary(ErrorSummaryBlock)
  case signupField(SignupFieldBlock)
  /// Two fields side by side, such as first and last name.
  case pair(SignupFieldBlock, SignupFieldBlock)
  case disclosure(DisclosureBlock)
  case group(GroupBlock)
  /// A numbered step's heading ("1 Add").
  case step(number: Int, title: String)
  /// A message inside the form rather than in the screen's alert slot.
  case notice(FormMessage)
}

/// Everything a control on a screen can ask the model to do.
enum FormAction: Hashable, Sendable {
  // Moving between screens
  /// The opening screen for signing in.
  case openSignIn
  /// The opening screen for signing up.
  case openSignUp
  /// Another way in on the sign-in screen.
  case showLogin(LoginView)
  case showForgotPassword
  /// Every way in again, for someone with another address.
  case useDifferentEmail
  /// Back to asking for an emailed code, for another address.
  case changeEmailForCode
  case toggleSsoRecovery
  /// Move to a field, from the list of refused fields.
  case focus(FieldKey)
  /// The reader left the email field.
  case leftEmail
  case cancel
  case retryLoad

  // Signing in
  case signInWithPassword
  case requestCode
  case resendCode
  case submitCode
  case continueWithSso
  case signInWithSsoRecoveryCode
  case signInWithPasskey
  /// A social provider, by its slug.
  case signInWithProvider(String)

  // Signing up and verifying an address
  case submitSignUp
  case verifyEmailCode
  case resendVerificationCode
  case verifyEmailLink
  case resendVerificationLink

  // Resetting a password
  case requestPasswordReset
  case resendPasswordResetCode
  case resetPasswordWithCode
  case resetPasswordWithLink

  // The second factor and after
  case chooseFactor(MfaFactor)
  /// Answer the challenge with the code typed for the factor shown.
  case verifyMfaCode
  case sendMfaEmailCode
  case resendMfaEmailCode
  case verifyMfaWebAuthn
  case chooseEnrollFactor(MfaEnrollmentFactor)
  /// Open the authenticator app on the device with its `otpauth://` link.
  case openAuthenticator(URL)
  case enrollTotp
  case enrollWebAuthn
  /// Continue past the recovery codes, once the box is ticked.
  case acknowledgeRecoveryCodes
  case completeProfile
  /// Leave the held sign-in for signing in again.
  case signOutOfProfile
  case copy(String)
  case share(String)

  // Invitations
  /// Accept the invitation with what its screen holds.
  case acceptInvitation
  /// "Use my password instead": the password form despite the session held.
  case useInvitePassword
  /// End the session of someone other than the invited person, and read the invitation again.
  case signOutForInvitation
  /// Signing in, with the invited address filled in.
  case signInFromInvitation
}
