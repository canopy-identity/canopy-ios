import Canopy
import Foundation

/// The proofs a change form carries, each as the web account form draws it: the emailed code's
/// first step, its field and "Send another code", the "Verify it's you" fieldset of a person with
/// a second factor, and Cancel beside the main button.
extension AccountScreens {
  /// The security settings' copy of what the person holds, which the change screens read.
  var security: AccountSecurity? {
    data?.security
  }

  /// The proof the person gives before a change.
  var proof: AccountProof {
    security.map(AccountModel.proof) ?? .none
  }

  /// A refused field's line, as `FIELD_HINTS` names it.
  func hint(_ field: AccountField) -> AccountWordingKey {
    switch field {
    case .currentPassword:
      return .accountCheckCurrent
    case .newPassword:
      return .accountChooseDifferent
    case .confirmPassword:
      return .accountEnterSameTwice
    case .newEmail:
      return .accountEnterDifferentAddress
    case .code:
      return .stepUpCheckCode
    }
  }

  /// The line under `field` when the last refusal was about it.
  func fieldError(_ form: ChangeForm, _ field: AccountField) -> String? {
    form.errorField == field ? m(hint(field)) : nil
  }

  /// Cancel and the form's main button side by side, each half the row, as `#submitWithCancel`:
  /// Cancel saves nothing and goes back to the security settings.
  func submitWithCancel(_ submit: ButtonBlock) -> Block {
    .actions([button(m(.cancel), .backToSecurity, style: .secondary, isMain: false), submit])
  }

  /// The code emailed to confirm it's them, as `#emailCodeField`.
  func emailCodeField(_ errorField: AccountField?, submit: FormAction) -> Block {
    .codeField(
      field(
        .code, .oneTimeCode, label: m(.emailCodeLabel),
        error: errorField == .code ? m(.stepUpCheckCode) : nil, maxLength: 6, submit: submit))
  }

  /// "Send another code", as its own part under a form that takes an emailed code.
  func resendPart() -> [Block] {
    [.button(button(m(.emailCodeResend), .resendStepUpCode, style: .secondary, isMain: false))]
  }

  /// The first step of a change for a person who proves it's them with an emailed code: what will
  /// happen, and "Email me a code", which takes focus, as `#emailCodeIntro`.
  func emailCodeIntro(heading: String, subtitle: String?, alert: FormMessage?) -> ScreenContent {
    changeScreen(
      heading: heading, subtitle: subtitle, alert: alert, focus: .button(.sendStepUpCode),
      sections: [
        [.paragraph(m(.emailCodeIntro, ["email": .init(data?.profile.email ?? "")]))],
        [.button(button(m(.emailCodeSend), .sendStepUpCode))],
      ])
  }

  /// "We sent a 6-digit code to …", while a change form takes an emailed code.
  func codeSentAlert() -> FormMessage {
    FormMessage(
      tone: .success, text: m(.emailCodeSent, ["email": .init(data?.profile.email ?? "")]))
  }

  /// A change screen: the wide column and the way back above the heading.
  func changeScreen(
    heading: String, subtitle: String? = nil, alert: FormMessage?, focus: FocusTarget? = nil,
    sections: [[Block]] = []
  ) -> ScreenContent {
    ScreenContent(
      heading: heading, subtitle: subtitle, alert: alert, focus: focus, sections: sections,
      back: link(m(.backToSecurity), .backToSecurity, back: true), wide: true)
  }

  /// The "Verify it's you" fieldset a change form carries for a person with a second factor, as
  /// `#stepUpFields`: the choice when there are several, the code, and a passkey answered
  /// through the system's prompt, chosen first where this device can use one. What takes focus
  /// is the code, unless the passkey is chosen.
  func stepUpFields(_ factors: [SecondProof], _ form: ChangeForm, submit: FormAction) -> (
    block: Block, focus: FocusTarget?
  ) {
    let usable = platform.webAuthn
    let offered = factors.filter { $0 != .webauthn || usable }
    let codeFactors = factors.filter { $0 != .webauthn }
    let hasPasskey = factors.contains(.webauthn)
    let active = Self.activeProof(factors, selected: form.selected, passkeyUsable: usable)
    let passkey = active == .webauthn
    var intro = m(.stepUpIntro)

    if factors.count == 1, let only = factors.first {
      intro += " \(m(Self.proofHint(only)))"
    }

    var blocks: [Block] = [.hint(intro)]

    if factors.count > 1 {
      blocks.append(
        .radios(
          RadioChoicesBlock(
            items: offered.map { factor in
              RadioChoicesBlock.Item(
                text: m(Self.proofTab(factor)), selected: factor == active,
                action: .chooseStepUpProof(factor))
            },
            accessibilityLabel: m(.stepUpHeading), disabled: activity != nil)))
    }

    if !codeFactors.isEmpty, !passkey {
      blocks.append(
        .codeField(
          field(
            .code, .recoveryCode, label: m(.stepUpCodeLabel),
            error: fieldError(form, .code), maxLength: 19, submit: submit)))
    }

    if hasPasskey, passkey {
      blocks.append(.hint(m(.stepUpWebauthnHint)))
    }

    if hasPasskey, (passkey && form.webauthnFailed) || (!usable && codeFactors.isEmpty) {
      blocks.append(.notice(FormMessage(tone: .error, text: m(.stepUpWebauthnError))))
    }

    return (
      .fieldset(FieldsetBlock(legend: m(.stepUpHeading), blocks: blocks)),
      passkey ? nil : .field(.code)
    )
  }

  /// The factor a change form proves with: the one chosen when it is offered, else a passkey
  /// where this device can use one, else the first that takes a code.
  static func activeProof(_ factors: [SecondProof], selected: SecondProof?, passkeyUsable: Bool)
    -> SecondProof
  {
    let offered = factors.filter { $0 != .webauthn || passkeyUsable }

    if let selected, offered.contains(selected) {
      return selected
    }

    if factors.contains(.webauthn), passkeyUsable {
      return .webauthn
    }

    return factors.first { $0 != .webauthn } ?? .webauthn
  }

  /// The line that says how to prove with `factor`, as `PROOF_HINTS` names it.
  static func proofHint(_ factor: SecondProof) -> AccountWordingKey {
    switch factor {
    case .webauthn:
      return .stepUpWebauthnHint
    case .totp:
      return .stepUpTotpHint
    case .recoveryCode:
      return .stepUpRecoveryHint
    }
  }

  /// A factor's name in the choice (`stepUp.factor_tab.<factor>`).
  static func proofTab(_ factor: SecondProof) -> AccountWordingKey {
    switch factor {
    case .webauthn:
      return .stepUpFactorTabWebauthn
    case .totp:
      return .stepUpFactorTabTotp
    case .recoveryCode:
      return .stepUpFactorTabRecoveryCode
    }
  }

  /// A factor's icon, as `PROOF_ICONS` names it.
  static func proofIcon(_ factor: SecondProof) -> FormIcon {
    switch factor {
    case .webauthn:
      return .key
    case .totp:
      return .phone
    case .recoveryCode:
      return .lock
    }
  }

  /// The proof part of a change form: the fieldset for a second factor or the emailed code, and
  /// what takes focus for a refused code.
  private func proofBlocks(_ form: ChangeForm, submit: FormAction) -> (
    blocks: [Block], codeFocus: FocusTarget?
  ) {
    switch proof {
    case .factors(let factors):
      let fieldset = stepUpFields(factors, form, submit: submit)

      return ([fieldset.block], fieldset.focus)
    case .emailCode:
      return ([emailCodeField(form.errorField, submit: submit)], .field(.code))
    case .password, .none:
      return ([], nil)
    }
  }

  // MARK: - The password

  /// Changing the password, or setting a first one, as `#passwordPage`.
  func password(_ form: ChangeForm, alert: FormMessage?) -> ScreenContent {
    let setting = security.map { !$0.canChangePassword } ?? false
    let heading = m(setting ? .passwordSetPageTitle : .passwordPageTitle)
    let subtitle = m(setting ? .passwordSetSubtitle : .passwordSubtitle)
    let emailCode = proof == .emailCode

    if emailCode, !form.codeSent {
      return emailCodeIntro(heading: heading, subtitle: subtitle, alert: alert)
    }

    let policy = config.passwordPolicy
    let proven = proofBlocks(form, submit: .savePassword)
    var blocks: [Block] = []

    if !setting {
      blocks.append(
        .field(
          field(
            .currentPassword, .currentPassword, label: m(.passwordCurrentLabel),
            error: fieldError(form, .currentPassword), submit: .savePassword)))
    }

    blocks += [
      .field(
        field(
          .password, .newPassword, label: m(.passwordNewLabel),
          error: fieldError(form, .newPassword), submit: .savePassword)),
      .field(
        field(
          .confirmPassword, .newPassword, label: m(.passwordConfirmLabel),
          note: t(
            .resetPasswordPolicyHint,
            ["min": .init(policy.minLength), "max": .init(policy.maxLength)]),
          error: fieldError(form, .confirmPassword), submit: .savePassword)),
    ]
    blocks += proven.blocks
    blocks.append(
      submitWithCancel(
        button(m(setting ? .passwordSetSubmit : .passwordSubmit), .savePassword)))

    let focus: FocusTarget?

    switch form.errorField {
    case .currentPassword?:
      focus = .field(.currentPassword)
    case .newPassword?:
      focus = .field(.password)
    case .confirmPassword?:
      focus = .field(.confirmPassword)
    case .code?:
      focus = proven.codeFocus
    case .newEmail?, nil:
      focus = .field(setting ? .password : .currentPassword)
    }

    return changeScreen(
      heading: heading, subtitle: subtitle,
      alert: alert ?? (emailCode ? codeSentAlert() : nil), focus: focus,
      sections: [blocks] + (emailCode ? [resendPart()] : []))
  }

  // MARK: - The address

  /// Changing the address, as `#emailPage`: an address the identity provider manages says so and
  /// offers nothing more.
  func email(_ page: EmailPage, alert: FormMessage?) -> ScreenContent {
    let heading = m(.emailPageTitle)
    let subtitle = m(.formEmailChangeSubtitle)

    if page.ssoManaged {
      return changeScreen(
        heading: heading, subtitle: subtitle,
        alert: FormMessage(tone: .error, text: m(.accountSsoManaged)))
    }

    let emailCode = proof == .emailCode

    if emailCode, !page.form.codeSent {
      return emailCodeIntro(heading: heading, subtitle: subtitle, alert: alert)
    }

    let proven = proofBlocks(page.form, submit: .requestEmailChange)
    var blocks: [Block] = [
      .field(
        field(
          .email, .email, label: m(.emailNewLabel), error: fieldError(page.form, .newEmail),
          submit: .requestEmailChange))
    ]

    if security?.canChangePassword == true {
      blocks.append(
        .field(
          field(
            .currentPassword, .currentPassword, label: m(.emailPasswordLabel),
            error: fieldError(page.form, .currentPassword), submit: .requestEmailChange)))
    }

    blocks += proven.blocks
    blocks.append(submitWithCancel(button(m(.formEmailChangeSend), .requestEmailChange)))

    let focus: FocusTarget?

    switch page.form.errorField {
    case .currentPassword?:
      focus = .field(.currentPassword)
    case .code?:
      focus = proven.codeFocus
    case .newEmail?, .newPassword?, .confirmPassword?, nil:
      focus = .field(.email)
    }

    return changeScreen(
      heading: heading, subtitle: subtitle,
      alert: alert ?? (emailCode ? codeSentAlert() : nil), focus: focus,
      sections: [blocks] + (emailCode ? [resendPart()] : []))
  }

  /// The code emailed to the new address, which makes it the sign-in address, as
  /// `#emailCodePage`.
  func emailCode(_ address: String, alert: FormMessage?) -> ScreenContent {
    changeScreen(
      heading: m(.formEmailChangeHeading),
      subtitle: m(.formEmailChangeCodeBody, ["email": .init(address)]), alert: alert,
      focus: .field(.code),
      sections: [
        [
          .codeField(
            field(
              .code, .oneTimeCode, label: m(.formEmailChangeCodeLabel), maxLength: 6,
              submit: .confirmEmailChange)),
          .button(button(m(.formEmailChangeConfirm), .confirmEmailChange)),
        ]
      ])
  }

  // MARK: - Linked accounts

  /// Linking or unlinking a social account, as `#linkedPage`.
  func linked(_ page: LinkedPage, alert: FormMessage?) -> ScreenContent {
    let link = page.action == .link
    let name: WordVars = ["name": .init(page.name)]
    let heading = m(link ? .linkedAccountsLinkTitle : .linkedAccountsUnlinkTitle, name)
    let subtitle = m(link ? .linkedAccountsLinkSubtitle : .linkedAccountsUnlinkSubtitle, name)
    let emailCode = proof == .emailCode

    if emailCode, !page.form.codeSent {
      return emailCodeIntro(heading: heading, subtitle: subtitle, alert: alert)
    }

    let proven = proofBlocks(page.form, submit: .submitLinked)
    let password = security?.canChangePassword == true
    var blocks: [Block] = []

    if password {
      blocks.append(
        .field(
          field(
            .currentPassword, .currentPassword, label: m(.emailPasswordLabel),
            error: fieldError(page.form, .currentPassword), submit: .submitLinked)))
    }

    blocks += proven.blocks
    blocks.append(
      submitWithCancel(
        button(
          m(link ? .linkedAccountsLinkSubmit : .linkedAccountsUnlinkSubmit, name), .submitLinked)
      ))

    let focus: FocusTarget? =
      page.form.errorField == .code
      ? proven.codeFocus
      : password ? .field(.currentPassword) : proven.codeFocus ?? .button(.submitLinked)

    return changeScreen(
      heading: heading, subtitle: subtitle,
      alert: alert ?? (emailCode ? codeSentAlert() : nil), focus: focus,
      sections: [blocks] + (emailCode ? [resendPart()] : []))
  }
}
