import Canopy
import Foundation

/// The account form's describers: one pure function per screen, from the state, the
/// configuration, the words and what has been typed to the `ScreenContent` the views draw, each
/// mirroring the web account form's function of the same name.
struct AccountScreens: Describing {
  let config: DirectAuthConfig
  let words: Words
  let fields: FormFields
  let activity: Activity?
  /// What this device can do in this Environment: adding a sign-in passkey needs passkeys, and
  /// a security key or a passkey as a second factor needs WebAuthn.
  let platform: FormPlatform
  /// The app gave the address linking a social account comes back to.
  let hasReturnURL: Bool
  /// The zone dates are written in: the device's own, as the browser's.
  let timeZone: TimeZone
  /// The security settings as last read, which the change screens read what the person holds
  /// from.
  let data: AccountOverview?

  init(
    config: DirectAuthConfig, words: Words, fields: FormFields, activity: Activity? = nil,
    platform: FormPlatform = .current, hasReturnURL: Bool = false, timeZone: TimeZone = .current,
    data: AccountOverview? = nil
  ) {
    self.config = config
    self.words = words
    self.fields = fields
    self.activity = activity
    self.platform = platform.allowing(config)
    self.hasReturnURL = hasReturnURL
    self.timeZone = timeZone
    self.data = data
  }

  /// The screen for `state`.
  func describe(_ state: AccountState) -> ScreenContent {
    var content: ScreenContent

    switch state.page {
    case .security(let data):
      content = security(data, alert: state.alert)
    case .profile(let page):
      content = profile(page, alert: state.alert)
    case .password(let form):
      content = password(form, alert: state.alert)
    case .email(let page):
      content = email(page, alert: state.alert)
    case .emailCode(let address):
      content = emailCode(address, alert: state.alert)
    case .linked(let page):
      content = linked(page, alert: state.alert)
    case .stepUp(let page):
      content = stepUp(page, alert: state.alert)
    case .firstProof(let page):
      content = firstProof(page, alert: state.alert)
    case .addMethod:
      content = addMethod(alert: state.alert)
    case .addTotp(let page):
      content = addTotp(page, alert: state.alert)
    case .addWebAuthn(let passkey, let failed):
      content = addWebAuthn(passkey: passkey, failed: failed, alert: state.alert)
    case .codes(let page):
      content = codes(page, alert: state.alert)
    case .confirm(let kind):
      content = confirm(kind, alert: state.alert)
    case .ended:
      content = ScreenContent(
        heading: m(.expiredTitle), subtitle: m(.sessionExpired),
        mark: ScreenMark(icon: .clock, tone: .quiet))
    case .signedOut:
      content = ScreenContent(
        heading: m(.sessionsSignedOutTitle), subtitle: m(.sessionsSignedOutBody),
        mark: ScreenMark(icon: .signOut, tone: .success))
    }

    content = marked(content, state.invalid)
    content.footer = FormFooter(branding: config.branding, words: words)

    return content
  }

  /// What a busy button says beyond a spinner: the profile's Save says it is saving, and a
  /// passkey's or security key's button says it is waiting for the key.
  func busyLabel(_ action: FormAction) -> String? {
    switch action {
    case .saveProfile:
      return m(.profileSaving)
    case .proveWithPasskey:
      return m(.stepUpWebauthnWaiting)
    case .addKey(let passkey):
      return m(passkey ? .addFactorWebauthnPasskeyWaiting : .addFactorWebauthnWaiting)
    default:
      return nil
    }
  }

  // MARK: - Shared pieces

  /// The account form's own text for `key`.
  func m(_ key: AccountWordingKey, _ vars: WordVars = [:]) -> String {
    words.get(key, vars)
  }

  /// A day as the security settings write it.
  func date(_ value: String) -> String {
    Formats(language: words.text.language).mediumDate(value, timeZone: timeZone)
  }

  /// The tabs between the security settings and the profile.
  func tabs(_ current: CanopyAccountStart) -> TabsBlock {
    TabsBlock(
      tabs: [
        TabsBlock.Tab(
          label: m(.tabsSecurity), icon: .shield, current: current == .security,
          action: .showAccountTab(.security)),
        TabsBlock.Tab(
          label: m(.tabsProfile), icon: .user, current: current == .profile,
          action: .showAccountTab(.profile)),
      ],
      accessibilityLabel: m(.tabsLabel))
  }

  /// A footer's note with each count bold, as `noteWithCounts` draws it: the words with each
  /// count's place marked, then cut at the marks.
  func note(_ key: AccountWordingKey, _ counts: KeyValuePairs<String, Int>) -> [NoteRun] {
    var marks: WordVars = [:]
    var values: [String: String] = [:]

    for (name, count) in counts {
      marks[name] = WordValue("%%\(name)%%")
      values[name] = String(count)
    }

    return Self.runs(m(key, marks), values)
  }

  /// `text` cut at each `%%name%%`, the mark's value drawn bold in its place.
  static func runs(_ text: String, _ values: [String: String]) -> [NoteRun] {
    guard let pattern = try? NSRegularExpression(pattern: #"%%(\w+)%%"#) else {
      return [NoteRun(text: text, bold: false)]
    }

    let whole = text as NSString
    var runs: [NoteRun] = []
    var last = 0

    for match in pattern.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
      runs.append(
        NoteRun(
          text: whole.substring(with: NSRange(location: last, length: match.range.location - last)),
          bold: false))
      runs.append(
        NoteRun(text: values[whole.substring(with: match.range(at: 1))] ?? "", bold: true))
      last = match.range.location + match.range.length
    }

    runs.append(NoteRun(text: whole.substring(from: last), bold: false))

    return runs.filter { !$0.text.isEmpty }
  }

  /// A provider's mark, by the kind the API names: its own for the providers Canopy knows, the
  /// generic one for any other.
  static func mark(_ kind: String) -> ProviderMark {
    ProviderMark(rawValue: kind).flatMap { $0 == .passkey ? nil : $0 } ?? .generic
  }
}

/// A short device name ("Chrome on macOS") for a user-agent string, as the hosted page reads it.
enum DeviceNames {
  /// The browser a user-agent string names, first match first.
  static let browsers: [(pattern: String, name: String)] = [
    (#"\bEdg(e|A|iOS)?/"#, "Edge"),
    (#"\b(OPR|Opera)/"#, "Opera"),
    (#"\b(Firefox|FxiOS)/"#, "Firefox"),
    (#"\bSamsungBrowser/"#, "Samsung Internet"),
    (#"\b(Chrome|CriOS)/"#, "Chrome"),
    (#"\bVersion/[\d.]+.*\bSafari/"#, "Safari"),
  ]

  /// The operating system a user-agent string names, first match first.
  static let systems: [(pattern: String, name: String)] = [
    (#"\biPhone\b"#, "iOS"),
    (#"\biPad\b"#, "iPadOS"),
    (#"\bAndroid\b"#, "Android"),
    (#"\bWindows NT\b"#, "Windows"),
    (#"\bCrOS\b"#, "ChromeOS"),
    (#"\bMac OS X\b"#, "macOS"),
    (#"\bLinux\b"#, "Linux"),
  ]

  static func first(_ table: [(pattern: String, name: String)], in value: String) -> String? {
    table.first { value.range(of: $0.pattern, options: .regularExpression) != nil }?.name
  }

  /// The name for `userAgent`: the browser on the system when both are known, else whichever
  /// is, else `fallback`.
  static func name(_ userAgent: String?, fallback: String, words: Words) -> String {
    guard let userAgent, !userAgent.isEmpty else {
      return fallback
    }

    let browser = first(browsers, in: userAgent)
    let system = first(systems, in: userAgent)

    if let browser, let system {
      return words.get(.deviceName, ["browser": WordValue(browser), "os": WordValue(system)])
    }

    return browser ?? system ?? fallback
  }

  /// The icon a session's row wears: a question for no user-agent, a phone for a phone's, else
  /// a laptop.
  static func icon(_ userAgent: String?) -> FormIcon {
    guard let userAgent, !userAgent.isEmpty else {
      return .question
    }

    let phone = userAgent.range(
      of: "mobile|iphone|android", options: [.regularExpression, .caseInsensitive])

    return phone == nil ? .laptop : .phone
  }
}

/// The codes that say the session is over, as the web form's `SESSION_OVER_CODES`: a call
/// refused with one ends the form.
enum SessionOver {
  static let codes: Set<String> = [
    "login_required",
    "auth.invalid_token",
    "auth.missing_token",
    "auth.no_account_context",
    "auth.account_deactivated",
  ]

  static func ends(_ error: any Error) -> Bool {
    (error as? CanopyError)?.code.map(codes.contains) ?? false
  }
}
