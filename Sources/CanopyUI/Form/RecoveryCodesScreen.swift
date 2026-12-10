import Canopy
import Foundation

extension Screens {
  /// The recovery codes of a factor just set up, shown once, as `#recoveryCodes`: the warning,
  /// the codes, Copy and "Save or share" side by side, and the box that says they were saved, which is
  /// checked when Continue is pressed rather than by the form's own checks.
  func recoveryCodes(_ page: MfaEnrollmentCodesPage, alert: FormMessage?) -> ScreenContent {
    let codes = Self.codes(page.next)
    let text = codes.joined(separator: "\n")
    let error = page.ackError ? t(.recoveryCodesAcknowledgeRequired) : nil
    let acknowledge = t(.recoveryCodesAcknowledge)

    return ScreenContent(
      heading: t(.recoveryCodesTitle),
      subtitle: t(.recoveryCodesSubtitle),
      alert: alert,
      focus: page.ackError ? .field(.acknowledgement) : nil,
      sections: [
        [
          .notice(FormMessage(tone: .warning, text: t(.recoveryCodesWarning))),
          .codeGrid(CodeGridBlock(codes: codes, accessibilityLabel: t(.recoveryCodesListLabel))),
          .actions([
            copy(text),
            button(
              t(.recoveryCodesShare), .share(text), style: .secondary, isMain: false, icon: .share),
          ]),
          .checkbox(
            CheckboxBlock(
              key: .acknowledgement, label: acknowledge, error: error, required: true,
              disabled: activity != nil, accessibilityLabel: acknowledge,
              accessibilityHint: Self.described(error))),
          .button(button(t(.recoveryCodesContinue), .acknowledgeRecoveryCodes)),
        ]
      ]
    )
  }

  /// Copy, which says Copied for a moment after it copied, as the web form's `copyButton`.
  private func copy(_ text: String) -> ButtonBlock {
    var copy = button(t(.shellCopy), .copy(text), style: .secondary, isMain: false, icon: .copy)

    copy.doneLabel = t(.shellCopied)

    return copy
  }

  /// The codes the step that follows carries.
  static func codes(_ next: AfterCodes) -> [String] {
    switch next {
    case .signedIn(let step):
      return step.recoveryCodes ?? []
    case .profile(let hold):
      return hold.recoveryCodes ?? []
    }
  }
}
