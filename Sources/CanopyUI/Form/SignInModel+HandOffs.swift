import AuthenticationServices
import Canopy
import Foundation

#if canImport(UIKit)
  import UIKit
#endif

/// The actions that hand the person to the system: the passkey prompt and the passkey offer from
/// the email field, a social provider's or an organization's sign-in in the browser sheet, and
/// the authenticator app.
extension SignInModel {
  /// The window the system's sheets and prompts are presented over: the form's own, once the
  /// view found it; else the client's (the app's key window).
  var anchor: PresentationAnchor? {
    guard let window else {
      return nil
    }

    return { window }
  }

  /// Opens `url` in the app that handles it, saying whether one did.
  static func openInApp(_ url: URL) async -> Bool {
    #if canImport(UIKit) && !os(watchOS)
      return await UIApplication.shared.open(url)
    #else
      return false
    #endif
  }

  /// What a debug build says when the Environment offers single sign-on or a social provider
  /// and the app gave no return address.
  static let missingReturnURLMessage =
    "The Environment offers single sign-on or social sign-in, but CanopySignInOptions.returnURL"
    + " is nil, so those buttons are left out. Set returnURL to one of the Environment's SSO"
    + " return URLs."

  /// Says so once when the Environment offers single sign-on or a social provider and the app
  /// gave no return address.
  func checkReturnURL(_ config: DirectAuthConfig) {
    guard options.returnURL == nil, config.ssoLoginEnabled || !config.socialProviders.isEmpty
    else {
      return
    }

    missingReturnURL(Self.missingReturnURLMessage)
  }

  // MARK: - Passkeys

  /// Sign in with a passkey from the system's prompt, as the web form's passkey button.
  func signInWithPasskey() async {
    guard case .login = state?.page else {
      return
    }

    await act(.signInWithPasskey) {
      guard let flow else {
        return
      }

      do {
        let step = try await calls.signInWithPasskey(
          organization: options.organization, anchor: anchor)

        if let next = afterStep(step, email: nil, fromSignUp: false) {
          try await apply(next)
        }
      } catch is CancellationError {
        return
      } catch {
        withdrawPasskeysIfUnavailable(error)
        go(flow.passkeyRefused(error))
      }
    }
  }

  /// A passkey the Environment no longer answers on this app (`auth.native_passkeys_unavailable`,
  /// the Environment changed while a prompt was open): the form offers none for as long as it
  /// is shown. Whether `error` was that refusal.
  @discardableResult
  func withdrawPasskeysIfUnavailable(_ error: any Error) -> Bool {
    guard (error as? CanopyError)?.code == Self.passkeysUnavailable else {
      return false
    }

    platform = FormPlatform(passkeys: false, webAuthn: false)
    stopPasskeyAutoFill()

    return true
  }

  /// The refusal for a passkey this app may no longer use.
  static let passkeysUnavailable = "auth.native_passkeys_unavailable"

  /// The second factor after `auth.native_passkeys_unavailable`: the key is no longer offered;
  /// another factor is shown with the refusal, or only the way back when none is left.
  func challengeKeyWithdrawn(_ error: any Error, from page: MfaChallengePage) {
    guard let flow else {
      return
    }

    var shown = page

    shown.factors.removeAll { $0 == .webauthn }
    shown.webauthnFailed = false

    if let other = shown.factors.first {
      shown.active = other
    } else {
      shown.ended = true
    }

    go(SignInState(.mfaChallenge(shown), alert: flow.refusal(error)))
  }

  /// The setup after `auth.native_passkeys_unavailable`: the key is no longer offered and the
  /// authenticator app is shown, when the Environment offers it, with the refusal.
  func enrollKeyWithdrawn(_ error: any Error, from page: MfaEnrollPage) {
    guard let flow else {
      return
    }

    var shown = page

    shown.webauthnFailed = false

    if shown.factors.contains(.totp) {
      shown.active = .totp
    }

    go(SignInState(.mfaEnroll(shown), alert: flow.refusal(error)))
  }

  /// Whether the screen shown offers the person's passkeys from its email field, as the web
  /// form's `#offerAutofill` decides: the device can, the sign-in screen shows the passkey button
  /// and a field that takes the address, no request is out, and the form signed nobody in.
  var screenOffersPasskeyAutoFill: Bool {
    guard platform.passkeyAutoFill, phase == .ready, !busy, !signedInHere, let state, let content,
      case .login = state.page
    else {
      return false
    }

    return Self.hasPasskeyButton(content.blocks) && Self.hasAddressField(content.blocks)
  }

  /// Offer the person's passkeys from the email field's keyboard where the screen shown does, for
  /// someone signed out: one offer at a time, kept while the screen offers it. A passkey picked
  /// signs in as the button does. The offer ends when the screen stops offering it, another
  /// request starts, or the form goes away.
  func offerPasskeyAutoFill() {
    guard screenOffersPasskeyAutoFill else {
      stopPasskeyAutoFill()

      return
    }

    guard !following.offeringAutoFill else {
      return
    }

    let offer = autoFillOffer

    Task { [weak self] in
      guard let self, await self.calls.getSnapshot().status == .signedOut,
        offer == self.autoFillOffer, self.screenOffersPasskeyAutoFill,
        !self.following.offeringAutoFill
      else {
        return
      }

      self.startPasskeyAutoFill()
    }
  }

  /// End the passkey offer from the email field, if one waits.
  func stopPasskeyAutoFill() {
    autoFillOffer += 1
    following.replaceAutoFill(nil)
  }

  private func startPasskeyAutoFill() {
    let calls = calls
    let organization = options.organization
    let anchor = anchor

    autoFillOffer += 1

    let offer = autoFillOffer

    following.replaceAutoFill(
      Task { [weak self] in
        do {
          let step = try await calls.signInWithPasskeyFromAutoFill(
            organization: organization, anchor: anchor)

          await self?.passkeyPicked(step, offer: offer)
        } catch {
          await self?.passkeyOfferEnded(error, offer: offer)
        }
      })
  }

  /// Whether `offer` is the offer that waits; it ends with its answer.
  private func ending(_ offer: Int) -> Bool {
    guard offer == autoFillOffer else {
      return false
    }

    following.replaceAutoFill(nil)

    return true
  }

  /// A passkey picked from the email field signed in: answered as any sign-in is. With another
  /// request out, which will draw the screen, only a finished sign-in is told.
  private func passkeyPicked(_ step: SignInStep, offer: Int) async {
    guard ending(offer), let next = afterStep(step, email: nil, fromSignUp: false) else {
      return
    }

    if busy {
      if case .reportSignedIn(let signedIn) = next.effect {
        signedInHere = true
        onOutcome(
          .signedIn(
            identity: signedIn.identity, mfaEnrollmentPending: signedIn.mfaEnrollmentPending))
      }

      return
    }

    await act(.signInWithPasskey) {
      try await apply(next)
    }
  }

  /// The offer ended without a sign-in. Cancelled, or ended by the system (no passkey picked,
  /// or none can be offered), it says nothing, as the web form lets it pass; a refused sign-in
  /// with the passkey picked is answered as the button's is.
  private func passkeyOfferEnded(_ error: any Error, offer: Int) async {
    let code = (error as? CanopyError)?.code

    guard ending(offer), !(error is CancellationError), code != "passkey_cancelled",
      code != "passkey_failed", !busy, let flow
    else {
      return
    }

    withdrawPasskeysIfUnavailable(error)
    go(flow.passkeyRefused(error))
  }

  private static func hasPasskeyButton(_ blocks: [Block]) -> Bool {
    blocks.contains { block in
      switch block {
      case .providers(let providers):
        return providers.buttons.contains { $0.action == .signInWithPasskey }
      case .button(let button):
        return button.action == .signInWithPasskey
      default:
        return false
      }
    }
  }

  private static func hasAddressField(_ blocks: [Block]) -> Bool {
    blocks.contains { block in
      if case .field(let field) = block {
        return field.role == .username && !field.readOnly
      }

      return false
    }
  }

  // MARK: - Social and single sign-on

  /// Sign in with a social provider in the browser sheet, busy while it is open. Closing the
  /// sheet comes back to the same screen with no message.
  func signInWithProvider(_ slug: String) async {
    guard case .login = state?.page, let returnURL = options.returnURL else {
      return
    }

    await act(.signInWithProvider(slug)) {
      do {
        let result = try await calls.signInWithSocial(
          provider: slug, returnURL: returnURL, organization: options.organization,
          language: language, anchor: anchor)

        try await finish(result, email: nil)
      } catch is CancellationError {
        return
      }
    }
  }

  /// Sign in through the organization's identity provider in the browser sheet.
  func signInWithSso(connectionID: String, type: SsoType, email: String) async throws {
    guard let returnURL = options.returnURL else {
      return
    }

    do {
      let result = try await calls.signInWithSso(
        connectionID: connectionID, type: type, returnURL: returnURL,
        organization: options.organization, language: language, anchor: anchor)

      try await finish(result, email: email)
    } catch is CancellationError {
      return
    }
  }

  /// Move on from what a return from the browser sheet gave: a sign-in step through the flow, a
  /// refusal in the alert. A sign-out or a link the form did not ask for changes nothing.
  private func finish(_ result: DirectSignInResult, email: String?) async throws {
    switch result {
    case .step(let step):
      if let next = afterStep(step, email: email, fromSignUp: false) {
        try await apply(next)
      }
    case .error(let error):
      throw error
    default:
      return
    }
  }

  // MARK: - The authenticator app

  /// Open the authenticator app with the factor's `otpauth://` link; when nothing opens it, the
  /// screen says so with the key to type.
  func openAuthenticator(_ url: URL) async {
    authenticatorOpened(await openURL(url))
  }
}
