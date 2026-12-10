import Canopy
import Foundation

/// "Verify it's you", adding and removing a method, the recovery codes and the confirmations,
/// each as the web account form's handler of the same screen.
extension AccountModel {
  // MARK: - Verify it's you

  /// Prove it's them on "Verify it's you" with the code typed for the factor shown.
  func proveStepUp() async {
    guard case .stepUp(let page)? = state?.page, let screens else {
      return
    }

    let factors = screens.stepUpFactors(page.purpose).filter {
      $0 != .webauthn || screens.platform.webAuthn
    }
    let factor =
      page.active.flatMap { factors.contains($0) ? $0 : nil }
      ?? factors.first { $0 != .webauthn } ?? factors.first

    guard let factor, factor != .webauthn, drawnInputsPass(.proveStepUp) else {
      return
    }

    await prove(page, factor, code: fields.code, action: .proveStepUp)
  }

  /// Prove it's them on "Verify it's you" with a passkey or security key, through the system's
  /// prompt.
  func proveWithPasskey() async {
    guard case .stepUp(let page)? = state?.page else {
      return
    }

    await prove(page, .webauthn, code: "", action: .proveWithPasskey)
  }

  /// Prove it's them with `factor`, then make the change it was in front of; a refusal stays on
  /// the screen with the factor chosen, as `#stepUpPage`'s `prove`.
  private func prove(_ page: StepUpPage, _ factor: SecondProof, code: String, action: FormAction)
    async
  {
    await act(action) {
      do {
        try await self.stepUp(factor, code: code)
      } catch {
        if SessionOver.ends(error) || error is CancellationError {
          throw error
        }

        var next = page

        next.active = factor

        if error is PasskeyFailed {
          next.webauthnFailed = true
          self.go(AccountState(.stepUp(next)))
        } else {
          next.fieldError = true
          next.webauthnFailed = false
          self.go(AccountState(.stepUp(next), alert: self.accountRefusal(error).message))
        }

        return
      }

      try await self.afterProof(page.purpose)
    }
  }

  /// Prove it's them with the password or the emailed code, for a person with no second factor,
  /// as `#firstProofPage`'s submit.
  func submitFirstProof() async {
    guard case .firstProof(let page)? = state?.page, let security = data?.security, let words,
      drawnInputsPass(.submitFirstProof)
    else {
      return
    }

    let byPassword = Self.proof(security) == .password
    let typed = fields

    await act(.submitFirstProof) {
      do {
        if byPassword {
          _ = try await self.calls.stepUpWithPassword(typed.currentPassword)
        } else {
          _ = try await self.calls.stepUpWithEmailCode(typed.code)
        }
      } catch {
        if SessionOver.ends(error) || error is CancellationError {
          throw error
        }

        let refusal =
          byPassword
          ? ChangeRefusal(
            message: FormMessage(tone: .error, text: words.get(.accountCurrentIncorrect)),
            field: .currentPassword)
          : self.accountRefusal(error)

        self.go(
          AccountState(
            .firstProof(
              FirstProofPage(purpose: page.purpose, codeSent: true, errorField: refusal.field)),
            alert: refusal.message))

        return
      }

      try await self.afterProof(page.purpose)
    }
  }

  /// What follows a proof, as `#afterProof`: the change it was in front of. A removal or new
  /// recovery codes use the proof once, done or refused.
  func afterProof(_ purpose: AccountPurpose) async throws {
    switch purpose {
    case .add:
      go(AccountState(.addMethod))
    case .addPasskey:
      go(AccountState(.addWebAuthn(passkey: true, failed: false)))
    case .remove(let id, let label, _):
      do {
        try await calls.removeMfaFactor(id: id, language: language)
      } catch {
        await calls.clearStepUp()

        throw error
      }

      try await done(.noticeMethodRemoved, name: label)
    case .regenerate:
      let batch: RecoveryCodes

      do {
        batch = try await calls.regenerateRecoveryCodes(language: language)
      } catch {
        await calls.clearStepUp()

        throw error
      }

      await calls.clearStepUp()
      go(
        AccountState(
          .codes(CodesPage(codes: batch.recoveryCodes, done: notice(.noticeCodesRegenerated)))))
    }
  }

  // MARK: - Adding a method

  /// Start setting up an authenticator app: the setup the screen shows.
  func startAuthenticatorSetup() async {
    await act(.startAuthenticatorSetup) {
      self.go(
        AccountState(
          .addTotp(TotpSetupPage(enrollment: try await self.calls.startTotpEnrollment())))
      )
    }
  }

  /// A security key or passkey chosen as the method to add.
  func openSecurityKeySetup() {
    guard !busy, !ending else {
      return
    }

    go(AccountState(.addWebAuthn(passkey: false, failed: false)))
  }

  /// Open the authenticator app with the setup's `otpauth://` link; when nothing opens it, the
  /// screen says so beside the key to copy.
  func openAuthenticator(_ url: URL) async {
    let opened = await openURL(url)

    guard case .addTotp(var page)? = state?.page, !opened else {
      return
    }

    if var current = state {
      page.appNotOpened = true
      current.page = .addTotp(page)
      redraw(current)
    }
  }

  /// Save the authenticator app with the code it shows, as `#totpPage`'s submit: a setup that
  /// expired says so, a wrong code says so under the field, and anything else keeps the screen
  /// with the refusal.
  func verifyAuthenticator() async {
    guard case .addTotp(let page)? = state?.page, let words,
      drawnInputsPass(.verifyAuthenticator)
    else {
      return
    }

    let typed = fields

    await act(.verifyAuthenticator) {
      let result: FactorEnrolled

      do {
        result = try await self.calls.verifyTotpEnrollment(
          enrollmentToken: page.enrollment.enrollmentToken, code: typed.code,
          label: typed.factorLabel, language: self.language)
      } catch let refused as CanopyError {
        var next = page

        switch refused.code {
        case "mfa.enrollment_token_invalid", "mfa.enrollment_token_mismatch":
          next.expired = true
          self.go(AccountState(.addTotp(next)))

          return
        case "mfa.totp_code_invalid":
          next.codeRejected = true
          self.go(AccountState(.addTotp(next)))

          return
        default:
          next.codeRejected = false
          self.go(AccountState(.addTotp(next)))

          throw refused
        }
      }

      let name = typed.factorLabel.trimmingCharacters(in: .whitespacesAndNewlines)

      try await self.added(
        codes: result.recoveryCodes, notice: .noticeMethodAdded,
        name: name.isEmpty ? words.get(.factorsTypeTotp) : name)
    }
  }

  /// Add a security key, or a passkey to sign in with, as `#webAuthnPage`'s button: with no name
  /// typed the name field takes focus and nothing is sent; a prompt that did not add it says so.
  func addKey(passkey: Bool) async {
    guard case .addWebAuthn(passkey, _)? = state?.page else {
      return
    }

    let name = fields.factorLabel.trimmingCharacters(in: .whitespacesAndNewlines)

    guard !name.isEmpty else {
      if !busy {
        requestFocus()
      }

      return
    }

    await act(.addKey(passkey: passkey)) {
      let result: KeyEnrolled

      do {
        result =
          passkey
          ? try await self.calls.addSignInPasskey(label: name, language: self.language)
          : try await self.calls.addSecurityKey(label: name, language: self.language)
      } catch {
        if SessionOver.ends(error) || error is CancellationError {
          throw error
        }

        self.withdrawPasskeysIfUnavailable(error)
        self.go(AccountState(.addWebAuthn(passkey: passkey, failed: true)))

        return
      }

      try await self.added(
        codes: result.recoveryCodes ?? [],
        notice: result.factor.secondFactor ? .noticeMethodAdded : .noticePasskeyAdded,
        name: result.factor.label)
    }
  }

  /// A method added, as `#added`: its recovery codes first when it was the first, else back to
  /// the security settings saying so.
  private func added(codes: [String], notice key: AccountWordingKey, name: String) async throws {
    await calls.clearStepUp()

    if !codes.isEmpty {
      go(
        AccountState(.codes(CodesPage(codes: codes, done: notice(.noticeMethodAdded, name: name)))))

      return
    }

    try await done(key, name: name)
  }

  // MARK: - The recovery codes

  /// Back to the security settings once the codes are saved, as `#codesPage`'s submit: an
  /// unticked box says so with no request.
  func continueFromCodes() async {
    guard case .codes(var page)? = state?.page else {
      return
    }

    guard fields.acknowledged else {
      guard !busy, !ending else {
        return
      }

      page.ackError = true
      go(AccountState(.codes(page)))

      return
    }

    await act(.continueFromCodes) {
      self.go(try await self.overview { _ in page.done })
    }
  }

  // MARK: - Confirming

  /// Do what the confirmation asks, as `#confirmPage`'s submit: stop trusting every device, sign
  /// out every other session, or with this device too, every session, which ends the form.
  func confirmChange() async {
    guard case .confirm(let kind)? = state?.page else {
      return
    }

    let everywhere = fields.includeThisDevice

    await act(.confirmChange) {
      if kind == .revokeAllDevices {
        try await self.calls.revokeAllTrustedDevices()
        try await self.done(.noticeDevicesRevoked)

        return
      }

      if !everywhere {
        _ = try await self.calls.revokeOtherSessions()
        try await self.done(.noticeOtherSessionsSignedOut)

        return
      }

      // The client ends this session as it ends them all; the form says so itself rather than
      // as a session that ran out.
      self.signingOut = true

      defer {
        self.signingOut = false
      }

      try await self.calls.revokeAllSessions()
      self.end(.signedOutEverywhere)
    }
  }
}
