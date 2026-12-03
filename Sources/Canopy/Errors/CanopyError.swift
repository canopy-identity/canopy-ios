import Foundation

/// Everything the SDK throws or reports, apart from `CancellationError`, which a sign-in throws
/// when the person closes the browser sheet without finishing.
///
/// Two cases carry Canopy's own codes, because an app acts on the distinction: `refused` means
/// Canopy answered and said no (or the client refused what it was handed), and `unreachable`
/// means no answer could be read at all. Branch on `code`, never on a description.
public enum CanopyError: Error, Sendable, Equatable {
  /// Canopy answered with a failure, or the client refused what it was given.
  ///
  /// `code` is the OAuth `error` of the redirect or the token endpoint (`invalid_grant`,
  /// `login_required`), the API's `error.code` (`request.rate_limited`), or the client's own:
  /// `state_mismatch` (an answer to a sign-in this client did not start), `invalid_token` (an ID
  /// token that fails its checks), `invalid_issuer` (a discovery document that cannot be used),
  /// `server_error` (a failure whose body names no code or is not JSON) and `session_changed`
  /// (a refresh answered after the session it was asked for ended). `description` is for logs,
  /// not for people. `status` is the HTTP status when the error came from a response, and
  /// `retryAfterSeconds` the wait a `Retry-After` header gave.
  case refused(code: String, description: String?, status: Int?, retryAfterSeconds: Double?)

  /// No answer could be read from `url`: the request failed, or a successful answer could not be
  /// decoded. `reason` is for logs.
  case unreachable(url: URL, reason: String)

  /// The redirect or post-logout address cannot receive an answer on this device: an `https`
  /// address needs iOS 17.4 or macOS 14.4, and anything else needs a private-use scheme such as
  /// `com.example.app:/callback`.
  case unsupportedRedirectURI(URL)

  /// The code Canopy or the client gave a refusal, or `nil` for the other cases.
  public var code: String? {
    if case .refused(let code, _, _, _) = self {
      return code
    }

    return nil
  }

  /// The HTTP status of a refusal that came from a response.
  public var status: Int? {
    if case .refused(_, _, let status, _) = self {
      return status
    }

    return nil
  }

  /// Seconds to wait before asking again, from a response's `Retry-After`.
  public var retryAfterSeconds: Double? {
    if case .refused(_, _, _, let retryAfterSeconds) = self {
      return retryAfterSeconds
    }

    return nil
  }

  /// True when the answer means the person has to sign in through the hosted pages: a
  /// `prompt=none` sign-in found no session, or the sign-in needs the person for a second factor,
  /// an enrolment or a policy. Show your sign-in button rather than trying again silently.
  public var needsSignIn: Bool {
    guard let code else {
      return false
    }

    return ["login_required", "interaction_required", "consent_required"].contains(code)
  }
}

extension CanopyError: CustomStringConvertible {
  /// The error as one line, for logs.
  public var description: String {
    switch self {
    case .refused(let code, let description, let status, _):
      let detail = description.map { ": \($0)" } ?? ""
      let suffix = status.map { " (\($0))" } ?? ""

      return "\(code)\(detail)\(suffix)"
    case .unreachable(let url, let reason):
      return "Could not read a response from \(url.absoluteString): \(reason)"
    case .unsupportedRedirectURI(let url):
      return "\(url.absoluteString) cannot receive an answer from the browser sheet on this device."
    }
  }
}

extension CanopyError {
  /// The refusal a refresh or a check makes without asking anything, when there is no session.
  static let noRefreshToken = CanopyError.refused(
    code: "invalid_grant",
    description: "There is no refresh token to use.",
    status: nil,
    retryAfterSeconds: nil
  )

  /// A refresh answered after the session it was asked for ended or was replaced, or a code
  /// exchange answered after the person signed out.
  static let sessionChanged = CanopyError.refused(
    code: "session_changed",
    description: "The session ended or was replaced while the request was under way.",
    status: nil,
    retryAfterSeconds: nil
  )

  /// A refusal made by the client itself, with no HTTP status.
  static func clientRefusal(_ code: String, _ description: String) -> CanopyError {
    .refused(code: code, description: description, status: nil, retryAfterSeconds: nil)
  }

  /// Whether a failed refresh means the session is over: Canopy answered and refused it, a `4xx`
  /// naming why other than `408` and `429`. A server fault, a rate limit, a timeout, an answer
  /// that could not be read (`server_error`), no answer at all, and a refusal the client made
  /// before sending anything all leave the refresh to be tried again.
  var endsSession: Bool {
    guard case .refused(let code, _, let status?, _) = self else {
      return false
    }

    return (400..<500).contains(status) && status != 408 && status != 429
      && code != "server_error"
  }
}
