import Foundation

/// The returns the client is waiting for: the `state` of each single sign-on, social sign-in and
/// account link it sent the person away for, kept in durable storage so the return finds it
/// after the app was quit and opened again. A state answers one return, and one a day old is
/// dropped. A sign-in's PKCE verifier is kept with its state: it is a secret until the return
/// redeems it, so the default store is a Keychain item readable on this device only.
actor PendingReturns {
  /// How long a state waits for its return.
  static let lifetime: TimeInterval = 24 * 60 * 60

  struct Pending: Codable, Sendable, Equatable {
    enum Kind: String, Codable, Sendable {
      case signIn = "sign_in"
      case link
    }

    var kind: Kind
    var organization: String?
    /// For a link: the provider it names.
    var provider: String?
    var createdAt: Date
    /// For a sign-in: the PKCE `code_verifier` whose challenge the start sent, which redeems
    /// the return. A link has none: its code is redeemed only by the person who started it.
    var codeVerifier: String? = nil
  }

  private var store: any TokenStore
  private let clock: SessionClock

  init(store: sending any TokenStore, clock: SessionClock) {
    self.store = store
    self.clock = clock
  }

  /// Keep `pending` for the return carrying `state`.
  func keep(_ pending: Pending, for state: String) throws {
    var all = read()

    all[state] = pending
    try store.write(JSONEncoder().encode(all))
  }

  /// The pending return for `state`, forgotten as it is taken.
  func take(_ state: String) -> Pending? {
    var all = read()

    guard let pending = all.removeValue(forKey: state) else {
      return nil
    }

    if all.isEmpty {
      try? store.delete()
    } else if let data = try? JSONEncoder().encode(all) {
      try? store.write(data)
    }

    return pending
  }

  private func read() -> [String: Pending] {
    guard let data = try? store.read(),
      let all = try? JSONDecoder().decode([String: Pending].self, from: data)
    else {
      return [:]
    }

    let now = clock.now()

    return all.filter { now.timeIntervalSince($0.value.createdAt) < Self.lifetime }
  }
}

/// The public reads the client holds: the configuration once answered, and the words and the
/// look with the `ETag` each was answered with, asked for again with `If-None-Match`.
actor PublicReads {
  struct Tagged<Value: Sendable>: Sendable {
    var etag: String?
    var value: Value
  }

  private var config: Task<DirectAuthConfig, any Error>?
  private var texts: [String: Tagged<DirectAuthText>] = [:]
  private var theme: Tagged<DirectAuthTheme>?

  /// The configuration: read once, and asked for again only after a read that failed.
  func config(_ read: @escaping @Sendable () async throws -> DirectAuthConfig) async throws
    -> DirectAuthConfig
  {
    if let config {
      return try await config.value
    }

    let task = Task { try await read() }

    config = task

    do {
      return try await task.value
    } catch {
      config = nil

      throw error
    }
  }

  func text(for key: String) -> Tagged<DirectAuthText>? {
    texts[key]
  }

  func hold(_ text: Tagged<DirectAuthText>, for key: String) {
    texts[key] = text
  }

  func heldTheme() -> Tagged<DirectAuthTheme>? {
    theme
  }

  func hold(_ theme: Tagged<DirectAuthTheme>) {
    self.theme = theme
  }
}

/// The remembered device: the token a second factor answered with `rememberDevice` gave this
/// device, so a later sign-in from it skips the second factor. Kept in its own durable store,
/// apart from the session, as a browser keeps its cookie: signing out and every session ending
/// leave it. One is kept, whoever signs in.
///
/// A store that cannot be read or written is passed over: the sign-in goes ahead without the
/// token, and the person is asked for their second factor.
actor RememberedDevice {
  struct Kept: Codable, Sendable, Equatable {
    let token: String
    /// As the API wrote it; `nil` when it named no expiry.
    let expiresAt: String?

    enum CodingKeys: String, CodingKey {
      case token = "trusted_device_token"
      case expiresAt = "trusted_device_expires_at"
    }
  }

  private var store: any TokenStore
  private let clock: SessionClock

  init(store: sending any TokenStore, clock: SessionClock) {
    self.store = store
    self.clock = clock
  }

  /// The token to send with a sign-in, or `nil` for none. One whose expiry the clock has
  /// reached is forgotten here and not sent.
  func token() -> String? {
    guard let data = try? store.read(),
      let kept = try? JSONDecoder().decode(Kept.self, from: data)
    else {
      return nil
    }

    if let text = kept.expiresAt, let expiresAt = CanopyDirectClient.date(text),
      clock.now() >= expiresAt
    {
      try? store.delete()

      return nil
    }

    return kept.token
  }

  /// Keep what an answer carried in place of any token kept. An answer carrying none changes
  /// nothing.
  func keep(token: String?, expiresAt: String?) {
    guard let token, !token.isEmpty,
      let data = try? JSONEncoder().encode(Kept(token: token, expiresAt: expiresAt))
    else {
      return
    }

    try? store.write(data)
  }

  /// Forget the token: the person revoked every remembered device.
  func forget() {
    try? store.delete()
  }
}
