import AuthenticationServices
import Canopy
import Combine
import Foundation

/// The account form's state and every action the person can take, as the web account form's
/// class holds them: one state at a time, one request at a time, and the session followed so the
/// form says when it ended.
@MainActor
final class AccountModel: ObservableObject {
  /// Where loading stands.
  enum Phase: Equatable {
    case loading
    case failed(LoadFailure)
    case ready
  }

  /// The code a save refused for its fields carries.
  static let fieldsInvalid = "auth.signup_fields_invalid"

  @Published private(set) var phase: Phase = .loading
  /// The screen and what it shows, once loaded.
  @Published private(set) var state: AccountState?
  /// The request out, if any: every action is refused until it is answered.
  @Published private(set) var activity: Activity?
  @Published var fields = FormFields() {
    didSet {
      fieldsEdited(from: oldValue)
    }
  }
  /// Counts the times the screen answered something the person did: focus moves on each.
  @Published private(set) var focusRequest = 0

  @Published private(set) var config: DirectAuthConfig?
  @Published private(set) var words: Words?
  private(set) var theme: DirectAuthTheme?

  /// The options the app passes, as it last drew the form. The language is read at each call.
  var options: CanopyAccountOptions

  let calls: any AccountCalls
  /// What this device can do.
  var platform: FormPlatform
  private let deviceLanguages: [String]
  /// Told why the form stopped: the callback the app passed as it last drew the form.
  var onOutcome: @MainActor (CanopyAccountOutcome) -> Void
  /// Opens a link in the app that handles it, saying whether one did.
  let openURL: @MainActor (URL) async -> Bool
  /// The zone dates are written in.
  let timeZone: TimeZone
  /// The window the form is drawn in, which the system's sheets and prompts are presented over.
  weak var window: ASPresentationAnchor?

  /// The security settings as last read, which the screens they open act on.
  private(set) var data: AccountOverview?
  /// The screen last reported to the app.
  private var shown: CanopyAccountScreen?
  /// Signing out everywhere, which ends this session on purpose.
  var signingOut = false
  /// The form is showing that the session ended, and has told the app.
  private(set) var ending = false
  /// The fields are being set from what was read, not edited.
  private var settingFields = false
  /// The request out has moved to the screen that answers it. The web form draws that screen
  /// only once the request is done, so it is never drawn busy: its fields and buttons arrive
  /// live, and one pressed before the request ends does nothing, as `busy` still holds.
  private var arrived = false
  private var following: Task<Void, Never>?

  init(
    calls: any AccountCalls,
    options: CanopyAccountOptions = CanopyAccountOptions(),
    platform: FormPlatform = .current,
    deviceLanguages: [String] = Locale.preferredLanguages,
    timeZone: TimeZone = .current,
    openURL: @escaping @MainActor (URL) async -> Bool = SignInModel.openInApp,
    onOutcome: @escaping @MainActor (CanopyAccountOutcome) -> Void = { _ in }
  ) {
    self.calls = calls
    self.options = options
    self.platform = platform
    self.deviceLanguages = deviceLanguages
    self.timeZone = timeZone
    self.openURL = openURL
    self.onOutcome = onOutcome
  }

  deinit {
    following?.cancel()
  }

  /// Take the options and the outcome callback the app passes as it draws the form again, so the
  /// latest ones are used from then on. A new language is shown by `changeLanguage(to:)`, and a
  /// new initial screen only matters to a form not yet loaded.
  func follow(
    options: CanopyAccountOptions, onOutcome: @escaping @MainActor (CanopyAccountOutcome) -> Void
  ) {
    self.options = options
    self.onOutcome = onOutcome
  }

  /// A request is out.
  var busy: Bool {
    activity != nil
  }

  /// The describers over what was loaded and typed, or `nil` before the form has loaded.
  var screens: AccountScreens? {
    guard let config, let words else {
      return nil
    }

    return AccountScreens(
      config: config, words: words, fields: fields, activity: arrived ? nil : activity,
      platform: platform,
      hasReturnURL: options.returnURL != nil, timeZone: timeZone, data: data)
  }

  /// What the form draws now: nothing while it loads, the failure and Try again when the first
  /// load failed, else the screen.
  var content: ScreenContent? {
    switch phase {
    case .loading:
      return nil
    case .failed(let failure):
      return failure.content(showsCancel: false)
    case .ready:
      return state.flatMap { screens?.describe($0) }
    }
  }

  // MARK: - Loading

  /// Read the configuration, then the account form's words and the look together, then the
  /// screen the form opens on, as the web form's `#load`. A session that is over shows so; any
  /// other failure shows the failure and Try again.
  func load() async {
    phase = .loading

    do {
      let config = try await calls.getConfig()
      let language = chooseLanguage(
        requested: options.language, offered: config.languages,
        defaultLanguage: config.defaultLanguage, device: deviceLanguages)

      async let text = calls.getText(language: language, form: .account)
      async let theme = calls.getTheme()

      let read = try await (text, theme)

      self.config = config
      self.words = Words(read.0)
      self.theme = read.1

      let opening = try await arrival()

      phase = .ready
      go(opening)
    } catch is CancellationError {
      return
    } catch {
      if SessionOver.ends(error) {
        phase = .ready
        end(.sessionEnded)

        return
      }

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
  /// language it offers, else in its default, keeping the screen where it is.
  func changeLanguage(to requested: String?) async {
    options.language = requested

    guard let config, let words else {
      return
    }

    let chosen = chooseLanguage(
      requested: requested, offered: config.languages, defaultLanguage: config.defaultLanguage,
      device: deviceLanguages)

    guard chosen != words.text.language,
      let text = try? await calls.getText(language: chosen, form: .account)
    else {
      return
    }

    self.words = Words(text)
  }

  /// One plain message and Try again, in the words held when there are any, else in the
  /// built-in English, as the web form's `#failed`.
  private func fail(_ error: any Error) {
    let failure =
      error as? CanopyError
      ?? .refused(
        code: "server_error", description: String(describing: error), status: nil,
        retryAfterSeconds: nil, details: nil)

    phase = .failed(
      LoadFailure(
        error: failure,
        message: words?.get(.commonGenericError) ?? FallbackWords.accountMessage,
        retry: FallbackWords.retry,
        cancel: FallbackWords.cancel,
        footer: FormFooter(branding: config?.branding, words: words)))
  }

  /// The screen the form opens on, once the session is known: the session is restored first
  /// when the client is still restoring it.
  private func arrival() async throws -> AccountState {
    if await calls.getSnapshot().status == .loading {
      _ = try await calls.start(url: nil)
    }

    return options.initialScreen == .profile ? try await profilePage() : try await overview()
  }

  /// The security settings, read afresh, with the message `alert` writes from them.
  func overview(_ alert: (AccountOverview) -> FormMessage? = { _ in nil }) async throws
    -> AccountState
  {
    async let security = calls.getSecurity()
    async let profile = calls.getProfile()
    async let factors = calls.listMfaFactors()
    async let devices = calls.listTrustedDevices()
    async let sessions = calls.listSessions(page: nil, take: nil)
    async let links = calls.listLinkedAccounts()

    let read = try await (security, profile, factors, devices, sessions, links)
    let data = AccountOverview(
      security: read.0, profile: read.1, factors: read.2, devices: read.3,
      sessions: read.4.sessions, sessionsTotal: read.4.pagination.itemCount, links: read.5)

    if !ending {
      self.data = data
    }

    return AccountState(.security(data), alert: alert(data))
  }

  /// The profile, read afresh.
  func profilePage(alert: FormMessage? = nil) async throws -> AccountState {
    AccountState(.profile(ProfilePage(profile: try await calls.getProfile())), alert: alert)
  }

  // MARK: - The session ending

  /// Follow the client's session while the form is shown: one that was signed in and now is not
  /// has ended, unless the person signed out everywhere here. The view starts this when it
  /// appears.
  func startFollowingSession() {
    let calls = calls

    following?.cancel()
    following = Task { [weak self] in
      let changes = await calls.changes()
      var was = await calls.getSnapshot().status

      for await _ in changes {
        let now = await calls.getSnapshot().status

        defer {
          was = now
        }

        guard let self else {
          return
        }

        if was == .signedIn && now == .signedOut && !self.signingOut && self.words != nil {
          self.end(.sessionEnded)
        }
      }
    }
  }

  /// Stop following the session, and drop the proof the client holds, as the web form does
  /// when it is taken off the page: the view stops it when it disappears.
  func stopFollowingSession() {
    following?.cancel()
    following = nil

    let calls = calls

    Task {
      await calls.clearStepUp()
    }
  }

  /// Show that the session has ended, and tell the app, once. From then on nothing changes the
  /// screen or the data: a request still out answers into nothing.
  func end(_ outcome: CanopyAccountOutcome) {
    guard !ending else {
      return
    }

    data = nil
    go(AccountState(outcome == .sessionEnded ? .ended : .signedOut))
    ending = true
    onOutcome(outcome)
  }

  // MARK: - Moving between screens

  /// The name a method set up on `page` starts with, as sign-in's setup names it: an
  /// authenticator app's and a security key's; a passkey's starts empty, for the person to say
  /// which device holds it.
  private func defaultFactorLabel(_ page: AccountPage) -> String {
    switch page {
    case .addTotp:
      return words?.get(.mfaEnrollTotpDefaultName) ?? ""
    case .addWebAuthn(passkey: false, _):
      return words?.get(.mfaEnrollWebauthnDefaultName) ?? ""
    default:
      return ""
    }
  }

  /// Show `next`. A new screen starts with nothing typed but a new method's name; the profile
  /// opens on what is saved, unless `keepTyped` keeps what the person had after a refused save.
  /// Once the session has ended, the ended page stays.
  func go(_ next: AccountState, keepTyped: Bool = false) {
    guard !ending else {
      return
    }

    let previous = state

    settingFields = true

    if case .profile(let page) = next.page, !keepTyped, let config, let words {
      fields = ProfileForm(config: config, words: words, profile: page.profile).fields
    } else if previous.map({ screen($0) != screen(next) }) ?? true, !keepTyped {
      fields = FormFields()
      fields.factorLabel = defaultFactorLabel(next.page)
    }

    settingFields = false
    arrived = busy
    state = next
    focusRequest += 1

    let name = screen(next)

    if shown != name {
      shown = name
      options.onScreenChange?(name)
    }
  }

  /// The screen `state` is, by its web name.
  func screen(_ state: AccountState) -> CanopyAccountScreen {
    state.screen(settingPassword: data.map { !$0.security.canChangePassword } ?? false)
  }

  /// Show `next` as it changed in place, keeping what is typed and where focus is, as the web
  /// form's controls that change only what is shown. Once the session has ended, the ended page
  /// stays.
  func redraw(_ next: AccountState) {
    guard !ending else {
      return
    }

    state = next
  }

  /// Move focus to the screen's focus target again, as a press that sends nothing does.
  func requestFocus() {
    focusRequest += 1
  }

  /// Show `next` with no request, as the web form's `#show`: nothing happens while a request is
  /// out.
  func show(_ next: AccountState) {
    guard !busy, !ending else {
      return
    }

    go(next)
  }

  /// The security settings or the profile, read afresh, leaving whatever was open; the step-up
  /// the client holds is dropped on the way.
  func goTo(_ tab: CanopyAccountStart, action: FormAction) async {
    await act(action) {
      await self.calls.clearStepUp()
      self.go(tab == .profile ? try await self.profilePage() : try await self.overview())
    }
  }

  /// The screen a change opens, as the security settings route each row and button: adding
  /// proves who it is first, with a second factor when the person holds one, else the first
  /// proof; removing asks for the proof every time.
  func open(_ change: AccountChange) async {
    guard !busy, !ending, let data else {
      return
    }

    switch change {
    case .changeEmail:
      show(AccountState(.email(EmailPage())))
    case .password:
      show(AccountState(.password(ChangeForm())))
    case .addSignInPasskey, .addSecondFactor:
      await calls.clearStepUp()
      show(proving(change == .addSignInPasskey ? .addPasskey : .add, data))
    case .removeFactor(let id):
      guard let factor = data.factors.first(where: { $0.id == id }) else {
        return
      }

      show(
        proving(
          .remove(id: factor.id, label: factor.label, passkey: !factor.countsAsSecondFactor),
          data))
    case .regenerateCodes:
      show(AccountState(.stepUp(StepUpPage(purpose: .regenerate))))
    case .link(let slug):
      let name = data.security.linkableSocialProviders.first { $0.slug == slug }?.label ?? slug

      show(AccountState(.linked(LinkedPage(action: .link, id: slug, name: name))))
    case .unlink(let id):
      let name = data.links.first { $0.id == id }?.label ?? ""

      show(AccountState(.linked(LinkedPage(action: .unlink, id: id, name: name))))
    case .signOutEverywhere:
      show(AccountState(.confirm(.signOutEverywhere)))
    case .stopTrustingDevices:
      show(AccountState(.confirm(.revokeAllDevices)))
    }
  }

  /// "Verify it's you" in front of `purpose`: with a second factor when the person holds one,
  /// else the first proof.
  private func proving(_ purpose: AccountPurpose, _ data: AccountOverview) -> AccountState {
    if case .factors = Self.proof(data.security) {
      return AccountState(.stepUp(StepUpPage(purpose: purpose)))
    }

    return AccountState(.firstProof(FirstProofPage(purpose: purpose)))
  }

  /// The proof the person gives before a change, from what they hold, as the web form's
  /// `#proof`.
  nonisolated static func proof(_ security: AccountSecurity) -> AccountProof {
    let proofs = security.stepUpProofs.map(\.rawValue)
    let factors = SecondProof.allCases.filter { proofs.contains($0.rawValue) }

    if !factors.isEmpty {
      return .factors(factors)
    }

    if proofs.contains("password") {
      return .password
    }

    if proofs.contains("email_code") {
      return .emailCode
    }

    return .none
  }

  // MARK: - Running an action

  /// Run what `action` asks for, once: a second press while a request is out does nothing, a
  /// session that ended on the way shows so, and any other error keeps the screen and shows the
  /// refusal in its alert. Afterwards the passwords and the code typed are forgotten, as the web
  /// form draws its fields again empty.
  func act(_ action: FormAction, _ task: () async throws -> Void) async {
    guard !busy, phase == .ready, !ending, let words else {
      return
    }

    activity = Activity(action: action)
    arrived = false

    do {
      try await task()
    } catch is CancellationError {
      // The form went away with the request out.
    } catch {
      if SessionOver.ends(error) {
        activity = nil
        end(.sessionEnded)

        return
      }

      withdrawPasskeysIfUnavailable(error)

      if var kept = state {
        kept.alert = words.refusal(error)
        redraw(kept)
      }
    }

    fields.forgetSecrets()
    activity = nil
    arrived = false
    focusRequest += 1
  }

  /// A passkey the Environment no longer answers on this app (`auth.native_passkeys_unavailable`,
  /// the Environment changed while the form was shown): every passkey and security key control
  /// is withdrawn for as long as it is shown. Whether `error` was that refusal.
  @discardableResult
  func withdrawPasskeysIfUnavailable(_ error: any Error) -> Bool {
    guard (error as? CanopyError)?.code == SignInModel.passkeysUnavailable else {
      return false
    }

    platform = FormPlatform(passkeys: false, webAuthn: false)

    return true
  }

  /// Whether the inputs of `action`'s form pass the browser's own checks. When one does not,
  /// nothing is sent, the screen marks each failing input and focuses the first.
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

  /// Whether the inputs the screen draws in `action`'s form pass the browser's own checks.
  func drawnInputsPass(_ action: FormAction) -> Bool {
    inputsPass(action, content?.rules(for: action, fields) ?? [])
  }

  /// The person typed: a mark the input checks left on a field goes as soon as that field is
  /// edited, and the profile's save bar from then on says where the changes stand.
  private func fieldsEdited(from old: FormFields) {
    guard !settingFields, old != fields, var current = state else {
      return
    }

    let kept = current.invalid.filter { mark in
      old[text: mark.key] == fields[text: mark.key]
        && old[check: mark.key] == fields[check: mark.key]
    }

    current.invalid = kept

    if case .profile(var page) = current.page, !page.edited {
      page.edited = true
      current.page = .profile(page)
    }

    if current != state {
      state = current
    }
  }

  // MARK: - Sessions and devices

  /// Sign out one other session, then back to the security settings saying so.
  func signOutSession(_ id: String) async {
    await act(.signOutSession(id)) {
      try await self.calls.revokeSession(id: id)
      try await self.done(.noticeSessionSignedOut)
    }
  }

  /// Stop trusting one device, then back to the security settings saying so.
  func stopTrustingDevice(_ id: String) async {
    await act(.stopTrustingDevice(id)) {
      try await self.calls.revokeTrustedDevice(id: id)
      try await self.done(.noticeDeviceRevoked)
    }
  }

  // MARK: - The profile

  /// Save the profile with the version read: refused fields show beside them with what was
  /// typed kept; a profile changed elsewhere is read again and says so; a name now managed
  /// elsewhere is read again, read-only.
  func saveProfile() async {
    guard case .profile(let page)? = state?.page, let config, let words else {
      return
    }

    let form = ProfileForm(config: config, words: words, profile: page.profile)

    guard inputsPass(.saveProfile, form.rules(fields)) else {
      return
    }

    let typed = fields

    await act(.saveProfile) {
      do {
        let next = try await self.calls.updateProfile(
          firstName: form.managed
            ? nil : typed.firstName.trimmingCharacters(in: .whitespacesAndNewlines),
          lastName: form.managed
            ? nil : typed.lastName.trimmingCharacters(in: .whitespacesAndNewlines),
          profile: form.change(typed),
          version: page.profile.version)

        self.go(AccountState(.profile(ProfilePage(profile: next, saved: true))))
      } catch let refused as CanopyError where refused.code == Self.fieldsInvalid {
        self.go(
          AccountState(
            .profile(ProfilePage(profile: page.profile, problems: refused.signupFieldProblems))),
          keepTyped: true)
      } catch let refused as CanopyError where refused.code == "version_mismatch" {
        self.go(
          try await self.profilePage(
            alert: FormMessage(tone: .error, text: words.get(.profileConflict))))
      } catch let refused as CanopyError where refused.code == "auth.name_managed" {
        self.go(try await self.profilePage())
      }
    }
  }

  /// Put back what is saved, with no request.
  func discardProfile() {
    guard case .profile(let page)? = state?.page else {
      return
    }

    show(AccountState(.profile(ProfilePage(profile: page.profile))))
  }

  // MARK: - Actions

  /// Run what a control asks for.
  func perform(_ action: FormAction) {
    switch action {
    case .discardProfile:
      discardProfile()
    case .chooseStepUpProof(let factor):
      chooseStepUpProof(factor)
    case .openSecurityKeySetup:
      openSecurityKeySetup()
    case .share(let text):
      FormShareSheet.present(text, over: window)
    case .focus, .copy:
      break
    default:
      Task {
        await run(action)
      }
    }
  }

  /// Run an action that may make a request.
  func run(_ action: FormAction) async {
    switch action {
    case .retryLoad:
      await retry()
    case .showAccountTab(let tab):
      await goTo(tab, action: action)
    case .backToSecurity:
      await goTo(.security, action: action)
    case .openChange(let change):
      await open(change)
    case .signOutSession(let id):
      await signOutSession(id)
    case .stopTrustingDevice(let id):
      await stopTrustingDevice(id)
    case .saveProfile:
      await saveProfile()
    case .sendStepUpCode, .resendStepUpCode:
      await sendStepUpCode(action)
    case .savePassword:
      await savePassword()
    case .requestEmailChange:
      await requestEmailChange()
    case .confirmEmailChange:
      await confirmEmailChange()
    case .submitLinked:
      await submitLinked()
    case .proveStepUp:
      await proveStepUp()
    case .proveWithPasskey:
      await proveWithPasskey()
    case .submitFirstProof:
      await submitFirstProof()
    case .startAuthenticatorSetup:
      await startAuthenticatorSetup()
    case .openAuthenticator(let url):
      await openAuthenticator(url)
    case .verifyAuthenticator:
      await verifyAuthenticator()
    case .addKey(let passkey):
      await addKey(passkey: passkey)
    case .continueFromCodes:
      await continueFromCodes()
    case .confirmChange:
      await confirmChange()
    default:
      break
    }
  }
}
