import Canopy
import Foundation

/// "Verify it's you" in front of a change, adding a method, the recovery codes and the
/// confirmations, each as the web account form's function of the same name draws it.
extension AccountScreens {
  /// The words of the "Verify it's you" in front of `purpose`, as `#purposeCopy`.
  struct PurposeCopy: Equatable {
    var heading: String
    var subtitle: String
    var callout: String
    var submit: String
    var noFactor: String
  }

  func purposeCopy(_ purpose: AccountPurpose) -> PurposeCopy {
    switch purpose {
    case .remove(_, let label, let passkey):
      let named: WordVars = ["label": .init(label)]

      return PurposeCopy(
        heading: m(passkey ? .removeFactorPasskeyPageTitle : .removeFactorPageTitle),
        subtitle: m(passkey ? .removeFactorPasskeySubtitle : .removeFactorSubtitle, named),
        callout: m(.removeFactorCallout, named), submit: m(.removeFactorSubmit),
        noFactor: m(passkey ? .removeFactorPasskeyNoStepUpProof : .removeFactorNoStepUpFactor))
    case .regenerate:
      return PurposeCopy(
        heading: m(.regenerateCodesPageTitle), subtitle: m(.regenerateCodesSubtitle),
        callout: m(.regenerateCodesCallout), submit: m(.regenerateCodesSubmit),
        noFactor: m(.regenerateCodesNoStepUpFactor))
    case .add, .addPasskey:
      return PurposeCopy(
        heading: m(.addFactorStepUpTitle), subtitle: m(.addFactorStepUpSubtitle),
        callout: m(.addFactorStepUpCallout), submit: m(.addFactorStepUpSubmit),
        noFactor: m(.addFactorNoStepUpFactor))
    }
  }

  /// The second factors a "Verify it's you" offers, as `#stepUpFactors`: those the person may
  /// prove with, and for new recovery codes an unused recovery code even when no other is
  /// accepted.
  func stepUpFactors(_ purpose: AccountPurpose) -> [SecondProof] {
    if case .factors(let factors) = proof {
      return factors
    }

    if purpose == .regenerate, (security?.recoveryCodesRemaining ?? 0) > 0 {
      return [.recoveryCode]
    }

    return []
  }

  // MARK: - Verify it's you

  /// "Verify it's you" with a second factor, as `#stepUpPage`: the callout, then under the
  /// legend the chosen factor's panel and a row for each factor to choose another. With no
  /// factor this device can prove with, why, and the first method to set up where one can be.
  func stepUp(_ page: StepUpPage, alert: FormMessage?) -> ScreenContent {
    let copy = purposeCopy(page.purpose)
    let factors = stepUpFactors(page.purpose).filter { $0 != .webauthn || platform.webAuthn }

    guard let first = factors.first else {
      return changeScreen(
        heading: copy.heading, subtitle: copy.subtitle,
        alert: FormMessage(tone: .error, text: copy.noFactor),
        sections: security?.canAddSecondFactor == true
          ? [[.links([link(m(.addFactorAddFirstButton), .openChange(.addSecondFactor))])]] : [])
    }

    let active =
      page.active.flatMap { factors.contains($0) ? $0 : nil }
      ?? factors.first { $0 != .webauthn } ?? first
    let rows = factors.map { factor in
      MethodRow(
        title: t(Self.methodTitle(factor)), detail: t(Self.methodDetail(factor)),
        icon: Self.proofIcon(factor), selected: factor == active,
        action: .chooseStepUpProof(factor))
    }
    var fieldset: [Block] = [.hint(m(.stepUpIntro)), .body(panel(active, page, copy))]

    if rows.count > 1 {
      fieldset.append(
        .methodRows(MethodRowsBlock(rows: rows, accessibilityLabel: m(.stepUpHeading))))
    }

    return changeScreen(
      heading: copy.heading, subtitle: copy.subtitle, alert: alert,
      focus: active == .webauthn ? .button(.proveWithPasskey) : .field(.code),
      sections: [
        [
          .notice(FormMessage(tone: .warning, text: copy.callout)),
          .fieldset(FieldsetBlock(legend: m(.stepUpHeading), blocks: fieldset)),
        ]
      ])
  }

  /// The chosen factor's panel: the passkey's prompt, or the code and Cancel beside the submit.
  private func panel(_ factor: SecondProof, _ page: StepUpPage, _ copy: PurposeCopy) -> [Block] {
    if factor == .webauthn {
      return [.paragraph(m(.stepUpWebauthnHint))]
        + (page.webauthnFailed
          ? [.notice(FormMessage(tone: .error, text: m(.stepUpWebauthnError)))] : [])
        + [.button(button(copy.submit, .proveWithPasskey, icon: .key))]
    }

    let totp = factor == .totp

    return [
      .codeField(
        field(
          .code, totp ? .oneTimeCode : .recoveryCode,
          label: m(totp ? .stepUpTotpLabel : .stepUpRecoveryLabel),
          hint: m(totp ? .stepUpTotpHint : .stepUpRecoveryHint),
          error: page.fieldError ? m(.stepUpCheckCode) : nil, maxLength: totp ? 6 : 19,
          submit: .proveStepUp)),
      submitWithCancel(button(copy.submit, .proveStepUp)),
    ]
  }

  static func methodTitle(_ factor: SecondProof) -> WordingKey {
    switch factor {
    case .webauthn:
      return .mfaChallengeMethodsWebauthnTitle
    case .totp:
      return .mfaChallengeMethodsTotpTitle
    case .recoveryCode:
      return .mfaChallengeMethodsRecoveryCodeTitle
    }
  }

  static func methodDetail(_ factor: SecondProof) -> WordingKey {
    switch factor {
    case .webauthn:
      return .mfaChallengeMethodsWebauthnDetail
    case .totp:
      return .mfaChallengeMethodsTotpDetail
    case .recoveryCode:
      return .mfaChallengeMethodsRecoveryCodeDetail
    }
  }

  /// "Verify it's you" for a person with no second factor, as `#firstProofPage`: the current
  /// password, or with none a code emailed to their address; with neither, why.
  func firstProof(_ page: FirstProofPage, alert: FormMessage?) -> ScreenContent {
    let purpose = page.purpose
    let passkeyAdd = purpose == .addPasskey
    var heading = m(.addFactorStepUpTitle)
    var subtitle = m(passkeyAdd ? .addFactorPasskeyStepUpSubtitle : .addFactorFirstStepUpSubtitle)
    var noProof = m(
      passkeyAdd ? .addFactorPasskeyNoStepUpProof : .addFactorNoFirstStepUpProof)
    var submit = m(.addFactorStepUpSubmit)

    if case .remove(_, _, let passkey) = purpose {
      let copy = purposeCopy(purpose)

      heading = copy.heading
      subtitle = copy.subtitle
      noProof = m(passkey ? .removeFactorPasskeyNoStepUpProof : .removeFactorNoFirstStepUpProof)
      submit = m(.removeFactorSubmit)
    }

    switch proof {
    case .password:
      return changeScreen(
        heading: heading, subtitle: subtitle, alert: alert, focus: .field(.currentPassword),
        sections: [
          [
            .field(
              field(
                .currentPassword, .currentPassword, label: m(.passwordCurrentLabel),
                error: page.errorField == .currentPassword ? m(.accountCheckCurrent) : nil,
                submit: .submitFirstProof)),
            submitWithCancel(button(submit, .submitFirstProof)),
          ]
        ])
    case .emailCode where !page.codeSent:
      return emailCodeIntro(heading: heading, subtitle: subtitle, alert: alert)
    case .emailCode:
      return changeScreen(
        heading: heading, subtitle: subtitle, alert: alert ?? codeSentAlert(),
        focus: .field(.code),
        sections: [
          [
            emailCodeField(page.errorField, submit: .submitFirstProof),
            submitWithCancel(button(submit, .submitFirstProof)),
          ],
          resendPart(),
        ])
    case .factors, .none:
      return changeScreen(heading: heading, alert: FormMessage(tone: .error, text: noProof))
    }
  }

  // MARK: - Adding a method

  /// Choosing the method to add, as `#addMethodPage`: a card for each kind the Environment
  /// allows.
  func addMethod(alert: FormMessage?) -> ScreenContent {
    let kinds = security?.secondFactorKinds ?? []
    var cards: [Block] = []

    if kinds.contains(.totp) {
      cards.append(
        .choice(
          ChoiceBlock(
            icon: .phone, title: m(.addFactorTotpCardTitle), detail: m(.addFactorTotpCardBody),
            action: .startAuthenticatorSetup)))
    }

    if kinds.contains(.webauthn), platform.webAuthn {
      cards.append(
        .choice(
          ChoiceBlock(
            icon: .key, title: m(.addFactorWebauthnCardTitle),
            detail: m(.addFactorWebauthnCardBody), action: .openSecurityKeySetup)))
    }

    return changeScreen(
      heading: m(.addFactorPageTitle), subtitle: m(.addFactorPickerSubtitle), alert: alert,
      sections: [cards])
  }

  /// Whether the person can add a second factor on this device: the Environment allows one, and
  /// an authenticator app or a security key this device can run is among the kinds it offers. A
  /// security key needs native passkeys, so without them it is not offered at all.
  func canAddMethod(_ security: AccountSecurity) -> Bool {
    let kinds = security.secondFactorKinds

    return security.canAddSecondFactor
      && (kinds.contains(.totp) || (kinds.contains(.webauthn) && platform.webAuthn))
  }

  /// Setting up an authenticator app, as `#totpPage` in the phone's words: the app on this
  /// device opened with its link, or given the key to copy, rather than a QR code to scan; then
  /// the name and the first code it shows. An expired setup says so and offers nothing more.
  func addTotp(_ page: TotpSetupPage, alert: FormMessage?) -> ScreenContent {
    let heading = m(.addFactorTotpPageTitle)

    if page.expired {
      return changeScreen(
        heading: heading,
        alert: FormMessage(tone: .error, text: m(.addFactorTotpSessionExpired)))
    }

    let enrollment = page.enrollment
    var adding: [Block] = []

    if let url = URL(string: enrollment.otpauthURI), !enrollment.otpauthURI.isEmpty {
      adding.append(
        .button(
          button(
            m(.addFactorTotpOpenApp), .openAuthenticator(url), style: .secondary, isMain: false)))
    }

    if page.appNotOpened {
      adding.append(.notice(FormMessage(tone: .warning, text: m(.addFactorTotpNoApp))))
    }

    if !enrollment.manualEntryKey.isEmpty {
      adding.append(
        .copyBox(
          CopyBoxBlock(
            value: enrollment.manualEntryKey, copy: t(.shellCopy), copied: t(.shellCopied),
            label: m(.addFactorTotpManualKey))))
    }

    let verifying: [Block] = [
      .field(
        field(
          .factorLabel, .text, label: m(.addFactorTotpLabelField), hint: m(.addFactorTotpLabelHint),
          maxLength: 80, submit: .verifyAuthenticator)),
      .codeField(
        field(
          .code, .oneTimeCode, label: m(.addFactorTotpCodeField),
          error: page.codeRejected ? m(.addFactorTotpEnterCurrent) : nil, maxLength: 6,
          submit: .verifyAuthenticator)),
      submitWithCancel(button(m(.addFactorTotpSubmit), .verifyAuthenticator)),
    ]
    let groups: [Block] =
      adding.isEmpty
      ? [.group(GroupBlock(blocks: verifying, ruled: false))]
      : [
        .group(GroupBlock(blocks: adding, ruled: false)),
        .group(GroupBlock(blocks: verifying, ruled: true)),
      ]

    return changeScreen(
      heading: heading, subtitle: m(.addFactorTotpOpenSubtitle),
      alert: page.codeRejected
        ? FormMessage(tone: .error, text: m(.addFactorTotpInvalidCode)) : alert,
      focus: .field(.code), sections: [groups])
  }

  /// Adding a security key, or a passkey to sign in with, as `#webAuthnPage`: the device's
  /// prompt does the work; a device that cannot run it says so, with the authenticator app in its
  /// place where that is allowed.
  func addWebAuthn(passkey: Bool, failed: Bool, alert: FormMessage?) -> ScreenContent {
    let heading = m(passkey ? .addFactorWebauthnPasskeyPageTitle : .addFactorWebauthnPageTitle)
    let usable = passkey ? platform.passkeys : platform.webAuthn

    guard usable else {
      let offersApp = !passkey && security?.secondFactorKinds.contains(.totp) == true
      let unsupported = m(
        passkey ? .addFactorWebauthnPasskeyDeviceUnsupported : .addFactorWebauthnDeviceUnsupported)

      return changeScreen(
        heading: heading, alert: alert,
        sections: [
          [.notice(FormMessage(tone: .warning, text: unsupported))]
            + (offersApp
              ? [.links([link(m(.addFactorWebauthnUseAuthenticator), .startAuthenticatorSetup)])]
              : [])
        ])
    }

    var blocks: [Block] = [
      .paragraph(m(.addFactorWebauthnDeviceSubtitle)),
      .field(
        field(
          .factorLabel, .text,
          label: m(passkey ? .addFactorWebauthnPasskeyLabelField : .addFactorWebauthnLabelField),
          hint: m(.addFactorWebauthnLabelHint), maxLength: 80, submit: .addKey(passkey: passkey))),
    ]

    if failed {
      blocks.append(
        .notice(
          FormMessage(
            tone: .error,
            text: m(
              passkey ? .addFactorWebauthnPasskeyCeremonyFailed : .addFactorWebauthnCeremonyFailed)
          )))
    }

    blocks.append(
      .button(
        button(
          m(passkey ? .addFactorWebauthnPasskeyCta : .addFactorWebauthnCta),
          .addKey(passkey: passkey))))

    return changeScreen(
      heading: heading, alert: alert, focus: .field(.factorLabel), sections: [blocks])
  }

  // MARK: - The recovery codes

  /// The recovery codes, shown once, as `#codesPage`: the warning, the codes, Copy and "Save or
  /// share" side by side, and the box that says they were saved, checked when Continue is pressed.
  /// The screen has no way back but Continue.
  func codes(_ page: CodesPage, alert: FormMessage?) -> ScreenContent {
    let text = page.codes.joined(separator: "\n")
    let error = page.ackError ? t(.recoveryCodesAcknowledgeRequired) : nil
    let acknowledge = t(.recoveryCodesAcknowledge)
    var copy = button(t(.shellCopy), .copy(text), style: .secondary, isMain: false, icon: .copy)

    copy.doneLabel = t(.shellCopied)

    return ScreenContent(
      heading: t(.recoveryCodesTitle), subtitle: t(.recoveryCodesSubtitle), alert: alert,
      focus: page.ackError ? .field(.acknowledgement) : nil,
      sections: [
        [
          .notice(FormMessage(tone: .warning, text: t(.recoveryCodesWarning))),
          .codeGrid(
            CodeGridBlock(codes: page.codes, accessibilityLabel: t(.recoveryCodesListLabel))),
          .actions([
            copy,
            button(
              t(.recoveryCodesShare), .share(text), style: .secondary, isMain: false, icon: .share),
          ]),
          .checkbox(
            CheckboxBlock(
              key: .acknowledgement, label: acknowledge, error: error, required: true,
              disabled: activity != nil, accessibilityLabel: acknowledge,
              accessibilityHint: Self.described(error))),
          .button(button(t(.recoveryCodesContinue), .continueFromCodes)),
        ]
      ], wide: true)
  }

  // MARK: - Confirming

  /// Signing out everywhere else, or no longer trusting any device, as `#confirmPage`: signing
  /// out may take this device too.
  func confirm(_ kind: ConfirmKind, alert: FormMessage?) -> ScreenContent {
    let signOut = kind == .signOutEverywhere
    var blocks: [Block] = []

    if signOut {
      let label = m(.confirmSignOutEverywhereIncludeThisDevice)

      blocks.append(
        .checkbox(
          CheckboxBlock(
            key: .includeThisDevice, label: label, required: false, disabled: activity != nil,
            accessibilityLabel: label)))
    }

    blocks.append(
      submitWithCancel(
        button(
          m(signOut ? .confirmSignOutEverywhereSubmit : .confirmRevokeAllDevicesSubmit),
          .confirmChange, style: .danger)))

    return changeScreen(
      heading: m(signOut ? .confirmSignOutEverywhereTitle : .confirmRevokeAllDevicesTitle),
      subtitle: m(signOut ? .confirmSignOutEverywhereBody : .confirmRevokeAllDevicesBody),
      alert: alert, sections: [blocks])
  }
}
