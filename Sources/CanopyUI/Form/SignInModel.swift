import AuthenticationServices
import Canopy
import Combine
import Foundation

/// What the person has typed. The address is kept while the form moves between screens; every
/// other value is kept only while its screen stays up.
struct SignInFields: Equatable, Sendable {
  var email = ""
  var password = ""
  var confirmPassword = ""
  var code = ""
  var firstName = ""
  var lastName = ""
  /// The answers to the Environment's own sign-up fields, by key, as typed: text, a choice's
  /// value, a number as typed, a ticked box as `"true"`.
  var profile: [String: String] = [:]
  /// The name a second factor being set up is given.
  var factorLabel = ""
  /// "Remember this device" is ticked.
  var rememberDevice = false
  /// The recovery codes' acknowledgement is ticked.
  var acknowledged = false

  /// The values that survive the screen being drawn again after an answer: what the web form
  /// keeps (`email`, the names), not the passwords or codes it reads from the fields once.
  mutating func forgetSecrets() {
    forgetPasswords()
    code = ""
  }

  /// The passwords alone: a refusal that is not about the code leaves the code typed.
  mutating func forgetPasswords() {
    password = ""
    confirmPassword = ""
  }

  /// Everything but the address, for a new screen.
  mutating func keepOnlyEmail() {
    self = SignInFields(email: email)
  }
}

/// Why the form could not load, in the words held for its language or the built-in English.
struct LoadFailure: Equatable, Sendable {
  let error: CanopyError
  /// The sentence the form shows.
  let message: String
  /// The label of the button that loads it again.
  let retry: String
  /// The label of the Cancel control.
  let cancel: String
  /// The links and the mark under the card, from what was read before the load failed.
  var footer: FormFooter?
}

/// The form's state and every action the person can take, as the web form's class holds them:
/// one state at a time, one request at a time, and every answer routed through `SignInFlow`.
///
/// This file holds the state, loading, the screen the form opens on, moving between screens,
/// the address lookups and how an action runs. The actions are in extensions by screen family:
/// `+SignIn` (signing in and resetting a password), `+SignUp` (signing up and verifying an
/// address), `+Factors` (the second factor, recovery codes and the profile owed) and
/// `+Invitation` (accepting an invitation).
@MainActor
final class SignInModel: ObservableObject {
  /// Where loading stands.
  enum Phase: Equatable {
    case loading
    case failed(LoadFailure)
    case ready
  }

  @Published private(set) var phase: Phase = .loading
  /// The screen and what it shows, once loaded.
  @Published private(set) var state: SignInState?
  /// The request out, if any: every action is refused until it is answered.
  @Published private(set) var activity: Activity?
  @Published var fields = SignInFields() {
    didSet {
      unmarkEdited(from: oldValue)
    }
  }
  /// Counts the times the screen answered something the person did: drawn anew, or an action
  /// finished or stopped by the input checks. The screen moves focus to its target on each.
  @Published private(set) var focusRequest = 0

  @Published private(set) var config: DirectAuthConfig?
  @Published private(set) var words: Words?
  private(set) var theme: DirectAuthTheme?
  /// Who the client holds a session for, read from its snapshot when the form opens and each
  /// time an invitation screen follows the session: the invitation screen and the passkey offer
  /// from the email field read it, as the web form's do.
  @Published var signedInEmail: String?
  /// An invitation is being read again for the session held now.
  var rereading = false

  /// The options the form was made with. The organization and language are read at each call.
  var options: CanopySignInOptions

  let calls: any SignInCalls
  private var start: CanopySignInStart
  /// What this device can do; a passkey the Environment stopped answering is withdrawn.
  var platform: FormPlatform
  private let deviceLanguages: [String]
  let onOutcome: @MainActor (CanopySignInOutcome) -> Void
  /// Opens an address in the app that handles it, saying whether one did.
  let openURL: @MainActor (URL) async -> Bool
  /// Told, once, when the Environment offers single sign-on or a social provider and the app
  /// gave no return address, so the buttons are left out.
  let missingReturnURL: @MainActor (String) -> Void
  /// The window the form is drawn in, which the system's sheets and prompts are presented over.
  weak var window: ASPresentationAnchor?
  /// The form signed someone in while it has been shown: the sign-in screen drawn next offers no
  /// passkey from the email field while that session lasts.
  var signedInHere = false
  /// Counts the passkey offers from the email field started and ended, so only the latest
  /// offer's answer counts.
  var autoFillOffer = 0
  private var reportedFailure = false
  private var loaded = false
  /// Counts the address lookups, so only the latest answer counts.
  private var lookups = 0
  /// The screen drawn asks for its address to be looked up once no request is out.
  private var lookUpDue = false
  /// The address the last lookup asked about.
  private var lookedUp: String?
  private var lookupTask: Task<Void, Never>?
  /// What follows the client's session for the invitation screen, and the check after each
  /// screen drawn: both end with the form.
  let following = FollowingTasks()

  init(
    calls: any SignInCalls,
    start: CanopySignInStart = .signIn,
    options: CanopySignInOptions = CanopySignInOptions(),
    platform: FormPlatform = .current,
    deviceLanguages: [String] = Locale.preferredLanguages,
    openURL: @escaping @MainActor (URL) async -> Bool = SignInModel.openInApp,
    missingReturnURL: @escaping @MainActor (String) -> Void = { _ in },
    onOutcome: @escaping @MainActor (CanopySignInOutcome) -> Void = { _ in }
  ) {
    self.calls = calls
    self.start = start
    self.options = options
    self.platform = platform
    self.deviceLanguages = deviceLanguages
    self.openURL = openURL
    self.missingReturnURL = missingReturnURL
    self.onOutcome = onOutcome
  }

  deinit {
    following.cancelAll()
  }

  /// A request is out.
  var busy: Bool {
    activity != nil
  }

  /// The rules over what was loaded, or `nil` before the form has loaded.
  var flow: SignInFlow? {
    guard let config, let words else {
      return nil
    }

    return SignInFlow(
      config: config, words: words, platform: platform, hasReturnURL: options.returnURL != nil)
  }

  /// The describers over what was loaded and typed.
  var screens: Screens? {
    flow.map {
      Screens(
        flow: $0, fields: fields, activity: activity, showsCancel: options.showsCancel,
        signedInEmail: signedInEmail)
    }
  }

  /// What the form draws now: nothing while it loads, the failure and Try again when the first
  /// load failed, else the screen.
  var content: ScreenContent? {
    switch phase {
    case .loading:
      return nil
    case .failed(let failure):
      return failure.content(showsCancel: options.showsCancel)
    case .ready:
      return state.flatMap { screens?.describe($0) }
    }
  }

  // MARK: - Loading

  /// Open the form at `start`: load it the first time, and afterwards start over there.
  func begin(at start: CanopySignInStart) async {
    self.start = start

    guard loaded, let flow else {
      await load()

      return
    }

    fields = SignInFields()
    signedInEmail = await heldEmail()

    do {
      go(try await arrival(start, flow: flow))
    } catch is CancellationError {
      return
    } catch {
      fail(error)
    }
  }

  /// Read the configuration, then the words and the look together, and open the form where it
  /// starts. A first load that fails shows the failure, reported to the app once.
  func load() async {
    phase = .loading

    do {
      let config = try await calls.getConfig()
      let language = chooseLanguage(
        requested: options.language, offered: config.languages,
        defaultLanguage: config.defaultLanguage, device: deviceLanguages)

      async let text = calls.getText(language: language, form: nil)
      async let theme = calls.getTheme()

      let read = try await (text, theme)

      self.config = config
      self.words = Words(read.0)
      self.theme = read.1
      loaded = true
      checkReturnURL(config)

      guard let flow else {
        return
      }

      signedInEmail = await heldEmail()

      let opening = try await arrival(start, flow: flow)

      phase = .ready
      go(opening)
    } catch is CancellationError {
      return
    } catch {
      fail(error)
    }
  }

  /// Load again after a failed load.
  func retry() async {
    guard case .failed = phase else {
      return
    }

    await load()
  }

  /// Show the words in `requested` when the Environment offers it, else in the device's first
  /// language it offers, else in its default, keeping the screen where it is. A text that cannot
  /// be read leaves the words shown, as the web form's `setLanguage` does.
  func changeLanguage(to requested: String?) async {
    options.language = requested

    guard loaded, let config, let words else {
      return
    }

    let chosen = chooseLanguage(
      requested: requested, offered: config.languages, defaultLanguage: config.defaultLanguage,
      device: deviceLanguages)

    guard chosen != words.text.language,
      let text = try? await calls.getText(language: chosen, form: nil)
    else {
      return
    }

    self.words = Words(text)
  }

  private func fail(_ error: any Error) {
    let failure =
      error as? CanopyError
      ?? .refused(
        code: "server_error", description: String(describing: error), status: nil,
        retryAfterSeconds: nil, details: nil)

    phase = .failed(
      LoadFailure(
        error: failure,
        message: words?.get(.commonGenericError) ?? FallbackWords.message,
        retry: words?.get(.captchaReload) ?? FallbackWords.retry,
        cancel: words?.get(.commonCancel) ?? FallbackWords.cancel,
        footer: FormFooter(branding: config?.branding, words: words)
      ))

    if !reportedFailure {
      reportedFailure = true
      onOutcome(.failed(failure))
    }
  }

  /// Who the client holds a session for, from its snapshot: no request is made.
  func heldEmail() async -> String? {
    let snapshot = await calls.getSnapshot()

    return snapshot.status == .signedIn ? snapshot.identity?.email : nil
  }

  /// The screen the form opens on, as the web form's `#arrival`: an emailed link the app was
  /// opened with, asked about first so a spent or refused one says so before anyone presses
  /// anything, or the opening screen. A link's page with no token is a link nobody issued,
  /// answered as an invalid one. An invitation link is read, with the session held now.
  private func arrival(_ start: CanopySignInStart, flow: SignInFlow) async throws -> SignInState {
    guard case .link(let url) = start else {
      return flow.opening(start)
    }

    let token =
      URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?
      .first { $0.name == "token" }?.value ?? ""

    switch url.lastPathComponent {
    case "verify-email":
      return token.isEmpty
        ? SignInState(.verifyEmail(VerifyEmailPage(token: "", outcome: .invalid)))
        : try await verifyLinkArrival(token, flow: flow)
    case "reset-password":
      return token.isEmpty
        ? SignInState(.resetPassword(ResetPasswordPage(token: "", outcome: .refused(.invalid))))
        : try await resetLinkArrival(token, flow: flow)
    case "accept-invite":
      return token.isEmpty
        ? SignInState(.acceptInvite(AcceptInvitePage(token: "", refusal: .invalid)))
        : try await readInvitation(token)
    default:
      return flow.opening(.signIn)
    }
  }

  /// A verification link, asked about without spending it.
  private func verifyLinkArrival(_ token: String, flow: SignInFlow) async throws -> SignInState {
    do {
      let found = try await calls.checkEmailVerificationLink(token: token)
      let outcome: VerifyEmailPage.Outcome? =
        switch found.state {
        case .valid:
          nil
        case .verified:
          .already
        case .expired:
          .expired
        case .replaced:
          .replaced
        default:
          .invalid
        }

      return SignInState(.verifyEmail(VerifyEmailPage(token: token, outcome: outcome)))
    } catch let refused as CanopyError where refused.code != nil {
      return SignInState(.verifyEmail(VerifyEmailPage(token: token)), alert: flow.refusal(refused))
    }
  }

  /// A reset link, asked about without spending it.
  private func resetLinkArrival(_ token: String, flow: SignInFlow) async throws -> SignInState {
    do {
      let found = try await calls.checkPasswordResetLink(token: token)
      let outcome: ResetPasswordPage.Outcome? =
        switch found.state {
        case .valid:
          nil
        case .expired:
          .refused(.expired)
        case .used:
          .refused(.used)
        case .replaced:
          .refused(.replaced)
        default:
          .refused(.invalid)
        }

      return SignInState(.resetPassword(ResetPasswordPage(token: token, outcome: outcome)))
    } catch let refused as CanopyError where refused.code != nil {
      return SignInState(
        .resetPassword(ResetPasswordPage(token: token)), alert: flow.refusal(refused))
    }
  }

  // MARK: - Moving between screens

  /// The opening screen for signing in or signing up.
  func open(_ start: CanopySignInStart) {
    guard !busy, let flow else {
      return
    }

    go(flow.opening(start == .signUp ? .signUp : .signIn))
  }

  /// Another way in on the sign-in screen.
  func showLogin(_ view: LoginView) {
    guard !busy else {
      return
    }

    go(SignInState(.login(LoginPage(view: view))))
  }

  /// Every way in again, without the address, for someone with another one.
  func useDifferentEmail() {
    guard !busy, let flow else {
      return
    }

    fields.email = ""
    go(flow.opening(.signIn))
  }

  /// Back to asking for the code, for another address.
  func changeEmailForCode() {
    guard !busy, case .login(let page)? = state?.page else {
      return
    }

    go(SignInState(.login(LoginPage(view: .code, signupView: page.signupView))))
  }

  /// The screen that asks where to send a password reset code.
  func showForgotPassword() {
    guard !busy else {
      return
    }

    go(SignInState(.forgotPassword))
  }

  /// Open or close "Can't use single sign-on?".
  func toggleSsoRecovery() {
    guard !busy, let state, case .login(var page) = state.page, page.view == .sso else {
      return
    }

    page.ssoRecoveryOpen.toggle()
    go(SignInState(.login(page), alert: state.alert), redrawn: false)
  }

  /// The person pressed Cancel.
  func cancel() {
    onOutcome(.cancelled)
  }

  /// Show `next`. A new screen keeps only the address typed; a sign-in screen drawn anew with an
  /// address in a field that takes one looks it up, as the hosted script does on each draw.
  func go(_ next: SignInState, redrawn: Bool = true) {
    let previous = state

    if let previous, previous.screen != next.screen {
      fields.keepOnlyEmail()
    }

    // The name a factor is set up under starts as the method's own, as the web form fills it.
    if case .mfaEnroll(let page) = next.page, previous?.screen != next.screen {
      fields.factorLabel = defaultFactorLabel(page.active)
    }

    // The address an invitation screen shows, read-only, is the invitation's own, on every draw:
    // a screen kept only the address typed before it, and a re-read may be another invitation.
    if case .acceptInvite(let page) = next.page, let invite = page.invite {
      fields.email = invite.email
    }

    // A new person's names start as the invitation names them, on opening its screen.
    if case .acceptInvite(let page) = next.page, let invite = page.invite,
      invite.intent == .activate, Self.inviteToken(previous) != page.token
    {
      fields.firstName = invite.firstName
      fields.lastName = invite.lastName
    }

    state = next

    if previous?.screen != next.screen {
      options.onScreenChange?(next.screen)
    }

    if redrawn {
      focusRequest += 1
      lookUpDue = Self.takesEmail(next)
      startDueLookup()
    }

    offerPasskeyAutoFill()

    if case .acceptInvite = next.page {
      checkSessionAfterDraw()
    }
  }

  // MARK: - The ways an address's organization allows

  /// Ask which ways in the typed address's organization allows, and hide the others, as the
  /// web form's `#lookUp`. Only the latest answer counts, and none once the screen has moved on
  /// or a request is out. A lookup that fails changes nothing, as the hosted script lets it
  /// pass.
  func lookUp() async {
    guard phase == .ready, let asked = state, Self.takesEmail(asked) else {
      return
    }

    let email = fields.email.trimmingCharacters(in: .whitespacesAndNewlines)

    guard !email.isEmpty else {
      return
    }

    lookups += 1
    lookedUp = email

    let mine = lookups

    guard let route = try? await calls.resolveSso(email: email),
      mine == lookups, state == asked, !busy,
      let outcome = screens?.applyAllowedMethods(route, email: email, on: asked)
    else {
      return
    }

    if let kept = outcome.email {
      fields.email = kept
    }

    go(outcome.state, redrawn: outcome.redrawn)
  }

  /// The reader left the email field: look the address up again if it is not the one last asked
  /// about, as the web form does on the field's `change`. Not while a request is out: the lookup
  /// waits for it, as one a screen asks for does.
  func emailLeft() {
    guard let shown = state, Self.takesEmail(shown) else {
      return
    }

    let email = fields.email.trimmingCharacters(in: .whitespacesAndNewlines)

    guard !email.isEmpty, email != lookedUp else {
      return
    }

    lookUpDue = true
    startDueLookup()
  }

  /// Wait for the lookup the form started on its own, if one is out.
  func lookupsSettled() async {
    while let task = lookupTask {
      lookupTask = nil
      await task.value
    }
  }

  private func startDueLookup() {
    guard lookUpDue, !busy, phase == .ready else {
      return
    }

    lookUpDue = false
    lookupTask = Task { [weak self] in
      await self?.lookUp()
    }
  }

  /// Whether `state` has a field that takes the address and is looked up: the password form's,
  /// or the one that asks for a code.
  private static func takesEmail(_ state: SignInState) -> Bool {
    guard case .login(let page) = state.page else {
      return false
    }

    return page.view == .password || (page.view == .code && !page.otpSent)
  }

  // MARK: - Running an action

  /// Run what `action` asks for, once: a second press while a request is out does nothing, and
  /// any error the task does not handle keeps the screen and shows the refusal in its alert.
  /// Afterwards the passwords and the code typed are forgotten, the code only when `keepsCode`
  /// says, once the task has run, that it does not stand.
  func act(
    _ action: FormAction, keepsCode: () -> Bool = { false }, _ task: () async throws -> Void
  ) async {
    guard !busy, phase == .ready, let flow else {
      return
    }

    activity = Activity(action: action)
    // Any other request cancels the passkey offer from the email field, as leaving the hosted
    // page does.
    stopPasskeyAutoFill()

    do {
      try await task()
    } catch {
      if var kept = state {
        kept.alert = flow.refusal(error)
        state = kept
      }
    }

    if keepsCode() {
      fields.forgetPasswords()
    } else {
      fields.forgetSecrets()
    }

    activity = nil
    focusRequest += 1
    startDueLookup()
    offerPasskeyAutoFill()
  }

  /// A mark the input checks left on a field goes as soon as that field is edited, as the
  /// browser's own message goes when the person types; an error the API gave stays until the
  /// form is sent again, as on the web.
  private func unmarkEdited(from old: SignInFields) {
    guard var current = state, !current.invalid.isEmpty else {
      return
    }

    let kept = current.invalid.filter { mark in
      old[text: mark.key] == fields[text: mark.key]
        && old[check: mark.key] == fields[check: mark.key]
    }

    if kept != current.invalid {
      current.invalid = kept
      state = current
    }
  }

  /// Whether the inputs of `action`'s form pass the browser's own checks, which the web form
  /// leans on: a required input filled in, an email field holding an address. When one does
  /// not, nothing is sent, the screen marks each failing input and focuses the first.
  func inputsPass(_ action: FormAction, _ rules: [InputRule]) -> Bool {
    guard !busy, phase == .ready, var current = state else {
      return false
    }

    let invalid = InputRule.check(rules, for: action)

    if current.invalid != invalid {
      current.invalid = invalid
      state = current
    }

    if !invalid.isEmpty {
      focusRequest += 1
    }

    return invalid.isEmpty
  }

  /// The sign-up form's inputs in the Environment's order: the address and the password, each
  /// name and each answer the person sees, required where the field is.
  static func signUpRules(_ list: [SignupField], _ typed: SignInFields) -> [InputRule] {
    list.compactMap { asked in
      switch asked.key {
      case "email":
        return .email(.email, typed.email)
      case "password":
        return InputRule(key: .password, value: typed.password)
      case "first_name" where asked.type == .builtIn:
        return InputRule(key: .firstName, value: typed.firstName, required: asked.required)
      case "last_name" where asked.type == .builtIn:
        return InputRule(key: .lastName, value: typed.lastName, required: asked.required)
      default:
        guard asked.type != .builtIn, asked.personCanSee == true else {
          return nil
        }

        let value = typed.profile[asked.key] ?? ""

        return InputRule(
          key: .profile(asked.key),
          value: asked.type == .checkbox ? (value == "true" ? value : "") : value,
          required: asked.required)
      }
    }
  }

  /// Move on from a sign-in step, doing what it asks on the way.
  func apply(_ step: FlowStep) async throws {
    switch step.effect {
    case .none:
      go(step.state)
    case .resendVerification(let email):
      try await calls.resendVerificationEmail(email: email, language: words?.text.language)
      go(step.state)
    case .reportSignedIn(let signedIn):
      fields = SignInFields()
      signedInHere = true
      go(step.state)
      onOutcome(
        .signedIn(
          identity: signedIn.identity, mfaEnrollmentPending: signedIn.mfaEnrollmentPending))
    }
  }

  func afterStep(_ step: SignInStep, email: String?, fromSignUp: Bool) -> FlowStep? {
    flow?.afterStep(
      step, email: email, fromSignUp: fromSignUp, verifyShown: SignInFlow.verifyShown(state))
  }

  /// A CAPTCHA answer when the Environment requires one for `signUp` or signing in; the busy
  /// button says it is verifying while it is solved.
  func captcha(signUp: Bool) async throws -> String? {
    guard let config else {
      return nil
    }

    guard signUp ? config.requireCaptchaSignup : config.requireCaptchaLogin else {
      return nil
    }

    activity?.solvingCaptcha = true

    defer {
      activity?.solvingCaptcha = false
    }

    return try await calls.solveCaptcha()
  }

  var language: String? {
    words?.text.language
  }

  static func nonEmpty(_ value: String) -> String? {
    let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)

    return trimmed.isEmpty ? nil : trimmed
  }
}
