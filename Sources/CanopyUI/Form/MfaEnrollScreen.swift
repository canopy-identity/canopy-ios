import Canopy
import Foundation

extension Screens {
  /// Setting up the second factor the Environment requires, as `#mfaEnroll`, in the phone's
  /// words: the authenticator app on this device is opened with its link, or given the key to
  /// copy, rather than shown a QR code to scan; or a security key or passkey is added. An
  /// expired setup leaves only the way back.
  func mfaEnroll(_ page: MfaEnrollPage, alert: FormMessage?) -> ScreenContent {
    if page.expired {
      return ScreenContent(
        heading: t(.mfaEnrollTitle),
        subtitle: t(.mfaEnrollSubtitle),
        alert: FormMessage(tone: .error, text: t(.mfaEnrollExpired)),
        sections: [[.links([link(t(.commonBack), .openSignIn, back: true)])]]
      )
    }

    let totp = page.factors.contains(.totp) ? page.totp : nil
    let keyOffered = page.factors.contains(.webauthn)
    let keyUsable = keyOffered && flow.platform.webAuthn
    var blocks: [Block] = []
    var focus: FocusTarget?

    if let totp, page.active == .totp || !keyUsable {
      blocks += authenticatorSteps(totp, page)
      focus = .field(.code)
    }

    if keyOffered, !keyUsable, totp == nil {
      blocks.append(
        .notice(FormMessage(tone: .error, text: t(.mfaEnrollWebauthnUnsupportedDevice))))
    }

    if keyUsable, totp == nil || page.active == .webauthn {
      blocks += securityKeyPanel(page)
      focus = .button(.enrollWebAuthn)
    }

    if totp != nil, keyUsable {
      blocks.append(
        .methodRows(
          MethodRowsBlock(
            rows: [
              MethodRow(
                title: t(.mfaEnrollMethodsTotpTitle), detail: t(.mfaEnrollMethodsTotpOpenDetail),
                icon: .phone, selected: page.active == .totp, action: .chooseEnrollFactor(.totp)),
              MethodRow(
                title: t(.mfaEnrollMethodsWebauthnTitle),
                detail: t(.mfaEnrollMethodsWebauthnDetail), icon: .key,
                selected: page.active == .webauthn, action: .chooseEnrollFactor(.webauthn)),
            ], accessibilityLabel: t(.mfaEnrollTabsLabel))))
    }

    return ScreenContent(
      heading: t(.mfaEnrollTitle),
      subtitle: t(.mfaEnrollSubtitle),
      alert: alert,
      focus: focus,
      sections: [blocks]
    )
  }

  /// The authenticator app's steps: add the account to the app on this device by its link or
  /// by the key, then name the factor and type the first code it shows.
  private func authenticatorSteps(_ totp: MfaEnrollmentTotp, _ page: MfaEnrollPage) -> [Block] {
    var adding: [Block] = [
      .step(number: 1, title: t(.mfaEnrollOpenStep)), .paragraph(t(.mfaEnrollOpenBody)),
    ]

    if let url = URL(string: totp.otpauthURI), !totp.otpauthURI.isEmpty {
      adding.append(
        .button(
          button(t(.mfaEnrollOpenApp), .openAuthenticator(url), style: .secondary, isMain: false)))
    }

    if page.appNotOpened {
      adding.append(.notice(FormMessage(tone: .warning, text: t(.mfaEnrollNoApp))))
    }

    // The key with the line that names it, as one block: the line is a label, the box 6 below.
    if !totp.manualEntryKey.isEmpty {
      adding.append(
        .copyBox(
          CopyBoxBlock(
            value: totp.manualEntryKey, copy: t(.shellCopy), copied: t(.shellCopied),
            label: t(.mfaEnrollManualKey))))
    }

    let verifying: [Block] = [
      .step(number: 2, title: t(.mfaEnrollVerifyStep)),
      .field(
        field(
          .factorLabel, .text, label: t(.mfaEnrollNameLabel), maxLength: 80, submit: .enrollTotp)),
      .codeField(
        field(.code, .oneTimeCode, label: t(.mfaEnrollCodeLabel), maxLength: 6, submit: .enrollTotp)
      ),
      .button(button(t(.mfaEnrollVerifyAndContinue), .enrollTotp)),
    ]

    return [
      .group(GroupBlock(blocks: adding, ruled: false)),
      .group(GroupBlock(blocks: verifying, ruled: true)),
    ]
  }

  /// Adding a security key or passkey: the system asks the person to confirm.
  private func securityKeyPanel(_ page: MfaEnrollPage) -> [Block] {
    [.paragraph(t(.mfaEnrollWebauthnBodyDevice))]
      + (config.passkeyLoginEnabled ? [.paragraph(t(.mfaEnrollWebauthnSignsIn))] : [])
      + [.field(field(.factorLabel, .text, label: t(.mfaEnrollNameLabel), maxLength: 80))]
      + (page.webauthnFailed
        ? [.notice(FormMessage(tone: .error, text: t(.mfaEnrollWebauthnError)))] : [])
      + [.button(button(t(.mfaEnrollWebauthnCta), .enrollWebAuthn))]
  }
}
