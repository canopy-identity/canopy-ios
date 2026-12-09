import Foundation

/// Every wording key the account form reads of its own, by the key the hosted security pages and
/// the web account form read it under, so no key is spelled anywhere else. The account form's
/// text read (`getText(form: .account)`) answers each one in the language shown. The keys it
/// shares with the sign-in form (the sign-up fields' words, `common.*`, the footer's) are
/// `WordingKey`'s.
enum AccountWordingKey: String, CaseIterable, Sendable {
  // MARK: The frame

  case title = "authHosted.mfaManage.title"
  case subtitle = "authHosted.mfaManage.subtitle"
  case tabsLabel = "authHosted.mfaManage.tabs.label"
  case tabsSecurity = "authHosted.mfaManage.tabs.security"
  case tabsProfile = "authHosted.mfaManage.tabs.profile"
  case backToSecurity = "authHosted.mfaManage.done.back_to_security"
  case expiredTitle = "authHosted.mfaManage.expired_title"
  case sessionExpired = "authHosted.mfaManage.session_expired"
  case deviceName = "authHosted.mfaManage.device_name"
  case cancel = "authHosted.mfaManage.confirm.cancel"

  // MARK: How you sign in

  case signInSectionTitle = "authHosted.mfaManage.signIn.section_title"
  case signInSectionDetail = "authHosted.mfaManage.signIn.section_detail"
  case signInEmailLabel = "authHosted.mfaManage.signIn.email_label"
  case signInEmailManaged = "authHosted.mfaManage.signIn.email_managed"
  case signInChange = "authHosted.mfaManage.signIn.change"
  case signInPasswordLabel = "authHosted.mfaManage.signIn.password_label"
  case signInNotSetDetail = "authHosted.mfaManage.signIn.not_set_detail"
  case signInPasskeyLabel = "authHosted.mfaManage.signIn.passkey_label"
  case signInPasskeyAddDetail = "authHosted.mfaManage.signIn.passkey_add_detail"
  case signInPasskeyAddLink = "authHosted.mfaManage.signIn.passkey_add_link"
  case passwordSet = "authHosted.mfaManage.password.set"
  case passwordNotSet = "authHosted.mfaManage.password.not_set"
  case passwordSetLink = "authHosted.mfaManage.password.set_link"

  // MARK: Two-step verification

  case twoStepSectionTitle = "authHosted.mfaManage.twoStep.section_title"
  case twoStepSectionDetail = "authHosted.mfaManage.twoStep.section_detail"
  case twoStepOffDetail = "authHosted.mfaManage.twoStep.off_detail"
  case twoStepStateOn = "authHosted.mfaManage.twoStep.state_on"
  case twoStepStateOff = "authHosted.mfaManage.twoStep.state_off"
  case twoStepEmptyTitle = "authHosted.mfaManage.twoStep.empty_title"
  case twoStepEmptyDetail = "authHosted.mfaManage.twoStep.empty_detail"
  case twoStepSetUpFirst = "authHosted.mfaManage.twoStep.set_up_first"
  case twoStepAddMethod = "authHosted.mfaManage.twoStep.add_method"
  case twoStepFooterMethods = "authHosted.mfaManage.twoStep.footer_methods"
  case twoStepFooterNotAllowed = "authHosted.mfaManage.twoStep.footer_not_allowed"
  case twoStepCodesTitle = "authHosted.mfaManage.twoStep.codes_title"
  case twoStepCodesDetail = "authHosted.mfaManage.twoStep.codes_detail"
  case twoStepNewCodes = "authHosted.mfaManage.twoStep.new_codes"
  case twoStepActions = "authHosted.mfaManage.twoStep.actions"
  case factorsTypeTotp = "authHosted.mfaManage.factors.types.totp"
  case factorsTypeWebauthn = "authHosted.mfaManage.factors.types.webauthn"
  case factorsLastUsed = "authHosted.mfaManage.factors.last_used"
  case factorsNeverUsed = "authHosted.mfaManage.factors.never_used"
  case factorsNotAllowed = "authHosted.mfaManage.factors.not_allowed"
  case factorsRemoveLink = "authHosted.mfaManage.factors.remove_link"

  // MARK: Where you're signed in, and trusted devices

  case signedInSectionTitle = "authHosted.mfaManage.signedIn.section_title"
  case signedInSectionDetail = "authHosted.mfaManage.signedIn.section_detail"
  case signedInTrustedTitle = "authHosted.mfaManage.signedIn.trusted_title"
  case signedInTrustedDetail = "authHosted.mfaManage.signedIn.trusted_detail"
  case signedInStopTrusting = "authHosted.mfaManage.signedIn.stop_trusting"
  case signedInStopTrustingAll = "authHosted.mfaManage.signedIn.stop_trusting_all"
  case signedInFooterTrusted = "authHosted.mfaManage.signedIn.footer_trusted"
  case signedInSignOutEverywhereElse = "authHosted.mfaManage.signedIn.sign_out_everywhere_else"
  case sessionsThisDevice = "authHosted.mfaManage.sessions.this_device"
  case sessionsSignedIn = "authHosted.mfaManage.sessions.signed_in"
  case sessionsUnknownDevice = "authHosted.mfaManage.sessions.unknown_device"
  case sessionsSignOutLink = "authHosted.mfaManage.sessions.sign_out_link"
  case sessionsFooterMore = "authHosted.mfaManage.sessions.footer_more"
  case sessionsFooterCount = "authHosted.mfaManage.sessions.footer_count"
  case sessionsSignedOutTitle = "authHosted.mfaManage.sessions.signed_out_title"
  case sessionsSignedOutBody = "authHosted.mfaManage.sessions.signed_out_body"
  case trustedDevicesLastSeen = "authHosted.mfaManage.trustedDevices.last_seen"
  case trustedDevicesUnnamedDevice = "authHosted.mfaManage.trustedDevices.unnamed_device"

  // MARK: Linked sign-in accounts

  case linkedAccountsLinkedOn = "authHosted.mfaManage.linkedAccounts.linked_on"
  case linkedAccountsNotLinked = "authHosted.mfaManage.linkedAccounts.not_linked"
  case linkedAccountsUnlinkLink = "authHosted.mfaManage.linkedAccounts.unlink_link"
  case linkedAccountsLinkLink = "authHosted.mfaManage.linkedAccounts.link_link"

  // MARK: What an action did

  case noticeSessionSignedOut = "authHosted.mfaManage.notices.session_signed_out"
  case noticeDeviceRevoked = "authHosted.mfaManage.notices.device_revoked"
  case noticePasswordSet = "authHosted.mfaManage.notices.password_set"
  case noticePasswordChanged = "authHosted.mfaManage.notices.password_changed"
  case noticeEmailChanged = "authHosted.mfaManage.notices.email_changed"
  case noticeAccountLinked = "authHosted.mfaManage.notices.account_linked"
  case noticeAccountUnlinked = "authHosted.mfaManage.notices.account_unlinked"
  case noticeMethodAdded = "authHosted.mfaManage.notices.method_added"
  case noticeMethodRemoved = "authHosted.mfaManage.notices.method_removed"
  case noticePasskeyAdded = "authHosted.mfaManage.notices.passkey_added"
  case noticeCodesRegenerated = "authHosted.mfaManage.notices.codes_regenerated"
  case noticeDevicesRevoked = "authHosted.mfaManage.notices.devices_revoked"
  case noticeOtherSessionsSignedOut = "authHosted.mfaManage.notices.other_sessions_signed_out"

  // MARK: The profile

  case profileSectionTitle = "authHosted.mfaManage.profile.section_title"
  case profileSectionDetail = "authHosted.mfaManage.profile.section_detail"
  case profileFirstLabel = "authHosted.mfaManage.profile.first_label"
  case profileLastLabel = "authHosted.mfaManage.profile.last_label"
  case profileManaged = "authHosted.mfaManage.profile.managed"
  case profileDetailsTitle = "authHosted.mfaManage.profile.details_title"
  case profileDetailsDetail = "authHosted.mfaManage.profile.details_detail"
  case profileLocked = "authHosted.mfaManage.profile.locked"
  case profileSave = "authHosted.mfaManage.profile.save"
  case profileDiscard = "authHosted.mfaManage.profile.discard"
  case profileSaving = "authHosted.mfaManage.profile.saving"
  case profileFooterPlain = "authHosted.mfaManage.profile.footer_plain"
  case profileFooterClean = "authHosted.mfaManage.profile.footer_clean"
  case profileFooterUnsaved = "authHosted.mfaManage.profile.footer_unsaved"
  case profileFooterSaved = "authHosted.mfaManage.profile.footer_saved"
  case profileFooterRefused = "authHosted.mfaManage.profile.footer_refused"
  case profileConflict = "authHosted.mfaManage.profile.conflict"
  case profileFieldsChanged = "authHosted.mfaManage.profile.fields_changed"

  // MARK: The password

  case passwordPageTitle = "authHosted.mfaManage.password.page_title"
  case passwordSubtitle = "authHosted.mfaManage.password.subtitle"
  case passwordSetPageTitle = "authHosted.mfaManage.password.set_page_title"
  case passwordSetSubtitle = "authHosted.mfaManage.password.set_subtitle"
  case passwordCurrentLabel = "authHosted.mfaManage.password.current_label"
  case passwordNewLabel = "authHosted.mfaManage.password.new_label"
  case passwordConfirmLabel = "authHosted.mfaManage.password.confirm_label"
  case passwordMismatch = "authHosted.mfaManage.password.mismatch"
  case passwordSubmit = "authHosted.mfaManage.password.submit"
  case passwordSetSubmit = "authHosted.mfaManage.password.set_submit"

  // MARK: What a change's refusal says

  case accountCurrentIncorrect = "authHosted.mfaManage.account.current_incorrect"
  case accountBreached = "authHosted.mfaManage.account.breached"
  case accountLength = "authHosted.mfaManage.account.length"
  case accountSameEmail = "authHosted.mfaManage.account.same_email"
  case accountSsoManaged = "authHosted.mfaManage.account.sso_managed"
  case accountCheckCurrent = "authHosted.mfaManage.account.check_current"
  case accountChooseDifferent = "authHosted.mfaManage.account.choose_different"
  case accountEnterSameTwice = "authHosted.mfaManage.account.enter_same_twice"
  case accountEnterDifferentAddress = "authHosted.mfaManage.account.enter_different_address"

  // MARK: Verify it's you

  case stepUpHeading = "authHosted.mfaManage.stepUp.heading"
  case stepUpIntro = "authHosted.mfaManage.stepUp.intro"
  case stepUpFactorTabWebauthn = "authHosted.mfaManage.stepUp.factor_tab.webauthn"
  case stepUpFactorTabTotp = "authHosted.mfaManage.stepUp.factor_tab.totp"
  case stepUpFactorTabRecoveryCode = "authHosted.mfaManage.stepUp.factor_tab.recovery_code"
  case stepUpCodeLabel = "authHosted.mfaManage.stepUp.code_label"
  case stepUpWebauthnHint = "authHosted.mfaManage.stepUp.webauthn_hint"
  case stepUpWebauthnError = "authHosted.mfaManage.stepUp.webauthn_error"
  case stepUpWebauthnWaiting = "authHosted.mfaManage.stepUp.webauthn_waiting"
  case stepUpTotpLabel = "authHosted.mfaManage.stepUp.totp_label"
  case stepUpTotpHint = "authHosted.mfaManage.stepUp.totp_hint"
  case stepUpRecoveryLabel = "authHosted.mfaManage.stepUp.recovery_label"
  case stepUpRecoveryHint = "authHosted.mfaManage.stepUp.recovery_hint"
  case stepUpCheckCode = "authHosted.mfaManage.stepUp.check_code"
  case stepUpInvalid = "authHosted.mfaManage.stepUp.invalid"
  case emailCodeLabel = "authHosted.mfaManage.emailCode.label"
  case emailCodeSend = "authHosted.mfaManage.emailCode.send"
  case emailCodeResend = "authHosted.mfaManage.emailCode.resend"
  case emailCodeIntro = "authHosted.mfaManage.emailCode.intro"
  case emailCodeSent = "authHosted.mfaManage.emailCode.sent"

  // MARK: The address

  case emailPageTitle = "authHosted.mfaManage.email.page_title"
  case emailNewLabel = "authHosted.mfaManage.email.new_label"
  case emailPasswordLabel = "authHosted.mfaManage.email.password_label"

  // MARK: Linking and unlinking

  case linkedAccountsLinkTitle = "authHosted.mfaManage.linkedAccounts.link_title"
  case linkedAccountsLinkSubtitle = "authHosted.mfaManage.linkedAccounts.link_subtitle"
  case linkedAccountsLinkSubmit = "authHosted.mfaManage.linkedAccounts.link_submit"
  case linkedAccountsUnlinkTitle = "authHosted.mfaManage.linkedAccounts.unlink_title"
  case linkedAccountsUnlinkSubtitle = "authHosted.mfaManage.linkedAccounts.unlink_subtitle"
  case linkedAccountsUnlinkSubmit = "authHosted.mfaManage.linkedAccounts.unlink_submit"
  case linkedAccountsRefusalsLinkTaken = "authHosted.mfaManage.linkedAccounts.refusals.linkTaken"
  case linkedAccountsRefusalsAlreadyLinked =
    "authHosted.mfaManage.linkedAccounts.refusals.alreadyLinked"
  case linkedAccountsRefusalsSsoManaged = "authHosted.mfaManage.linkedAccounts.refusals.ssoManaged"
  case linkedAccountsRefusalsProviderOff =
    "authHosted.mfaManage.linkedAccounts.refusals.providerOff"
  case linkedAccountsRefusalsProviderUnreachable =
    "authHosted.mfaManage.linkedAccounts.refusals.providerUnreachable"
  case linkedAccountsRefusalsLastSignInMethod =
    "authHosted.mfaManage.linkedAccounts.refusals.lastSignInMethod"
  case linkedAccountsRefusalsNotFound = "authHosted.mfaManage.linkedAccounts.refusals.notFound"
  case linkedAccountsRefusalsCodeNotOffered =
    "authHosted.mfaManage.linkedAccounts.refusals.codeNotOffered"
  case linkedAccountsRefusalsCodeTooSoon =
    "authHosted.mfaManage.linkedAccounts.refusals.codeTooSoon"
  case linkedAccountsRefusalsFailed = "authHosted.mfaManage.linkedAccounts.refusals.failed"

  // MARK: Removing a method, and new recovery codes

  case removeFactorPageTitle = "authHosted.mfaManage.removeFactor.page_title"
  case removeFactorPasskeyPageTitle = "authHosted.mfaManage.removeFactor.passkey_page_title"
  case removeFactorSubtitle = "authHosted.mfaManage.removeFactor.subtitle"
  case removeFactorPasskeySubtitle = "authHosted.mfaManage.removeFactor.passkey_subtitle"
  case removeFactorCallout = "authHosted.mfaManage.removeFactor.callout"
  case removeFactorSubmit = "authHosted.mfaManage.removeFactor.submit"
  case removeFactorNoStepUpFactor = "authHosted.mfaManage.removeFactor.no_step_up_factor"
  case removeFactorPasskeyNoStepUpProof =
    "authHosted.mfaManage.removeFactor.passkey_no_step_up_proof"
  case removeFactorNoFirstStepUpProof = "authHosted.mfaManage.removeFactor.no_first_step_up_proof"
  case regenerateCodesPageTitle = "authHosted.mfaManage.regenerateCodes.page_title"
  case regenerateCodesSubtitle = "authHosted.mfaManage.regenerateCodes.subtitle"
  case regenerateCodesCallout = "authHosted.mfaManage.regenerateCodes.callout"
  case regenerateCodesSubmit = "authHosted.mfaManage.regenerateCodes.submit"
  case regenerateCodesNoStepUpFactor = "authHosted.mfaManage.regenerateCodes.no_step_up_factor"

  // MARK: Adding a method

  case addFactorStepUpTitle = "authHosted.mfaManage.addFactor.step_up_title"
  case addFactorStepUpSubtitle = "authHosted.mfaManage.addFactor.step_up_subtitle"
  case addFactorStepUpCallout = "authHosted.mfaManage.addFactor.step_up_callout"
  case addFactorStepUpSubmit = "authHosted.mfaManage.addFactor.step_up_submit"
  case addFactorNoStepUpFactor = "authHosted.mfaManage.addFactor.no_step_up_factor"
  case addFactorAddFirstButton = "authHosted.mfaManage.addFactor.add_first_button"
  case addFactorFirstStepUpSubtitle = "authHosted.mfaManage.addFactor.first_step_up_subtitle"
  case addFactorPasskeyStepUpSubtitle = "authHosted.mfaManage.addFactor.passkey_step_up_subtitle"
  case addFactorNoFirstStepUpProof = "authHosted.mfaManage.addFactor.no_first_step_up_proof"
  case addFactorPasskeyNoStepUpProof = "authHosted.mfaManage.addFactor.passkey_no_step_up_proof"
  case addFactorPageTitle = "authHosted.mfaManage.addFactor.page_title"
  case addFactorPickerSubtitle = "authHosted.mfaManage.addFactor.picker_subtitle"
  case addFactorTotpCardTitle = "authHosted.mfaManage.addFactor.totp_card_title"
  case addFactorTotpCardBody = "authHosted.mfaManage.addFactor.totp_card_body"
  case addFactorWebauthnCardTitle = "authHosted.mfaManage.addFactor.webauthn_card_title"
  case addFactorWebauthnCardBody = "authHosted.mfaManage.addFactor.webauthn_card_body"

  // MARK: The authenticator app

  case addFactorTotpPageTitle = "authHosted.mfaManage.addFactor.totp.page_title"
  case addFactorTotpOpenSubtitle = "authHosted.mfaManage.addFactor.totp.open_subtitle"
  case addFactorTotpOpenApp = "authHosted.mfaManage.addFactor.totp.open_app"
  case addFactorTotpNoApp = "authHosted.mfaManage.addFactor.totp.no_app"
  case addFactorTotpManualKey = "authHosted.mfaManage.addFactor.totp.manual_key"
  case addFactorTotpLabelField = "authHosted.mfaManage.addFactor.totp.label_field"
  case addFactorTotpLabelHint = "authHosted.mfaManage.addFactor.totp.label_hint"
  case addFactorTotpCodeField = "authHosted.mfaManage.addFactor.totp.code_field"
  case addFactorTotpEnterCurrent = "authHosted.mfaManage.addFactor.totp.enter_current"
  case addFactorTotpInvalidCode = "authHosted.mfaManage.addFactor.totp.invalid_code"
  case addFactorTotpSubmit = "authHosted.mfaManage.addFactor.totp.submit"
  case addFactorTotpSessionExpired = "authHosted.mfaManage.addFactor.totp.session_expired"

  // MARK: A security key or passkey

  case addFactorWebauthnPageTitle = "authHosted.mfaManage.addFactor.webauthn.page_title"
  case addFactorWebauthnPasskeyPageTitle =
    "authHosted.mfaManage.addFactor.webauthn.passkey_page_title"
  case addFactorWebauthnDeviceSubtitle = "authHosted.mfaManage.addFactor.webauthn.device_subtitle"
  case addFactorWebauthnLabelField = "authHosted.mfaManage.addFactor.webauthn.label_field"
  case addFactorWebauthnPasskeyLabelField =
    "authHosted.mfaManage.addFactor.webauthn.passkey_label_field"
  case addFactorWebauthnLabelHint = "authHosted.mfaManage.addFactor.webauthn.label_hint"
  case addFactorWebauthnCta = "authHosted.mfaManage.addFactor.webauthn.cta"
  case addFactorWebauthnPasskeyCta = "authHosted.mfaManage.addFactor.webauthn.passkey_cta"
  case addFactorWebauthnWaiting = "authHosted.mfaManage.addFactor.webauthn.waiting"
  case addFactorWebauthnPasskeyWaiting = "authHosted.mfaManage.addFactor.webauthn.passkey_waiting"
  case addFactorWebauthnCeremonyFailed = "authHosted.mfaManage.addFactor.webauthn.ceremony_failed"
  case addFactorWebauthnPasskeyCeremonyFailed =
    "authHosted.mfaManage.addFactor.webauthn.passkey_ceremony_failed"
  case addFactorWebauthnDeviceUnsupported =
    "authHosted.mfaManage.addFactor.webauthn.device_unsupported"
  case addFactorWebauthnPasskeyDeviceUnsupported =
    "authHosted.mfaManage.addFactor.webauthn.passkey_device_unsupported"
  case addFactorWebauthnUseAuthenticator =
    "authHosted.mfaManage.addFactor.webauthn.use_authenticator"

  // MARK: Confirming

  case confirmSignOutEverywhereTitle = "authHosted.mfaManage.confirm.sign_out_everywhere.title"
  case confirmSignOutEverywhereBody = "authHosted.mfaManage.confirm.sign_out_everywhere.body"
  case confirmSignOutEverywhereSubmit = "authHosted.mfaManage.confirm.sign_out_everywhere.submit"
  case confirmSignOutEverywhereIncludeThisDevice =
    "authHosted.mfaManage.confirm.sign_out_everywhere.include_this_device"
  case confirmRevokeAllDevicesTitle = "authHosted.mfaManage.confirm.revoke_all_devices.title"
  case confirmRevokeAllDevicesBody = "authHosted.mfaManage.confirm.revoke_all_devices.body"
  case confirmRevokeAllDevicesSubmit = "authHosted.mfaManage.confirm.revoke_all_devices.submit"

  // MARK: The new address and its code

  case formEmailChangeHeading = "authHosted.formEmailChange.heading"
  case formEmailChangeSubtitle = "authHosted.formEmailChange.subtitle"
  case formEmailChangeSend = "authHosted.formEmailChange.send"
  case formEmailChangeCodeBody = "authHosted.formEmailChange.codeBody"
  case formEmailChangeCodeLabel = "authHosted.formEmailChange.codeLabel"
  case formEmailChangeConfirm = "authHosted.formEmailChange.confirm"
  case formEmailChangeCodeInvalid = "authHosted.formEmailChange.codeInvalid"
}

extension Words {
  /// The account form's text for `key`, or the key itself when there is none.
  func get(_ key: AccountWordingKey, _ vars: WordVars = [:]) -> String {
    get(raw: key.rawValue, vars)
  }
}
