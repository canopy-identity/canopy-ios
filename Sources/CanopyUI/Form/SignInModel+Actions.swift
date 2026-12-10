import Foundation

extension SignInModel {
  /// Do what a control on the screen asks for. Moving to a field and copying are the screen's
  /// own; so is sharing where `ShareLink` draws the button.
  func perform(_ action: FormAction) {
    switch action {
    case .openSignIn:
      open(.signIn)
    case .openSignUp:
      open(.signUp)
    case .showLogin(let view):
      showLogin(view)
    case .showForgotPassword:
      showForgotPassword()
    case .useDifferentEmail:
      useDifferentEmail()
    case .changeEmailForCode:
      changeEmailForCode()
    case .toggleSsoRecovery:
      toggleSsoRecovery()
    case .cancel:
      cancel()
    case .chooseFactor(let factor):
      chooseFactor(factor)
    case .chooseEnrollFactor(let factor):
      chooseEnrollFactor(factor)
    case .signOutOfProfile:
      signOutOfProfile()
    case .useInvitePassword:
      useInvitePassword()
    case .signInFromInvitation:
      signInFromInvitation()
    case .share(let text):
      FormShareSheet.present(text, over: window)
    case .leftEmail:
      emailLeft()
    case .focus, .copy:
      break
    default:
      Task {
        await run(action)
      }
    }
  }

  /// The actions that send a request.
  private func run(_ action: FormAction) async {
    switch action {
    case .retryLoad:
      await retry()
    case .signInWithPassword:
      await signInWithPassword()
    case .requestCode, .resendCode:
      await requestCode()
    case .submitCode:
      await submitCode()
    case .continueWithSso:
      await continueWithSso()
    case .signInWithSsoRecoveryCode:
      await signInWithSsoRecoveryCode()
    case .submitSignUp:
      await submitSignUp()
    case .verifyEmailCode:
      await verifyEmailCode()
    case .resendVerificationCode:
      await resendVerificationCode()
    case .verifyEmailLink:
      await verifyEmailLink()
    case .resendVerificationLink:
      await resendVerificationLink()
    case .requestPasswordReset:
      await requestPasswordReset()
    case .resendPasswordResetCode:
      await resendPasswordResetCode()
    case .resetPasswordWithCode:
      await resetPasswordWithCode()
    case .resetPasswordWithLink:
      await resetPasswordWithLink()
    case .verifyMfaCode:
      await verifyMfaCode()
    case .sendMfaEmailCode, .resendMfaEmailCode:
      await sendMfaEmailCode()
    case .signInWithPasskey:
      await signInWithPasskey()
    case .signInWithProvider(let slug):
      await signInWithProvider(slug)
    case .openAuthenticator(let url):
      await openAuthenticator(url)
    case .verifyMfaWebAuthn:
      await verifyMfaWebAuthn()
    case .enrollTotp:
      await enrollTotp()
    case .enrollWebAuthn:
      await enrollWebAuthn()
    case .acknowledgeRecoveryCodes:
      await acknowledgeRecoveryCodes()
    case .completeProfile:
      await completeProfile()
    case .acceptInvitation:
      await acceptInvitation()
    case .signOutForInvitation:
      await signOutForInvitation()
    default:
      break
    }
  }
}
