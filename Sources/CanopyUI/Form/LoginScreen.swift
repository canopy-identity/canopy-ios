import Canopy
import Foundation

/// One part of the sign-in screen before the dividers are tidied: blocks that offer the ways in
/// named (none for a part that offers no way), drawn as one part of the screen; or an "or"
/// divider between two of them, drawn as a part of its own, or, `heading` the next part, as the
/// first block of the other ways' links.
enum LoginPiece: Equatable, Sendable {
  case blocks([Block], ways: [String])
  case or(Block, heading: Bool = false)
}

extension Screens {
  /// The sign-in screen, as the web form's `#login` draws it: the opening view the
  /// configuration picks (password, emailed code, single sign-on or the providers), the passkey
  /// and provider buttons above it on the view it opens on, the other ways in as links, and the
  /// sign-up footnote.
  func login(_ page: LoginPage, alert: FormMessage?) -> ScreenContent {
    let passwordlessSignup = !config.passwordLoginEnabled && page.signupView
    let (pieces, focus) = loginPieces(page)
    var shown = alert

    if ways.none {
      shown = FormMessage(tone: .error, text: t(.loginUnavailable))
    } else if shown == nil, page.otpSent {
      shown = FormMessage(tone: .success, text: t(.loginCodeSent))
    }

    return ScreenContent(
      heading: t(passwordlessSignup ? .loginSignupHeading : .loginSignInHeading),
      subtitle: t(passwordlessSignup ? .loginSignupSubtitle : .loginSignInSubtitle),
      alert: shown,
      focus: focus,
      sections: Self.tidy(pieces)
    )
  }

  /// The sign-in screen's parts, each way the organization rules out left out, and what takes
  /// focus.
  func loginPieces(_ page: LoginPage) -> ([LoginPiece], FocusTarget?) {
    let passwordless = !config.passwordLoginEnabled
    let passwordlessSignup = passwordless && page.signupView
    let narrowing = page.narrowing
    let shows = { (way: String) in narrowing?.allows(way) ?? true }
    let codeLink =
      config.emailOtpLoginEnabled
      ? (link(t(.loginSignInWithCode), .showLogin(.code)), "email_otp") : nil
    let passwordLink =
      passwordless ? nil : (link(t(.loginUsePasswordInstead), .showLogin(.password)), "password")
    let ssoLink = ways.sso ? (link(t(.loginSignInWithSso), .showLogin(.sso)), "sso") : nil
    // The way back to every way in, for someone with another address: only once the ways are
    // narrowed to one address's organization and the way on screen was ruled out.
    let differentEmail =
      narrowing?.ruledOutShown == true ? link(t(.loginUseDifferentEmail), .useDifferentEmail) : nil
    let otherWays = { (others: [(LinkBlock, String)?], or: Bool) -> [LoginPiece] in
      let present = others.compactMap { $0 }
      let showing = present.filter { shows($0.1) }
      let links = showing.map(\.0) + [differentEmail].compactMap { $0 }
      var pieces: [LoginPiece] = []

      // The divider and the links are one group (`data-hp-ways`), as the web form draws them.
      if or, !present.isEmpty {
        pieces.append(.or(.divider(t(.loginOr)), heading: true))
      }

      if !links.isEmpty {
        pieces.append(.blocks([.links(links)], ways: showing.map(\.1)))
      }

      return pieces
    }
    let way = { (blocks: [Block], name: String) -> [LoginPiece] in
      shows(name) ? [.blocks(blocks, ways: [name])] : []
    }
    let signupFootnote: [LoginPiece] =
      !config.allowSelfSignup
      ? []
      : [
        .blocks(
          [
            .footnote(
              page.signupView
                ? FootnoteBlock(
                  text: t(.loginHaveAccount), link: link(t(.loginSignInLink), .openSignIn))
                : FootnoteBlock(
                  text: t(.loginNoAccount), link: link(t(.loginCreateAccount), .openSignUp)))
          ], ways: [])
      ]
    var focus: FocusTarget?
    var viewPieces: [LoginPiece]

    switch page.view {
    case .password:
      let email = field(.email, .username, label: t(.loginEmailLabel), submit: .signInWithPassword)
      let password = field(
        .password, .currentPassword, label: t(.loginPasswordLabel),
        under: link(t(.loginForgotPassword), .showForgotPassword), submit: .signInWithPassword)

      focus = fields.email.isEmpty ? .field(.email) : .field(.password)
      viewPieces =
        way(
          [
            .field(email), .field(password),
            .button(button(t(.loginSignInButton), .signInWithPassword)),
          ],
          "password")
        + otherWays([codeLink, ssoLink], true) + signupFootnote
    case .code:
      (viewPieces, focus) = codeView(page, others: otherWays([passwordLink, ssoLink], false), way)
      viewPieces += page.otpSent ? [] : signupFootnote
    case .sso:
      (viewPieces, focus) = ssoView(page, way)
    case .providers:
      viewPieces = signupFootnote
    }

    // The provider buttons show on the view the form opens on, not on a step the person chose
    // from it or one a form led to.
    let providers = opensOnProviders(page) ? providerButtons(passwordlessSignup, shows) : nil
    let providerPieces = providers.map { [LoginPiece.blocks([.providers($0.0)], ways: $0.1)] } ?? []

    if ways.none {
      return ([], focus)
    }

    if providers != nil, page.view != .providers {
      return (providerPieces + [.or(.divider(t(.loginOr)))] + viewPieces, focus)
    }

    return (providerPieces + viewPieces, focus)
  }

  /// The emailed-code view, as `#codeView`: the address and "Email me a code", then, once it is
  /// sent, the address read-only, the code and the way to send it again.
  private func codeView(
    _ page: LoginPage, others: [LoginPiece], _ way: ([Block], String) -> [LoginPiece]
  ) -> ([LoginPiece], FocusTarget?) {
    if page.otpSent {
      let email = field(.email, .username, label: t(.loginEmailLabel), readOnly: true)
      let code = field(
        .code, .oneTimeCode, label: t(.loginSignInCodeLabel), hint: t(.loginSignInCodeHint),
        maxLength: 6, submit: .submitCode)

      // The code, sending it again and another address are three forms, as `#codeView`
      // draws them.
      return (
        [
          .blocks(
            [
              .field(email), .codeField(code),
              .button(button(t(.loginVerifyAndSignIn), .submitCode)),
            ], ways: []),
          .blocks(
            [.button(button(t(.loginResendCode), .resendCode, style: .secondary, isMain: false))],
            ways: []),
          .blocks([.links([link(t(.loginUseDifferentEmail), .changeEmailForCode)])], ways: []),
        ], .field(.code)
      )
    }

    let email = field(.email, .username, label: t(.loginEmailLabel), submit: .requestCode)

    return (
      way([.field(email), .button(button(t(.loginEmailMeACode), .requestCode))], "email_otp")
        + others,
      .field(.email)
    )
  }

  /// The single sign-on view, as `#ssoView`: the work email and Continue, and the recovery code
  /// an administrator signs in with while single sign-on is down.
  private func ssoView(
    _ page: LoginPage, _ way: ([Block], String) -> [LoginPiece]
  ) -> ([LoginPiece], FocusTarget?) {
    let required = page.ssoEmail != nil
    let hasOtherWays = config.passwordLoginEnabled || config.emailOtpLoginEnabled
    let notFound =
      page.ssoNotFound ? t(required ? .loginSsoRequiredUnavailable : .loginSsoNotSetUp) : nil
    let email = field(
      .email, .username, label: t(.loginWorkEmailLabel),
      placeholder: t(.loginWorkEmailPlaceholder),
      note: notFound == nil && required ? t(.loginSsoRequiredHint) : nil, error: notFound,
      submit: .continueWithSso)
    let recovery = DisclosureBlock(
      title: t(.loginSsoRecoveryToggle),
      isOpen: page.ssoRecoveryOpen,
      toggle: .toggleSsoRecovery,
      blocks: [
        .paragraph(t(.loginSsoRecoveryHint)),
        .field(
          field(
            .email, .username, label: t(.loginEmailLabel), submit: .signInWithSsoRecoveryCode)),
        .codeField(
          field(
            .code, .recoveryCode, label: t(.loginSsoRecoveryCodeLabel),
            submit: .signInWithSsoRecoveryCode)),
        .button(button(t(.loginSsoRecoverySubmit), .signInWithSsoRecoveryCode, isMain: false)),
      ])
    let links = [
      hasOtherWays && !required ? link(t(.loginUseAnotherWay), .openSignIn) : nil,
      required ? link(t(.loginUseDifferentEmail), .useDifferentEmail) : nil,
    ].compactMap { $0 }

    // An address already filled in, by the lookup or a refused password, is not typed again:
    // focus goes to the button, so whatever the person types next (often the password they were
    // about to type) lands in no field, never shown in the plain-text Work email.
    let focus: FocusTarget =
      if page.ssoRecoveryOpen {
        .field(.code)
      } else if fields.email.isEmpty || notFound != nil {
        .field(.email)
      } else {
        .button(.continueWithSso)
      }

    return (
      way([.field(email), .button(button(t(.loginContinueWithSso), .continueWithSso))], "sso")
        + [
          .blocks([.disclosure(recovery)] + (links.isEmpty ? [] : [.links(links)]), ways: [])
        ],
      focus
    )
  }

  /// The passkey and provider buttons the opening view leads with, as `#providerButtons`, and
  /// the ways they offer; each way `shows` rules out is left out. `nil` when there are none.
  func providerButtons(
    _ passwordlessSignup: Bool, _ shows: (String) -> Bool = { _ in true }
  ) -> (ProvidersBlock, [String])? {
    var buttons: [(ButtonBlock, String)] = []

    // A first passkey is added after signing in another way, so signing up offers none.
    if ways.passkey, !passwordlessSignup {
      buttons.append(
        (
          button(
            t(.loginSignInWithPasskey), .signInWithPasskey, style: .social, isMain: false,
            mark: .passkey), "passkey"
        ))
    }

    if ways.social {
      for provider in config.socialProviders {
        buttons.append(
          (
            button(
              t(.loginContinueWithProvider, ["name": .init(provider.displayName)]),
              .signInWithProvider(provider.slug), style: .social, isMain: false,
              mark: Self.mark(provider.kind)), Self.way(of: provider)
          ))
      }
    }

    let showing = buttons.filter { shows($0.1) }

    if showing.isEmpty {
      return nil
    }

    return (
      ProvidersBlock(
        buttons: showing.map(\.0), accessibilityLabel: t(.loginSocialGroupLabel)),
      showing.map(\.1)
    )
  }

  /// Whether the passkey and provider buttons show: on the view the form opens on, not on a
  /// step the person chose from it or one a form led to.
  func opensOnProviders(_ page: LoginPage) -> Bool {
    (ways.social || ways.passkey) && page.view == flow.openingView() && !page.otpSent
      && page.ssoEmail == nil && !page.ssoRecoveryOpen
  }

  /// A provider's mark: its own for the providers Canopy knows, the generic one for a custom
  /// provider.
  static func mark(_ kind: SocialProvider.Kind) -> ProviderMark {
    switch kind {
    case .google:
      return .google
    case .github:
      return .github
    case .microsoft:
      return .microsoft
    case .apple:
      return .apple
    default:
      return .generic
    }
  }

  /// The parts drawn: a part that offers ways only while one of them shows, and a divider only
  /// between two shown ways, as `#tidy` leaves them. A divider that heads the next part is drawn
  /// in it; any other is a part of its own.
  static func tidy(_ pieces: [LoginPiece]) -> [[Block]] {
    var sections: [[Block]] = []
    var heading: Block?
    var wayBefore = false

    for (index, piece) in pieces.enumerated() {
      switch piece {
      case .blocks(let drawn, let ways):
        sections.append((heading.map { [$0] } ?? []) + drawn)
        heading = nil
        wayBefore = wayBefore || !ways.isEmpty
      case .or(let divider, let heads):
        let wayAfter = pieces[(index + 1)...].contains { later in
          if case .blocks(_, let ways) = later {
            return !ways.isEmpty
          }

          return false
        }

        guard wayBefore, wayAfter else {
          continue
        }

        wayBefore = false

        if heads, case .blocks? = pieces[(index + 1)...].first {
          heading = divider
        } else {
          sections.append([divider])
        }
      }
    }

    return sections
  }
}
