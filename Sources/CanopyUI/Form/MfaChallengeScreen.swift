import Canopy
import Foundation

extension Screens {
  /// The second factor, as `#mfaChallenge`: the panel of the factor chosen, and a row for each
  /// factor offered to choose another. A locked or expired challenge leaves only the way back.
  func mfaChallenge(_ page: MfaChallengePage, alert: FormMessage?) -> ScreenContent {
    let back = Block.links([link(t(.commonBack), .openSignIn, back: true)])

    // A challenge that offers only a security key, on a device that cannot use one, leaves
    // nothing to answer with: the way back, and why.
    if page.ended || page.factors.isEmpty {
      return ScreenContent(
        heading: t(.mfaChallengeTitle),
        subtitle: t(.mfaChallengeSubtitle),
        alert: page.ended
          ? alert : FormMessage(tone: .error, text: t(.mfaEnrollWebauthnUnsupportedDevice)),
        sections: [[back]]
      )
    }

    let (panel, focus) = challengePanel(page)
    let rows = page.factors.map { factor in
      MethodRow(
        title: t(Self.factorTitle(factor)),
        detail: t(Self.factorDetail(factor)),
        icon: Self.factorIcon(factor),
        selected: factor == page.active,
        action: .chooseFactor(factor))
    }

    return ScreenContent(
      heading: t(.mfaChallengeTitle),
      subtitle: t(.mfaChallengeSubtitle),
      alert: alert,
      focus: focus,
      sections: [
        panel
          + (rows.count < 2
            ? []
            : [
              .methodRows(
                MethodRowsBlock(rows: rows, accessibilityLabel: t(.mfaChallengeTabsLabel)))
            ])
      ]
    )
  }

  /// The chosen factor's panel, and what takes focus in it.
  private func challengePanel(_ page: MfaChallengePage) -> ([Block], FocusTarget?) {
    let checkCode = page.fieldError ? t(.mfaChallengeCheckCode) : nil

    switch page.active {
    case .totp, .recoveryCode:
      let totp = page.active == .totp
      let code = field(
        .code, totp ? .oneTimeCode : .recoveryCode,
        label: t(totp ? .mfaChallengeTotpLabel : .mfaChallengeRecoveryLabel),
        hint: t(totp ? .mfaChallengeTotpHint : .mfaChallengeRecoveryHint), error: checkCode,
        maxLength: totp ? 6 : 19, submit: .verifyMfaCode)

      return (
        [.codeField(code)] + remember() + [.button(button(t(.mfaChallengeVerify), .verifyMfaCode))],
        .field(.code)
      )
    case .emailOtp:
      guard page.emailOtpSent else {
        return (
          [
            .paragraph(t(.mfaChallengeEmailOtpSendHint)),
            .button(button(t(.mfaChallengeEmailOtpSend), .sendMfaEmailCode)),
          ],
          .button(.sendMfaEmailCode)
        )
      }

      let code = field(
        .code, .oneTimeCode, label: t(.mfaChallengeEmailOtpLabel),
        hint: t(.mfaChallengeEmailOtpSentHint), error: checkCode, maxLength: 8,
        submit: .verifyMfaCode)

      return (
        [.codeField(code)] + remember() + [
          .button(button(t(.mfaChallengeVerify), .verifyMfaCode)),
          .button(
            button(
              t(.mfaChallengeEmailOtpResend), .resendMfaEmailCode, style: .secondary,
              isMain: false)),
        ],
        .field(.code)
      )
    case .webauthn:
      return (
        [.paragraph(t(.mfaChallengeWebauthnHint))]
          + (page.webauthnFailed
            ? [.notice(FormMessage(tone: .error, text: t(.mfaChallengeWebauthnError)))] : [])
          + remember()
          + [.button(button(t(.mfaChallengeWebauthnCta), .verifyMfaWebAuthn))],
        .button(.verifyMfaWebAuthn)
      )
    }
  }

  /// "Remember this device", where the Environment trusts a device for some days.
  private func remember() -> [Block] {
    let days = config.mfaTrustedDeviceDays

    guard days > 0 else {
      return []
    }

    let label = t(.mfaChallengeRememberDeviceLabel, ["days": .init(days)])

    return [
      .checkbox(
        CheckboxBlock(
          key: .rememberDevice, label: label, required: false, disabled: activity != nil,
          accessibilityLabel: label))
    ]
  }

  static func factorIcon(_ factor: MfaFactor) -> FormIcon {
    switch factor {
    case .webauthn:
      return .key
    case .totp:
      return .phone
    case .emailOtp:
      return .mail
    case .recoveryCode:
      return .lock
    }
  }

  private static func factorTitle(_ factor: MfaFactor) -> WordingKey {
    switch factor {
    case .webauthn:
      return .mfaChallengeMethodsWebauthnTitle
    case .totp:
      return .mfaChallengeMethodsTotpTitle
    case .emailOtp:
      return .mfaChallengeMethodsEmailOtpTitle
    case .recoveryCode:
      return .mfaChallengeMethodsRecoveryCodeTitle
    }
  }

  private static func factorDetail(_ factor: MfaFactor) -> WordingKey {
    switch factor {
    case .webauthn:
      return .mfaChallengeMethodsWebauthnDetail
    case .totp:
      return .mfaChallengeMethodsTotpDetail
    case .emailOtp:
      return .mfaChallengeMethodsEmailOtpDetail
    case .recoveryCode:
      return .mfaChallengeMethodsRecoveryCodeDetail
    }
  }
}
