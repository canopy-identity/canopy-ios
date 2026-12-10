import Canopy
import Foundation

/// The ways in an address's organization allows, as the email lookup found them.
struct Narrowing: Equatable, Sendable {
  /// The sign-in methods the organization allows, by the names its policy uses.
  var allowed: [String]
  /// Whether the address has a single sign-on connection.
  var ssoAvailable: Bool
  /// The way on screen was ruled out: the screen says so and offers "Use a different email".
  var ruledOutShown = false

  /// Whether `way` stays offered. Single sign-on stays offered to an address with no
  /// connection: its step answers for the address typed there.
  func allows(_ way: String) -> Bool {
    allowed.contains(way) || (way == "sso" && !ssoAvailable)
  }
}

/// What an organization's allowed ways do to the sign-in screen: the state it moves to, the
/// address it keeps, and whether that is a screen drawn anew (which looks the address up again)
/// rather than the same one with ways hidden.
struct AllowedWaysOutcome: Equatable, Sendable {
  var state: SignInState
  var email: String?
  var redrawn: Bool
}

extension Screens {
  /// A social provider's sign-in method, as an organization's policy names it.
  static func way(of provider: SocialProvider) -> String {
    provider.kind == .oidc ? "oidc:\(provider.slug)" : provider.kind.rawValue
  }

  /// What the lookup's answer does to the sign-in screen at `state`, as `#applyAllowedMethods`:
  /// single sign-on alone, with a connection, opens its step with the address; otherwise every
  /// way the organization rules out is hidden, and when that is the way on screen, the screen
  /// says so (`#narrow`). `nil` when the answer names no allowed ways, which changes nothing.
  func applyAllowedMethods(
    _ route: SsoRoute, email: String, on state: SignInState
  ) -> AllowedWaysOutcome? {
    guard let allowed = route.allowedMethods, case .login(var page) = state.page else {
      return nil
    }

    let ssoOnly = !allowed.isEmpty && allowed.allSatisfy { $0 == "sso" }

    if ssoOnly, route.ssoAvailable {
      return AllowedWaysOutcome(
        state: ways.sso
          ? SignInState(.login(LoginPage(view: .sso, ssoEmail: email))) : flow.opening(.signIn),
        email: email,
        redrawn: true)
    }

    let narrowing = Narrowing(allowed: allowed, ssoAvailable: route.ssoAvailable)

    page.narrowing = narrowing

    if let shown = shownWay(page), !narrowing.allows(shown) {
      return narrow(page, alert: state.alert, email: email)
    }

    return AllowedWaysOutcome(
      state: SignInState(.login(page), alert: state.alert), email: nil, redrawn: false)
  }

  /// The way of the form on screen: the password form, or the form that asks for a code.
  private func shownWay(_ page: LoginPage) -> String? {
    if ways.none {
      return nil
    }

    switch page.view {
    case .password:
      return "password"
    case .code where !page.otpSent:
      return "email_otp"
    default:
      return nil
    }
  }

  /// The form on screen is ruled out, as `#narrow`: say so, naming the ways left on the screen,
  /// and show the way back for another address. With none left here but one on the opening
  /// view, open that with the address.
  private func narrow(_ page: LoginPage, alert: FormMessage?, email: String) -> AllowedWaysOutcome {
    guard let narrowing = page.narrowing else {
      return AllowedWaysOutcome(
        state: SignInState(.login(page), alert: alert), email: nil, redrawn: false)
    }

    let passwordlessSignup = !config.passwordLoginEnabled && page.signupView
    let offered = wayNames(passwordlessSignup: passwordlessSignup)
    var whole = page

    whole.narrowing = nil

    let drawn = Set(loginPieces(whole).0.flatMap(Self.ways(of:)))
    let showing = drawn.filter(narrowing.allows)
    let names = offered.filter { narrowing.allowed.contains($0.way) && showing.contains($0.way) }
      .map(\.name)
    let elsewhere = offered.contains {
      narrowing.allowed.contains($0.way) && !drawn.contains($0.way)
    }
    let offersProviders = ways.social || (ways.passkey && !passwordlessSignup)

    if names.isEmpty, elsewhere, offersProviders, !opensOnProviders(page) {
      return AllowedWaysOutcome(state: flow.opening(.signIn), email: email, redrawn: true)
    }

    var said = page

    said.narrowing?.ruledOutShown = true

    return AllowedWaysOutcome(
      state: SignInState(
        .login(said),
        alert: FormMessage(
          tone: .error,
          text: names.isEmpty
            ? t(.refusalsNoMethodAllowed)
            : t(.refusalsMethodNotAllowedUse, ["methods": .init(listOf(names))]))),
      email: email,
      redrawn: false)
  }

  /// Each way in the screen offers, as its sign-in method and the name a sentence calls it by,
  /// in the order the sentence lists them.
  func wayNames(passwordlessSignup: Bool) -> [(way: String, name: String)] {
    var names: [(way: String, name: String)] = []

    if ways.password {
      names.append(("password", t(.loginWaysPassword)))
    }

    if ways.emailCode {
      names.append(("email_otp", t(.loginWaysEmailOtp)))
    }

    if ways.passkey, !passwordlessSignup {
      names.append(("passkey", t(.loginWaysPasskey)))
    }

    if ways.social {
      for provider in config.socialProviders {
        names.append((Self.way(of: provider), provider.displayName))
      }
    }

    if ways.sso {
      names.append(("sso", t(.loginWaysSso)))
    }

    return names
  }

  /// `names` as one "or" list in the form's language.
  func listOf(_ names: [String]) -> String {
    Formats(language: words.text.language).orList(names)
  }

  private static func ways(of piece: LoginPiece) -> [String] {
    if case .blocks(_, let ways) = piece {
      return ways
    }

    return []
  }
}
