import Canopy
import Foundation

/// Signing in, by password, emailed code and single sign-on recovery code, and resetting a
/// password by an emailed code or link: the actions of the sign-in, forgot-password and reset
/// screens.
extension SignInModel {
  // MARK: - Signing in

  /// Sign in with the address and password typed.
  func signInWithPassword() async {
    guard case .login = state?.page else {
      return
    }

    let address = fields.email
    let password = fields.password

    guard
      inputsPass(
        .signInWithPassword, [.email(.email, address), InputRule(key: .password, value: password)])
    else {
      return
    }

    await act(.signInWithPassword) {
      guard let flow else {
        return
      }

      do {
        let step = try await calls.signInWithPassword(
          email: address, password: password, captchaToken: try await captcha(signUp: false),
          organization: options.organization)

        if let next = afterStep(step, email: address, fromSignUp: false) {
          try await apply(next)
        }
      } catch {
        go(flow.loginRefused(error, email: address, view: .password))
      }
    }
  }

  /// Email a sign-in code to the address typed, or again to the address it went to.
  func requestCode() async {
    guard case .login(let page)? = state?.page else {
      return
    }

    let address = fields.email

    // Sending the code again is a form with only its button.
    guard page.otpSent || inputsPass(.requestCode, [.email(.email, address)]) else {
      return
    }

    await act(page.otpSent ? .resendCode : .requestCode) {
      guard let flow else {
        return
      }

      do {
        try await calls.requestEmailCode(
          email: address, captchaToken: try await captcha(signUp: false), language: language)

        var sent = page

        sent.otpSent = true
        go(SignInState(.login(sent)))
      } catch {
        go(flow.loginRefused(error, email: address, view: .code))
      }
    }
  }

  /// Sign in with the emailed code typed.
  func submitCode() async {
    guard case .login(let page)? = state?.page, page.otpSent else {
      return
    }

    let address = fields.email
    let code = fields.code

    guard inputsPass(.submitCode, [InputRule(key: .code, value: code)]) else {
      return
    }

    await act(.submitCode) {
      guard let flow else {
        return
      }

      do {
        let step = try await calls.signInWithEmailCode(
          email: address, code: code, organization: options.organization)

        if let next = afterStep(step, email: address, fromSignUp: false) {
          try await apply(next)
        }
      } catch {
        var next = flow.loginRefused(error, email: address, view: .code)

        if case .login(var refused) = next.page, refused.view == .code {
          refused.otpSent = true
          next.page = .login(refused)
        }

        go(next)
      }
    }
  }

  /// Ask whether the work email typed signs in through its organization: an address with one
  /// signs in through its identity provider in the browser sheet; an address with none says so
  /// beside the field.
  func continueWithSso() async {
    guard case .login(let page)? = state?.page, page.view == .sso else {
      return
    }

    let typed = fields.email

    guard inputsPass(.continueWithSso, [.email(.email, typed)]) else {
      return
    }

    await act(.continueWithSso) {
      guard let flow else {
        return
      }

      var next = page

      do {
        let route = try await calls.resolveSso(email: typed)

        if route.ssoAvailable, let connectionID = route.connectionID, let type = route.type {
          // A connection of a kind this client cannot open says what any failure the form has
          // no sentence for says.
          guard let kind = SsoType(rawValue: type) else {
            next.ssoNotFound = false
            go(SignInState(.login(next), alert: flow.refusal(nil)))

            return
          }

          try await signInWithSso(connectionID: connectionID, type: kind, email: typed)

          return
        }

        next.ssoNotFound = true
        go(SignInState(.login(next)))
      } catch {
        next.ssoNotFound = false
        go(SignInState(.login(next), alert: flow.refusal(error)))
      }
    }
  }

  /// Sign in with an organization's recovery code, while its single sign-on is down.
  func signInWithSsoRecoveryCode() async {
    guard case .login(let page)? = state?.page, page.view == .sso else {
      return
    }

    let address = fields.email
    let code = fields.code

    guard
      inputsPass(
        .signInWithSsoRecoveryCode,
        [.email(.email, address), InputRule(key: .code, value: code)])
    else {
      return
    }

    await act(.signInWithSsoRecoveryCode) {
      guard let flow else {
        return
      }

      do {
        let step = try await calls.signInWithSsoRecoveryCode(email: address, code: code)

        if let next = afterStep(step, email: address, fromSignUp: false) {
          try await apply(next)
        }
      } catch {
        var next = page

        next.ssoNotFound = false
        next.ssoRecoveryOpen = true
        go(SignInState(.login(next), alert: flow.refusal(error)))
      }
    }
  }

  // MARK: - Resetting a password

  /// Email a password reset code to the address typed.
  func requestPasswordReset() async {
    guard case .forgotPassword? = state?.page else {
      return
    }

    let address = fields.email

    guard inputsPass(.requestPasswordReset, [.email(.email, address)]) else {
      return
    }

    await act(.requestPasswordReset) {
      guard let flow else {
        return
      }

      do {
        try await calls.requestPasswordResetCode(email: address, language: language)
        go(SignInState(.resetPasswordCode(ResetPasswordCodePage(email: address))))
      } catch {
        go(SignInState(.forgotPassword, alert: flow.refusal(error)))
      }
    }
  }

  /// Email a new password reset code to the address the last one went to.
  func resendPasswordResetCode() async {
    guard case .resetPasswordCode(let page)? = state?.page, !page.updated else {
      return
    }

    await act(.resendPasswordResetCode) {
      guard let flow, let words else {
        return
      }

      do {
        try await calls.requestPasswordResetCode(email: page.email, language: language)

        let sent = words.get(.formResetCodeResent, ["email": .init(page.email)])

        go(
          SignInState(
            .resetPasswordCode(ResetPasswordCodePage(email: page.email)),
            alert: FormMessage(tone: .success, text: "\(sent) \(words.get(.deliveryTip))")))
      } catch {
        go(
          SignInState(
            .resetPasswordCode(ResetPasswordCodePage(email: page.email)),
            alert: flow.refusal(error)))
      }
    }
  }

  /// Set the new password typed twice, with the emailed code typed.
  func resetPasswordWithCode() async {
    guard case .resetPasswordCode(let page)? = state?.page, !page.updated, !busy,
      let words
    else {
      return
    }

    let typed = fields

    guard
      inputsPass(
        .resetPasswordWithCode,
        [
          InputRule(key: .code, value: typed.code),
          InputRule(key: .password, value: typed.password),
          InputRule(key: .confirmPassword, value: typed.confirmPassword),
        ])
    else {
      return
    }

    if typed.password != typed.confirmPassword {
      go(
        SignInState(
          .resetPasswordCode(
            ResetPasswordCodePage(email: page.email, errorField: .confirmPassword)),
          alert: FormMessage(tone: .error, text: words.get(.resetPasswordMismatch))))
      // Checked here, with nothing sent: only the two passwords are asked again.
      fields.forgetPasswords()

      return
    }

    // The code stands through every refusal but the one about the code.
    var codeStands = false

    await act(
      .resetPasswordWithCode, keepsCode: { codeStands },
      {
        guard let flow else {
          return
        }

        do {
          try await calls.resetPasswordWithCode(
            email: page.email, code: typed.code, password: typed.password)
          go(
            SignInState(.resetPasswordCode(ResetPasswordCodePage(email: page.email, updated: true)))
          )
        } catch {
          let code = (error as? CanopyError)?.code
          var next = ResetPasswordCodePage(email: page.email)
          var alert = flow.refusal(error)

          if code == "auth.reset_code_invalid" {
            next.errorField = .code
            alert = FormMessage(tone: .error, text: words.get(.formResetCodeInvalid))
          } else {
            codeStands = true

            if code == "auth.password_breached" {
              next.errorField = .password
            }
          }

          go(SignInState(.resetPasswordCode(next), alert: alert))
        }
      })
  }

  /// Set the new password typed twice, with the reset link the app was opened with.
  func resetPasswordWithLink() async {
    guard case .resetPassword(let page)? = state?.page, page.outcome == nil, !busy, let words
    else {
      return
    }

    let typed = fields

    guard
      inputsPass(
        .resetPasswordWithLink,
        [
          InputRule(key: .password, value: typed.password),
          InputRule(key: .confirmPassword, value: typed.confirmPassword),
        ])
    else {
      return
    }

    if typed.password != typed.confirmPassword {
      go(
        SignInState(
          .resetPassword(ResetPasswordPage(token: page.token, errorField: .confirmPassword)),
          alert: FormMessage(tone: .error, text: words.get(.resetPasswordMismatch))))
      fields.forgetPasswords()

      return
    }

    await act(.resetPasswordWithLink) {
      guard let flow else {
        return
      }

      do {
        try await calls.resetPassword(token: page.token, password: typed.password)
        go(SignInState(.resetPassword(ResetPasswordPage(token: page.token, outcome: .updated))))
      } catch {
        let code = (error as? CanopyError)?.code ?? ""

        if let refusal = SignInFlow.resetRefusals[code] {
          go(
            SignInState(
              .resetPassword(ResetPasswordPage(token: page.token, outcome: .refused(refusal)))))

          return
        }

        go(
          SignInState(
            .resetPassword(
              ResetPasswordPage(
                token: page.token,
                errorField: code == "auth.password_breached" ? .password : nil)),
            alert: flow.refusal(error)))
      }
    }
  }
}
