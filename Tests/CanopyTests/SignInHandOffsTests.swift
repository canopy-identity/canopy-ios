import Foundation
import Testing

@testable import Canopy
@testable import CanopyUI

/// What the form does around the system's sheets and prompts: the passkey button and the passkey
/// offer from the email field, social and single sign-on in the browser sheet, the authenticator
/// app, and the CAPTCHA solved before a request that needs one. The sheets themselves are the
/// system's; a stand-in answers for them.
@MainActor
@Suite("Sign-in hand-offs")
struct SignInHandOffsTests {
  private final class Seen {
    var signedIn: [String] = []
    var missingReturnURL: [String] = []
    var opened: [URL] = []
  }

  private static let returnURL = URL(string: "com.example.app:/sso")

  /// An Environment offering passwords, passkeys, single sign-on and Google.
  private nonisolated static func everyWay(_ config: inout [String: Any]) {
    config["password_login_enabled"] = true
    config["passkey_login_enabled"] = true
    config["native_passkeys_available"] = true
    config["sso_login_enabled"] = true
    config["social_providers"] = [["slug": "google", "kind": "google", "display_name": "Google"]]
  }

  private static let identity = DirectIdentity(
    id: "1", email: "ada@example.test", firstName: "", lastName: "")

  private static let signedIn = SignInStep.signedIn(
    identity: identity, mfaEnrollmentPending: nil, recoveryCodes: nil, deviceRemembered: nil)

  private func model(
    _ calls: StubCalls,
    _ seen: Seen = Seen(),
    returnURL: URL? = Self.returnURL,
    autoFill: Bool = true,
    opens: Bool = true,
    configure: @escaping (inout [String: Any]) -> Void = Self.everyWay
  ) async -> SignInModel {
    calls.configure = configure

    let model = SignInModel(
      calls: calls,
      options: CanopySignInOptions(returnURL: returnURL),
      platform: FormPlatform(passkeys: true, webAuthn: true, passkeyAutoFill: autoFill),
      deviceLanguages: ["en"],
      openURL: { url in
        seen.opened.append(url)

        return opens
      },
      missingReturnURL: { seen.missingReturnURL.append($0) },
      onOutcome: { outcome in
        if case .signedIn(let identity, _) = outcome {
          seen.signedIn.append(identity.email)
        }
      })

    await model.load()
    await model.lookupsSettled()

    return model
  }

  /// Every button on the screen shown, wherever it is drawn.
  private static func buttons(_ model: SignInModel) -> [ButtonBlock] {
    (model.content?.blocks ?? []).flatMap { block -> [ButtonBlock] in
      switch block {
      case .button(let button):
        return [button]
      case .providers(let providers):
        return providers.buttons
      case .actions(let buttons):
        return buttons
      default:
        return []
      }
    }
  }

  /// Whether the screen shown draws a button or a link for `action`.
  private static func offers(_ model: SignInModel, _ action: FormAction) -> Bool {
    let links = (model.content?.blocks ?? []).flatMap { block -> [LinkBlock] in
      if case .links(let links) = block {
        return links
      }

      return []
    }

    return buttons(model).contains { $0.action == action } || links.contains { $0.action == action }
  }

  /// Let the form's own tasks run until `done` holds, or fail after a bounded wait.
  private func settle(
    _ what: Comment, sourceLocation: SourceLocation = #_sourceLocation,
    _ done: () async -> Bool
  ) async {
    for _ in 0..<1_000 {
      if await done() {
        return
      }

      await Task.yield()
    }

    Issue.record("never settled: \(what)", sourceLocation: sourceLocation)
  }

  // MARK: - The passkey offer from the email field

  @Test("the sign-in screen with a passkey offered starts the offer from the email field")
  func autoFillStarted() async {
    let calls = StubCalls()
    let model = await model(calls)

    model.offerPasskeyAutoFill()

    await settle("offer started") { await calls.autoFill.waiting }
    #expect(await calls.autoFill.started == 1)

    // Drawing the same screen again keeps the one offer.
    model.offerPasskeyAutoFill()
    await Task.yield()
    #expect(await calls.autoFill.started == 1)
  }

  @Test("no offer from the email field where the button is not offered or someone is signed in")
  func autoFillNotOffered() async {
    let withoutAutoFill = StubCalls()
    let notOffered = await model(withoutAutoFill, autoFill: false)

    notOffered.offerPasskeyAutoFill()

    let noPasskey = StubCalls()
    let withoutPasskey = await model(noPasskey) { config in
      Self.everyWay(&config)
      config["native_passkeys_available"] = false
    }

    withoutPasskey.offerPasskeyAutoFill()

    let signedIn = StubCalls()

    signedIn.snapshot.withLock {
      $0 = SessionSnapshot(status: .signedIn, claims: nil, identity: Self.identity, error: nil)
    }

    let held = await model(signedIn)

    held.offerPasskeyAutoFill()

    for _ in 0..<50 {
      await Task.yield()
    }

    #expect(await withoutAutoFill.autoFill.started == 0)
    #expect(await noPasskey.autoFill.started == 0)
    #expect(await signedIn.autoFill.started == 0)
  }

  @Test("any other request cancels the offer before it is sent; signed in, it is not made again")
  func autoFillCancelledByAct() async {
    let calls = StubCalls(holdSignIn: true)
    let model = await model(calls)

    model.offerPasskeyAutoFill()
    await settle("offer started") { await calls.autoFill.waiting }

    calls.signInStep.withLock { $0 = Self.signedIn }
    model.fields = SignInFields(email: "ada@example.test", password: "secret")

    let signIn = Task { await model.signInWithPassword() }

    await settle("sign-in sent") { calls.counts.current.signIns == 1 }
    #expect(!model.following.offeringAutoFill)
    await settle("offer cancelled") { await calls.autoFill.cancelled == 1 }

    await calls.release()
    await signIn.value

    // Signed in here: the offer is not made again.
    model.offerPasskeyAutoFill()

    for _ in 0..<50 {
      await Task.yield()
    }

    #expect(await calls.autoFill.started == 1)
  }

  @Test("a refused request keeps the sign-in screen, which offers the passkeys again")
  func autoFillOfferedAfterRefusal() async {
    let calls = StubCalls()
    let model = await model(calls)

    model.offerPasskeyAutoFill()
    await settle("offer started") { await calls.autoFill.waiting }

    calls.signInError.withLock { $0 = StubCalls.unreachable }
    model.fields = SignInFields(email: "ada@example.test", password: "secret")
    await model.signInWithPassword()

    #expect(await calls.autoFill.cancelled == 1)
    await settle("offer made again") { await calls.autoFill.started == 2 }
  }

  @Test("leaving the sign-in screen cancels the offer")
  func autoFillCancelledByScreenChange() async {
    let calls = StubCalls()
    let model = await model(calls)

    model.offerPasskeyAutoFill()
    await settle("offer started") { await calls.autoFill.waiting }

    model.open(.signUp)

    await settle("offer cancelled") { await calls.autoFill.cancelled == 1 }
    #expect(model.state?.screen == .register)
  }

  @Test("a passkey picked from the email field signs in as the button does")
  func autoFillRouted() async {
    let calls = StubCalls()
    let seen = Seen()
    let model = await model(calls, seen)

    model.offerPasskeyAutoFill()
    await settle("offer started") { await calls.autoFill.waiting }

    await calls.autoFill.answer(.success(Self.signedIn))

    await settle("signed in") { model.state?.screen == .signedIn }
    #expect(seen.signedIn == ["ada@example.test"])
  }

  @Test("an offer the system ends says nothing; a refused passkey says what the button says")
  func autoFillEnded() async throws {
    let calls = StubCalls()
    let model = await model(calls)
    let before = model.state

    model.offerPasskeyAutoFill()
    await settle("offer started") { await calls.autoFill.waiting }
    await calls.autoFill.answer(.failure(StubCalls.refusal("passkey_cancelled")))

    for _ in 0..<50 {
      await Task.yield()
    }

    #expect(model.state == before)
    #expect(!model.following.offeringAutoFill)

    model.offerPasskeyAutoFill()
    await settle("offer made again") {
      let started = await calls.autoFill.started

      let waiting = await calls.autoFill.waiting

      return started == 2 && waiting
    }
    await calls.autoFill.answer(.failure(StubCalls.refusal("auth.invalid_credentials")))

    let words = try #require(model.words)

    await settle("refused") { model.state?.alert != nil }
    #expect(
      model.state?.alert == FormMessage(tone: .error, text: words.get(.refusalsPasskeyFailed)))
  }

  // MARK: - The passkey button

  @Test("a cancelled or refused passkey shows the hosted page's passkey sentence")
  func passkeyButtonRefused() async throws {
    let calls = StubCalls()
    let model = await model(calls, autoFill: false)
    let words = try #require(model.words)

    for code in ["passkey_cancelled", "auth.invalid_credentials"] {
      calls.sheetError.withLock { $0 = StubCalls.refusal(code) }
      await model.signInWithPasskey()

      #expect(
        model.state?.alert == FormMessage(tone: .error, text: words.get(.refusalsPasskeyFailed)))
    }

    calls.sheetError.withLock { $0 = nil }
    await model.signInWithPasskey()

    #expect(model.state?.screen == .signedIn)
  }

  @Test("a passkey this app may not use says so, and the form offers passkeys no more")
  func passkeysUnavailable() async throws {
    let calls = StubCalls()
    let model = await model(calls, autoFill: false)
    let refusal = StubCalls.refusal("auth.native_passkeys_unavailable", status: 403)

    #expect(Self.offers(model, .signInWithPasskey))

    calls.sheetError.withLock { $0 = refusal }
    await model.signInWithPasskey()

    let words = try #require(model.words)

    #expect(model.state?.alert == words.refusal(refusal))
    #expect(!Self.offers(model, .signInWithPasskey))
    #expect(model.platform == FormPlatform(passkeys: false, webAuthn: false))
  }

  @Test("a key this app may not use leaves the key factor for the next one")
  func keyUnavailableOnChallenge() async throws {
    let calls = StubCalls()
    let model = await model(calls, autoFill: false)
    let refusal = StubCalls.refusal("auth.native_passkeys_unavailable", status: 403)

    calls.signInStep.withLock {
      $0 = .mfaRequired(
        challengeToken: "t", factors: ["webauthn", "totp"], expiresAt: "",
        identity: Self.identity)
    }
    model.fields = SignInFields(email: "ada@example.test", password: "secret")
    await model.signInWithPassword()
    model.chooseFactor(.webauthn)

    calls.stepError.withLock { $0 = refusal }
    await model.verifyMfaWebAuthn()

    guard case .mfaChallenge(let page)? = model.state?.page else {
      Issue.record("expected the challenge, got \(String(describing: model.state))")

      return
    }

    #expect(page.factors == [.totp])
    #expect(page.active == .totp)
    #expect(!page.ended)
    #expect(model.state?.alert == model.words?.refusal(refusal))
  }

  // MARK: - Social and single sign-on

  @Test("closing the browser sheet comes back to the same screen with no message")
  func socialCancelled() async {
    let calls = StubCalls()
    let model = await model(calls, autoFill: false)
    let before = model.state

    calls.sheetError.withLock { $0 = CancellationError() }
    await model.signInWithProvider("google")

    #expect(model.state == before)
    #expect(!model.busy)
    #expect(calls.made.current == ["social google com.example.app:/sso"])
  }

  @Test("each answer from the browser sheet goes through the flow")
  func socialAnswers() async throws {
    let calls = StubCalls()
    let seen = Seen()
    let model = await model(calls, seen, autoFill: false)
    let refusal = StubCalls.refusal("state_mismatch")

    calls.sheetResult.withLock { $0 = .error(refusal) }
    await model.signInWithProvider("google")
    #expect(model.state?.alert == model.words?.refusal(refusal))

    let before = model.state

    calls.sheetResult.withLock { $0 = .signedOut }
    await model.signInWithProvider("google")
    #expect(model.state?.page == before?.page)

    calls.sheetResult.withLock {
      $0 = .step(
        .mfaRequired(
          challengeToken: "t", factors: ["totp"], expiresAt: "", identity: Self.identity))
    }
    await model.signInWithProvider("google")
    #expect(model.state?.screen == .mfaChallenge)

    model.open(.signIn)
    calls.sheetResult.withLock { $0 = .step(Self.signedIn) }
    await model.signInWithProvider("google")
    #expect(model.state?.screen == .signedIn)
    #expect(seen.signedIn == ["ada@example.test"])
  }

  @Test("a work email with a connection signs in through it in the browser sheet")
  func ssoHandOff() async throws {
    let calls = StubCalls()
    let model = await model(calls, autoFill: false)

    calls.routes.withLock {
      $0["ada@acme.test"] = try? FormFixtures.route([
        "sso_available": true, "connection_id": "conn_1", "type": "oidc",
      ])
    }
    model.showLogin(.sso)
    model.fields.email = "ada@acme.test"

    let before = model.state

    calls.sheetError.withLock { $0 = CancellationError() }
    await model.continueWithSso()

    #expect(model.state == before)
    #expect(calls.made.current == ["sso conn_1 com.example.app:/sso"])

    calls.sheetError.withLock { $0 = nil }
    calls.sheetResult.withLock { $0 = .step(Self.signedIn) }
    await model.continueWithSso()

    #expect(model.state?.screen == .signedIn)
  }

  @Test("a connection of a kind the client cannot open shows the generic sentence")
  func ssoUnknownType() async throws {
    let calls = StubCalls()
    let model = await model(calls, autoFill: false)

    calls.routes.withLock {
      $0["ada@acme.test"] = try? FormFixtures.route([
        "sso_available": true, "connection_id": "conn_1", "type": "ws-federation",
      ])
    }
    model.showLogin(.sso)
    model.fields.email = "ada@acme.test"
    await model.continueWithSso()

    let words = try #require(model.words)

    #expect(model.state?.alert == FormMessage(tone: .error, text: words.get(.commonGenericError)))
    #expect(model.state?.screen == .login)
    #expect(calls.made.current.isEmpty)
    #expect(!model.busy)
  }

  @Test("with no return address the social and SSO buttons are absent, and a debug build is told")
  func missingReturnURL() async {
    let calls = StubCalls()
    let seen = Seen()
    let model = await model(calls, seen, returnURL: nil, autoFill: false)

    #expect(!Self.offers(model, .signInWithProvider("google")))
    #expect(!Self.offers(model, .showLogin(.sso)))
    #expect(seen.missingReturnURL.count == 1)
    #expect(seen.missingReturnURL.first?.contains("CanopySignInOptions.returnURL") == true)

    await model.signInWithProvider("google")
    #expect(calls.made.current.isEmpty)

    let given = Seen()

    _ = await self.model(StubCalls(), given, autoFill: false)
    #expect(given.missingReturnURL.isEmpty)
  }

  // MARK: - The authenticator app

  @Test("when no app opens the authenticator link, the screen says so with the key")
  func authenticatorNotOpened() async throws {
    let url = try #require(URL(string: "otpauth://totp/Acme:ada?secret=ABC"))

    for opens in [true, false] {
      let calls = StubCalls()
      let seen = Seen()
      let model = await model(calls, seen, autoFill: false, opens: opens)

      calls.signInStep.withLock {
        $0 = .mfaEnrollmentRequired(
          enrollmentToken: "e", factors: ["totp"],
          totp: MfaEnrollmentTotp(otpauthURI: url.absoluteString, manualEntryKey: "ABC"),
          identity: Self.identity)
      }
      model.fields = SignInFields(email: "ada@example.test", password: "secret")
      await model.signInWithPassword()

      #expect(Self.offers(model, .openAuthenticator(url)))

      await model.openAuthenticator(url)

      guard case .mfaEnroll(let page)? = model.state?.page else {
        Issue.record("expected the setup, got \(String(describing: model.state))")

        return
      }

      #expect(seen.opened == [url])
      #expect(page.appNotOpened == !opens)
    }
  }

  // MARK: - CAPTCHA

  @Test("a request the Environment guards is sent with a solved CAPTCHA, the button saying so")
  func captchaSolvedFirst() async throws {
    let calls = StubCalls()
    let model = await model(calls, autoFill: false) { config in
      config["password_login_enabled"] = true
      config["email_otp_login_enabled"] = true
      config["require_captcha_login"] = true
      config["require_captcha_signup"] = true
    }
    let words = try #require(model.words)

    calls.holdCaptcha.withLock { $0 = true }
    model.fields = SignInFields(email: "ada@example.test", password: "secret")

    let signIn = Task { await model.signInWithPassword() }

    await settle("solving") { model.activity?.solvingCaptcha == true }

    let main = Self.buttons(model).first { $0.action == .signInWithPassword }

    #expect(main?.busy == true)
    #expect(main?.busyLabel == words.get(.captchaVerifying))
    #expect(calls.counts.current.signIns == 0)

    await calls.releaseCaptcha()
    await signIn.value

    #expect(calls.captchaTokens.current == ["sign_in solved"])
  }

  @Test("a request the Environment does not guard is sent with no CAPTCHA")
  func captchaNotAsked() async {
    let calls = StubCalls()
    let model = await model(calls, autoFill: false)

    model.fields = SignInFields(email: "ada@example.test", password: "secret")
    await model.signInWithPassword()

    #expect(calls.captchaTokens.current == ["sign_in -"])
  }
}
