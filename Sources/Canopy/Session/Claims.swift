import Foundation

/// The claims of the signed-in person's ID token. The claims present depend on the scopes asked
/// for; the common ones are properties, and `decode(_:)` reads any others, such as the
/// Environment's custom claims, into a type of your own.
public struct IDTokenClaims: Sendable, Equatable {
  let values: [String: JSONValue]

  /// The identity's id: the stable user identifier.
  public var subject: String { values["sub"]?.stringValue ?? "" }
  /// The issuer: the Environment's issuer, or your custom auth domain.
  public var issuer: String { values["iss"]?.stringValue ?? "" }
  /// With the `email` scope.
  public var email: String? { values["email"]?.stringValue }
  /// With the `email` scope.
  public var emailVerified: Bool? { values["email_verified"]?.boolValue }
  /// With the `profile` scope.
  public var name: String? { values["name"]?.stringValue }
  /// The organization the session is inside, when the Environment's organizations are on.
  public var organizationID: String? { values["org_id"]?.stringValue }
  /// The person's roles in that organization, by name.
  public var organizationRoles: [String]? { values["org_roles"]?.stringArray }
  /// How the sign-in was proven: `pwd`, `otp`, `sso`, `hwk` for a passkey, plus `mfa` once a
  /// second factor was verified.
  public var authenticationMethods: [String]? { values["amr"]?.stringArray }

  /// The claims decoded as `type`, for claims the properties above do not name:
  /// `try claims.decode(MyClaims.self).plan`.
  public func decode<T: Decodable>(_ type: T.Type) throws -> T {
    try JSONDecoder().decode(type, from: JSONEncoder().encode(values))
  }
}

/// The claims of the current access token, read for display and gating only: the app cannot
/// check the token's signature, and your API must verify every token it receives.
public struct AccessTokenClaims: Sendable, Equatable {
  let values: [String: JSONValue]

  /// The identity's id.
  public var subject: String { values["sub"]?.stringValue ?? "" }
  /// With the `permissions` scope: the keys the person holds anywhere in the Environment.
  public var permissions: [String]? { values["permissions"]?.stringArray }
  /// True when `permissions` did not all fit on the token, so a key missing from it is unknown.
  public var permissionsOverflow: Bool { values["permissions_overflow"]?.boolValue ?? false }
  /// The organization the session is inside.
  public var organizationID: String? { values["org_id"]?.stringValue }
  /// The person's roles in that organization, by name.
  public var organizationRoles: [String]? { values["org_roles"]?.stringArray }
  /// With the `permissions` scope, inside an organization: what the person holds there.
  public var organizationPermissions: [String]? { values["org_permissions"]?.stringArray }
  /// True when `organizationPermissions` did not all fit on the token.
  public var organizationPermissionsOverflow: Bool {
    values["org_permissions_overflow"]?.boolValue ?? false
  }

  /// The claims decoded as `type`, for claims the properties above do not name.
  public func decode<T: Decodable>(_ type: T.Type) throws -> T {
    try JSONDecoder().decode(type, from: JSONEncoder().encode(values))
  }
}

/// The session as an app renders it. Read it with `CanopyClient.getSnapshot()`, and again each
/// time `CanopyClient.changes()` says something changed.
public struct SessionSnapshot: Sendable, Equatable {
  /// Where the session stands.
  public enum Status: Sendable, Equatable {
    /// The stored session has not been read yet: until `restoreSession()` or the first call that
    /// needs a token, or a sign-in, settles it. For `CanopyDirectClient`, until `start()` has
    /// traded the stored refresh token.
    case loading
    /// Tokens are held.
    case signedIn
    /// Nobody is signed in.
    case signedOut
  }

  /// Where the session stands.
  public let status: Status
  /// The ID token's claims while signed in, else `nil`.
  public let claims: IDTokenClaims?
  /// The signed-in person while signed in through the Direct API (`CanopyDirectClient`), else
  /// `nil`. A Hosted Login session names the person in `claims` instead.
  public let identity: DirectIdentity?
  /// Why the last sign-in failed or the session ended on its own, or `nil`.
  /// `error.needsSignIn` means show your sign-in button.
  public let error: CanopyError?
}

/// One question about the signed-in person's own permission.
public struct PermissionCheck: Sendable, Hashable {
  /// The permission key, for example `deals.read`.
  public var permission: String
  /// The node to ask at, walking its ancestors. Without one, the question is whether the person
  /// holds the permission anywhere in the Environment.
  public var nodeID: String?

  /// A check of `permission` at `nodeID`, or anywhere without one.
  public init(_ permission: String, nodeID: String? = nil) {
    self.permission = permission
    self.nodeID = nodeID
  }
}

/// What the client knows about one check. Show a gated control only on `allowed`: `loading` and
/// `error` hide it, so nothing appears that the person cannot use.
public enum PermissionState: Sendable, Equatable {
  /// No answer yet.
  case loading
  /// The person holds the permission.
  case allowed
  /// The person does not: the API's denial reason, `not_in_token` when the token's own list said
  /// so, or `signed_out`.
  case denied(reason: String?)
  /// The check failed. It is asked again by the first call after its wait.
  case error(CanopyError)
}

/// An organization the signed-in person belongs to, as the API names it.
public struct Organization: Sendable, Equatable, Identifiable {
  /// A role the person holds at the organization.
  public struct Role: Sendable, Equatable {
    /// The role's id.
    public let id: String
    /// The role's name.
    public let name: String
  }

  /// The organization's id: what `SignInOptions.organization` takes to switch into it.
  public let id: String
  /// Its name.
  public let name: String
  /// Its slug.
  public let slug: String
  /// The roles the person holds at the organization, in effect now.
  public let roles: [Role]
  /// A role held here manages the organization itself.
  public let administers: Bool
  /// The person administers something inside the organization.
  public let portalAccess: Bool
}

/// What the client knows about the person's organizations now.
public enum OrganizationsState: Sendable, Equatable {
  /// Not read yet.
  case loading
  /// Read and held.
  case loaded([Organization])
  /// The read failed. It is asked again by the first call after its wait.
  case error(CanopyError)
}
