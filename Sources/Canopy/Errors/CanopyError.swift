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
  /// `server_error` (a failure whose body names no code or is not JSON), `session_changed`
  /// (a refresh answered after the session it was asked for ended), and on `CanopyDirectClient`
  /// `session_revoked` (the person ended every session in the Environment), `login_required`
  /// (an account call with nobody signed in, sending nothing) and `captcha_unsupported` (a
  /// CAPTCHA challenge the client cannot answer), `passkey_cancelled` (the person dismissed the
  /// passkey or security key prompt, or no key on the device answers it) and `passkey_failed`
  /// (the device could not run the passkey ceremony). `description` is for logs, not for people.
  /// `status` is the HTTP status when the error came from a response, `retryAfterSeconds` the
  /// wait a `Retry-After` header gave, and `details` what else the refusal named, such as the
  /// sign-up fields it refused (`signupFieldProblems`).
  case refused(
    code: String,
    description: String?,
    status: Int?,
    retryAfterSeconds: Double?,
    details: RefusalDetails?
  )

  /// No answer could be read from `url`: the request failed, a successful answer could not be
  /// decoded, or the address answered with a redirect, which the SDK never follows (the issuer or
  /// base URL is not the address Canopy answers on; `reason` names the origin it pointed to).
  /// `reason` is for logs.
  case unreachable(url: URL, reason: String)

  /// The redirect or post-logout address cannot receive an answer on this device: an `https`
  /// address needs iOS 17.4 or macOS 14.4, and anything else needs a private-use scheme such as
  /// `com.example.app:/callback`.
  case unsupportedRedirectURI(URL)

  /// The code Canopy or the client gave a refusal, or `nil` for the other cases.
  public var code: String? {
    if case .refused(let code, _, _, _, _) = self {
      return code
    }

    return nil
  }

  /// The HTTP status of a refusal that came from a response.
  public var status: Int? {
    if case .refused(_, _, let status, _, _) = self {
      return status
    }

    return nil
  }

  /// Seconds to wait before asking again, from a response's `Retry-After`.
  public var retryAfterSeconds: Double? {
    if case .refused(_, _, _, let retryAfterSeconds, _) = self {
      return retryAfterSeconds
    }

    return nil
  }

  /// The sign-up fields a refusal names (`auth.signup_fields_invalid`), each with why it was
  /// refused, so a form can mark each field. Empty for every other error.
  public var signupFieldProblems: [SignupFieldProblem] {
    guard case .refused(_, _, _, _, let details?) = self else {
      return []
    }

    return details.signupFields
  }

  /// True when the answer means the person has to sign in: a `prompt=none` sign-in found no
  /// session, the sign-in needs the person for a second factor, an enrolment or a policy, or, on
  /// `CanopyDirectClient`, nobody is signed in. Show your sign-in button rather than trying again
  /// silently.
  public var needsSignIn: Bool {
    guard let code else {
      return false
    }

    return ["login_required", "interaction_required", "consent_required"].contains(code)
  }
}

/// What a refusal named beyond its code.
public struct RefusalDetails: Sendable, Equatable {
  /// The sign-up fields refused, in the order Canopy named them: each one's `key`, why it was
  /// refused (`code`), the limit it broke where there is one, and a `message` for logs.
  public let signupFields: [SignupFieldProblem]
  /// When the access an invitation offered ended, as an ISO 8601 time, for an invitation refused
  /// with `invite.window_ended`; else `nil`.
  public let effectiveTo: String?

  /// Details naming `signupFields`.
  public init(signupFields: [SignupFieldProblem]) {
    self.signupFields = signupFields
    effectiveTo = nil
  }

  /// Details naming `signupFields` and when an invitation's access ended.
  package init(signupFields: [SignupFieldProblem], effectiveTo: String?) {
    self.signupFields = signupFields
    self.effectiveTo = effectiveTo
  }
}

extension CanopyError: CustomStringConvertible {
  /// The error as one line, for logs.
  public var description: String {
    switch self {
    case .refused(let code, let description, let status, _, _):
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
    retryAfterSeconds: nil,
    details: nil
  )

  /// A refresh answered after the session it was asked for ended or was replaced, or a code
  /// exchange answered after the person signed out.
  static let sessionChanged = CanopyError.refused(
    code: "session_changed",
    description: "The session ended or was replaced while the request was under way.",
    status: nil,
    retryAfterSeconds: nil,
    details: nil
  )

  /// A call to the person's own routes made with nobody signed in: nothing was sent.
  static let notSignedIn = CanopyError.refused(
    code: "login_required",
    description: "Nobody is signed in: sign in before calling an account method.",
    status: nil,
    retryAfterSeconds: nil,
    details: nil
  )

  /// A refusal made by the client itself, with no HTTP status.
  static func clientRefusal(_ code: String, _ description: String) -> CanopyError {
    .refused(
      code: code, description: description, status: nil, retryAfterSeconds: nil, details: nil)
  }

  /// Whether a failed refresh means the session is over: Canopy answered and refused it, a `4xx`
  /// naming why other than `408` and `429`. A server fault, a rate limit, a timeout, an answer
  /// that could not be read (`server_error`), no answer at all, and a refusal the client made
  /// before sending anything all leave the refresh to be tried again.
  var endsSession: Bool {
    guard case .refused(let code, _, let status?, _, _) = self else {
      return false
    }

    return (400..<500).contains(status) && status != 408 && status != 429
      && code != "server_error"
  }
}
