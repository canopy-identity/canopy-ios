import Canopy
import Foundation

extension Screens {
  /// A password reset link the app was opened with, as `#resetPassword`: the new password
  /// twice, then the password updated, or why the link can no longer be used.
  func resetPassword(_ page: ResetPasswordPage, alert: FormMessage?) -> ScreenContent {
    switch page.outcome {
    case .updated:
      return ScreenContent(
        heading: t(.resetPasswordSuccessTitle),
        alert: FormMessage(tone: .success, text: t(.resetPasswordSuccess)),
        sections: [[.links([link(t(.commonSignIn), .openSignIn)])]]
      )
    case .refused(let refusal):
      let (title, body): (WordingKey, WordingKey) =
        switch refusal {
        case .invalid:
          (.resetPasswordRefusedInvalidTitle, .resetPasswordRefusedInvalidBody)
        case .expired:
          (.resetPasswordRefusedExpiredTitle, .resetPasswordRefusedExpiredBody)
        case .used:
          (.resetPasswordRefusedUsedTitle, .resetPasswordRefusedUsedBody)
        case .replaced:
          (.resetPasswordRefusedReplacedTitle, .resetPasswordRefusedReplacedBody)
        }

      return ScreenContent(
        heading: t(title),
        subtitle: t(body),
        mark: ScreenMark(icon: Self.refusalIcon(refusal), tone: .quiet),
        sections: [[.links([link(t(.resetPasswordRequestNewLink), .showForgotPassword)])]]
      )
    case nil:
      let (password, confirm) = newPasswordFields(
        passwordError: page.errorField == .password,
        confirmError: page.errorField == .confirmPassword, submit: .resetPasswordWithLink)

      return ScreenContent(
        heading: t(.resetPasswordTitle),
        subtitle: t(.resetPasswordSubtitle),
        alert: alert,
        focus: .field(page.errorField == .confirmPassword ? .confirmPassword : .password),
        sections: [
          [
            .field(password),
            .field(confirm),
            .button(button(t(.resetPasswordSubmit), .resetPasswordWithLink)),
          ],
          [.links([link(t(.commonBack), .openSignIn, back: true)])],
        ]
      )
    }
  }
}
