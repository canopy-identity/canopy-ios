import Canopy
import Foundation

/// Signing up and verifying an address, by an emailed code or link: the actions of the sign-up,
/// verify-first and verify-email screens.
extension SignInModel {
  // MARK: - Signing up

  /// Sign up with what the sign-up screen holds: each name and answer the Environment's list
  /// asks for, and nothing it does not, since the API refuses it.
  func submitSignUp() async {
    guard case .register(let page)? = state?.page, !page.unavailable, let config else {
      return
    }

    let typed = fields
    let list = config.signupFields
    let asks = { (key: String) in list.contains { $0.key == key } }
    let answers = signupAnswers(list, typed: typed.profile)

    guard inputsPass(.submitSignUp, Self.signUpRules(list, typed)) else {
      return
    }

    await act(.submitSignUp) {
      guard let flow else {
        return
      }

      do {
        let step = try await calls.signUp(
          email: typed.email,
          password: typed.password,
          firstName: asks("first_name") ? Self.nonEmpty(typed.firstName) : nil,
          lastName: asks("last_name") ? Self.nonEmpty(typed.lastName) : nil,
          profile: answers.isEmpty ? nil : answers,
          captchaToken: try await captcha(signUp: true),
          language: language)

        if let next = afterStep(step, email: typed.email, fromSignUp: true) {
          try await apply(next)
        }
      } catch {
        let problems = (error as? CanopyError)?.signupFieldProblems ?? []

        go(
          problems.isEmpty
            ? SignInState(.register(RegisterPage()), alert: flow.refusal(error))
            : SignInState(.register(RegisterPage(problems: problems))))
      }
    }
  }

  // MARK: - Verifying an address

  /// Verify the address with the emailed code typed, then back to signing in with it filled in.
  func verifyEmailCode() async {
    guard case .verifyFirst(let page)? = state?.page else {
      return
    }

    let code = fields.code

    guard inputsPass(.verifyEmailCode, [InputRule(key: .code, value: code)]) else {
      return
    }

    await act(.verifyEmailCode) {
      guard let flow, let words else {
        return
      }

      do {
        try await calls.verifyEmailCode(email: page.email, code: code)
        fields.email = page.email
        go(
          SignInState(
            .login(LoginPage(view: flow.openingView())),
            alert: FormMessage(tone: .success, text: words.get(.verifyEmailSuccess))))
      } catch {
        let invalid = (error as? CanopyError)?.code == "auth.verification_code_invalid"

        go(
          SignInState(
            .verifyFirst(page),
            alert: invalid
              ? FormMessage(tone: .error, text: words.get(.formVerifyCodeInvalid))
              : flow.refusal(error)))
      }
    }
  }

  /// Email the address a new verification code.
  func resendVerificationCode() async {
    guard case .verifyFirst(let page)? = state?.page else {
      return
    }

    await act(.resendVerificationCode) {
      guard let flow, let words else {
        return
      }

      do {
        try await calls.resendVerificationEmail(email: page.email, language: language)

        let withLink = flow.config.authLinksBaseURL != nil
        let sent = words.get(
          withLink ? .formVerifyCodeAndLinkResent : .formVerifyCodeResent,
          ["email": .init(page.email)])

        go(
          SignInState(
            .verifyFirst(page),
            alert: FormMessage(tone: .success, text: "\(sent) \(words.get(.deliveryTip))")))
      } catch {
        go(SignInState(.verifyFirst(page), alert: flow.refusal(error)))
      }
    }
  }

  /// Verify the address with the link the app was opened with.
  func verifyEmailLink() async {
    guard case .verifyEmail(let page)? = state?.page, page.outcome == nil else {
      return
    }

    await act(.verifyEmailLink) {
      guard let flow else {
        return
      }

      var next = page

      do {
        try await calls.verifyEmail(token: page.token)
        next.outcome = .verified
        go(SignInState(.verifyEmail(next)))
      } catch {
        let code = (error as? CanopyError)?.code ?? ""
        let refusal = SignInFlow.verifyRefusals[code]

        if code == "auth.email_already_verified" || refusal != nil {
          next.outcome = refusal ?? .already
          go(SignInState(.verifyEmail(next)))

          return
        }

        go(SignInState(.verifyEmail(page), alert: flow.refusal(error)))
      }
    }
  }

  /// Email a new verification link in place of the expired or replaced one.
  func resendVerificationLink() async {
    guard case .verifyEmail(let page)? = state?.page,
      page.outcome == .expired || page.outcome == .replaced
    else {
      return
    }

    await act(.resendVerificationLink) {
      try await calls.resendVerificationLink(token: page.token, language: language)

      var next = page

      next.outcome = .resent
      go(SignInState(.verifyEmail(next)))
    }
  }
}
