import Canopy
import Foundation

extension Screens {
  /// Asking for a password reset, as `#forgotPassword`, by an emailed code: a reset link lands
  /// on Canopy's hosted page when the Environment's links are not the app's, which a phone app
  /// cannot return from.
  func forgotPassword(alert: FormMessage?) -> ScreenContent {
    let email = field(
      .email, .email, label: t(.forgotPasswordEmailLabel), submit: .requestPasswordReset)

    return ScreenContent(
      heading: t(.forgotPasswordTitle),
      subtitle: t(.formResetSubtitle),
      alert: alert,
      focus: .field(.email),
      sections: [
        [.field(email), .button(button(t(.formResetSend), .requestPasswordReset))],
        [.links([link(t(.commonBack), .openSignIn, back: true)])],
      ]
    )
  }

  /// A new password with the code emailed to the address, as `#resetPassword` draws the new
  /// password, with the code before it; then the password updated.
  func resetPasswordCode(_ page: ResetPasswordCodePage, alert: FormMessage?) -> ScreenContent {
    if page.updated {
      return ScreenContent(
        heading: t(.resetPasswordSuccessTitle),
        alert: FormMessage(tone: .success, text: t(.resetPasswordSuccess)),
        sections: [[.links([link(t(.commonSignIn), .openSignIn)])]]
      )
    }

    let code = field(
      .code, .oneTimeCode, label: t(.formResetCodeLabel), maxLength: 6,
      submit: .resetPasswordWithCode)
    let (password, confirm) = newPasswordFields(
      passwordError: page.errorField == .password,
      confirmError: page.errorField == .confirmPassword,
      submit: .resetPasswordWithCode)
    // Two passwords that did not match are both asked again, from the first, as the hosted
    // reset page focuses it.
    let focus: FieldKey =
      switch page.errorField {
      case .password, .confirmPassword:
        .password
      case .code, nil:
        .code
      }

    return ScreenContent(
      heading: t(.resetPasswordTitle),
      subtitle: t(.formResetCodeBody, ["email": .init(page.email)]),
      alert: alert,
      focus: .field(focus),
      sections: [
        [
          .codeField(code),
          .field(password),
          .field(confirm),
          .button(button(t(.resetPasswordSubmit), .resetPasswordWithCode)),
        ],
        [
          .button(
            button(
              t(.formResetResend), .resendPasswordResetCode, style: .secondary, isMain: false))
        ],
        [.links([link(t(.commonBack), .openSignIn, back: true)])],
      ]
    )
  }

  /// The new password, twice: "Choose a different password." beside the first after a breach,
  /// "Enter the same password in both fields." beside the second after a mismatch, and the
  /// policy under the second.
  func newPasswordFields(
    passwordError: Bool, confirmError: Bool, submit: FormAction
  ) -> (FieldBlock, FieldBlock) {
    (
      field(
        .password, .newPassword, label: t(.resetPasswordPasswordLabel),
        error: passwordError ? t(.resetPasswordChooseDifferent) : nil, submit: submit),
      field(
        .confirmPassword, .newPassword, label: t(.resetPasswordConfirmLabel),
        note: t(
          .resetPasswordPolicyHint,
          [
            "min": .init(config.passwordPolicy.minLength),
            "max": .init(config.passwordPolicy.maxLength),
          ]),
        error: confirmError ? t(.resetPasswordEnterSameTwice) : nil, submit: submit)
    )
  }
}
