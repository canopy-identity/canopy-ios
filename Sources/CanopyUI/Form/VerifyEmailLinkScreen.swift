import Canopy
import Foundation

extension Screens {
  /// The mark each refused link wears.
  static func refusalIcon(_ refusal: LinkRefusal) -> FormIcon {
    switch refusal {
    case .invalid, .used:
      return .lock
    case .expired:
      return .clock
    case .replaced:
      return .mail
    }
  }

  /// An email verification link the app was opened with, as `#verifyEmail`: a button to verify
  /// rather than verifying on arrival, so a mail scanner that opens the link does not spend it;
  /// then what became of it.
  func verifyEmail(_ page: VerifyEmailPage, alert: FormMessage?) -> ScreenContent {
    let signIn = Block.links([link(t(.commonSignIn), .openSignIn)])

    switch page.outcome {
    case .resent:
      return ScreenContent(
        heading: t(.verifyEmailResentTitle),
        subtitle: "\(t(.verifyEmailResentBody)) \(t(.deliveryTip))",
        mark: ScreenMark(icon: .mail))
    case .verified, .already:
      return ScreenContent(
        heading: t(
          page.outcome == .already ? .verifyEmailAlreadyVerifiedTitle : .verifyEmailSuccessTitle),
        alert: FormMessage(tone: .success, text: t(.verifyEmailSuccess)),
        sections: [[signIn]])
    case .invalid, .expired, .replaced:
      let refusal: LinkRefusal =
        page.outcome == .expired ? .expired : page.outcome == .replaced ? .replaced : .invalid
      let (title, body): (WordingKey, WordingKey) =
        switch refusal {
        case .expired:
          (.verifyEmailRefusedExpiredTitle, .verifyEmailRefusedExpiredBody)
        case .replaced:
          (.verifyEmailRefusedReplacedTitle, .verifyEmailRefusedReplacedBody)
        default:
          (.verifyEmailRefusedInvalidTitle, .verifyEmailRefusedInvalidBody)
        }

      // An expired or replaced link still names its address, so the screen offers a fresh one
      // in one press. An invalid link names nobody: signing in is the way to a new one.
      return ScreenContent(
        heading: t(title),
        subtitle: t(body),
        mark: ScreenMark(icon: Self.refusalIcon(refusal), tone: .quiet),
        alert: alert,
        sections: [
          [
            refusal == .invalid
              ? signIn : .button(button(t(.verifyEmailResendButton), .resendVerificationLink))
          ]
        ])
    case nil:
      return ScreenContent(
        heading: t(.verifyEmailTitle),
        subtitle: t(.verifyEmailBody),
        mark: ScreenMark(icon: .mail),
        alert: alert,
        focus: .button(.verifyEmailLink),
        sections: [[.button(button(t(.verifyEmailVerify), .verifyEmailLink))]])
    }
  }
}
