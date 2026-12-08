import Canopy
import Foundation

extension Screens {
  /// The sign-up screen, as `#register`: the provider buttons above, then the Environment's
  /// sign-up fields in its order with the email and password where it places them, and the way
  /// back to signing in.
  func register(_ page: RegisterPage, alert: FormMessage?) -> ScreenContent {
    if page.unavailable {
      return ScreenContent(
        heading: t(.registerHeading),
        subtitle: t(.registerSubtitle),
        alert: FormMessage(tone: .error, text: t(.registerUnavailable)),
        sections: [[.links([link(t(.registerBackToSignIn), .openSignIn, back: true)])]]
      )
    }

    let email = field(.email, .email, label: t(.registerEmailLabel), submit: .submitSignUp)
    let password = field(
      .password, .newPassword, label: t(.registerPasswordLabel),
      note: t(
        .registerPolicyHint,
        [
          "min": .init(config.passwordPolicy.minLength),
          "max": .init(config.passwordPolicy.maxLength),
        ]),
      submit: .submitSignUp)
    let asked = askFields(
      config.signupFields,
      problems: page.problems,
      nameLabels: (t(.registerFirstNameLabel), t(.registerLastNameLabel)),
      email: email,
      password: password)
    let providers = ways.social ? providerButtons(true)?.0 : nil
    var sections: [[Block]] = []

    if let providers {
      sections += [[.providers(providers)], [.divider(t(.loginOr))]]
    }

    sections.append(
      (asked.summary.map { [.errorSummary($0)] } ?? []) + asked.blocks + [
        .button(button(t(.registerCreateAccountButton), .submitSignUp))
      ])
    sections.append([
      .footnote(
        FootnoteBlock(
          text: t(.registerHaveAccount), link: link(t(.registerSignInLink), .openSignIn)))
    ])

    let focus: FocusTarget? =
      asked.summary != nil
      ? .errorSummary
      : (asked.refused.first ?? asked.opening).map { .field($0) }

    return ScreenContent(
      heading: t(.registerHeading),
      subtitle: t(.registerSubtitle),
      alert: asked.stray ? FormMessage(tone: .error, text: t(.commonGenericError)) : alert,
      focus: focus,
      sections: sections
    )
  }
}
