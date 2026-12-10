import Canopy
import Foundation

extension Screens {
  /// "Check your email", for an address waiting to be verified, as `#verifyFirst`: the API
  /// emails a six-digit code, and beside it a link to the customer's site when the
  /// Environment's links point there, so the screen says which the email holds and takes the
  /// code.
  func verifyFirst(_ page: VerifyFirstPage, alert: FormMessage?) -> ScreenContent {
    let withLink = config.authLinksBaseURL != nil
    let code = field(
      .code, .oneTimeCode, label: t(.formVerifyCodeLabel), maxLength: 6, submit: .verifyEmailCode)

    return ScreenContent(
      heading: t(page.reason == .signUp ? .formVerifySignUpHeading : .formVerifySignInHeading),
      subtitle: t(
        withLink ? .formVerifyCodeAndLinkBody : .formVerifyCodeBody, ["email": .init(page.email)]),
      alert: alert,
      focus: .field(.code),
      sections: [
        [.codeField(code), .button(button(t(.formVerifyVerify), .verifyEmailCode))],
        [
          .button(
            button(
              t(.formVerifyResend), .resendVerificationCode, style: .secondary, isMain: false))
        ],
        [.links([link(t(.commonBack), .openSignIn, back: true)])],
      ]
    )
  }
}
