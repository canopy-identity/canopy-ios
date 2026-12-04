// GENERATED FILE: do not edit.
//
// Produced by `swift run --package-path Tools generate` from Canopy's published OpenAPI
// document, for the schemas listed in Tools/sources.json. Edit the API, not this file:
// `swift run --package-path Tools generate --check` fails when it is stale, so a hand edit
// is reverted by the next run.
//
// Source: https://canopy-io.com/openapi/portal.json

/// The OpenAPI schema `IdentityPermissionEvaluateDto`.
struct IdentityPermissionEvaluate: Codable, Equatable, Sendable {
  /// Between 1 and 100 checks, each about the caller. More is refused with a 400.
  let checks: [IdentityPermissionCheck]

  enum CodingKeys: String, CodingKey {
    case checks
  }
}

/// The OpenAPI schema `IdentityPermissionCheckDto`.
struct IdentityPermissionCheck: Codable, Equatable, Sendable {
  /// The permission key, for example `deals.read`.
  let permission: String
  /// `node` asks whether the caller holds the permission at `node_id`, walking its ancestors.
  /// `app_wide` asks whether the caller holds it anywhere in the Environment, for UI gating only.
  /// `node` requires `node_id`; `app_wide` forbids it. To check inside the caller's organization,
  /// send `node` with the token's `org_id` as `node_id`.
  let scope: Scope
  /// Required when `scope` is `node`; must be omitted when `scope` is `app_wide`.
  let nodeID: String?

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct Scope: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let node = Scope(rawValue: "node")
    static let appWide = Scope(rawValue: "app_wide")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case permission
    case scope
    case nodeID = "node_id"
  }
}

/// The OpenAPI schema `IdentityPermissionDecisionDto`.
struct IdentityPermissionDecision: Codable, Equatable, Sendable {
  /// Whether the caller holds the permission where the check asked. Decides what a front end shows;
  /// the application's API still authorizes each request.
  let allowed: Bool
  /// Why the check was refused: `NO_ROLE_ASSIGNMENT`, `PERMISSION_NOT_GRANTED`,
  /// `NODE_SCOPE_VIOLATION` (the node is not in this Environment), `ROLE_EXPIRED`,
  /// `ORGANIZATION_MEMBERSHIP_INACTIVE`, `DENIED` (a deny at the node or above it refuses the
  /// permission) or `STAFF_ENTRY_REFUSED` (the node is inside an organization that refuses staff,
  /// and only a role at the Environment root would have allowed it). Null on an allow.
  let denialReason: String?

  enum CodingKeys: String, CodingKey {
    case allowed
    case denialReason = "denial_reason"
  }
}

/// The OpenAPI schema `IdentityOrganizationResponseDto`.
struct IdentityOrganizationResponse: Codable, Equatable, Sendable {
  let id: String
  let name: String
  let slug: String
  /// The roles the identity holds at the organization node, in effect now, by name. Empty for a
  /// member who holds none there.
  let roles: [IdentityOrganizationRole]
  /// Whether a role held here carries `canopy:organization.manage`: the identity administers this
  /// organization and its admin portal opens on it.
  let administers: Bool
  /// Whether the identity administers anything in this organization: `canopy:organization.manage`
  /// or `canopy:roles.manage` at its node, or `canopy:access.manage` or `canopy:structure.manage`
  /// at any node inside it. The admin portal admits on this; `administers` says whether it is the
  /// whole organization.
  let portalAccess: Bool

  enum CodingKeys: String, CodingKey {
    case id
    case name
    case slug
    case roles
    case administers
    case portalAccess = "portal_access"
  }
}

/// The OpenAPI schema `IdentityOrganizationRoleDto`.
struct IdentityOrganizationRole: Codable, Equatable, Sendable {
  let id: String
  let name: String

  enum CodingKeys: String, CodingKey {
    case id
    case name
  }
}

/// The OpenAPI schema `PageMetaDto`.
struct PageMeta: Codable, Equatable, Sendable {
  /// Current page number (1-based)
  let page: Int
  /// Items per page
  let take: Int
  /// Total number of items matching the query
  let itemCount: Int
  /// Total number of pages
  let pageCount: Int
  /// Whether a previous page exists
  let hasPreviousPage: Bool
  /// Whether a next page exists
  let hasNextPage: Bool

  enum CodingKeys: String, CodingKey {
    case page
    case take
    case itemCount = "item_count"
    case pageCount = "page_count"
    case hasPreviousPage = "has_previous_page"
    case hasNextPage = "has_next_page"
  }
}

/// The OpenAPI schema `ErrorResponseDto`.
struct ErrorResponse: Codable, Equatable, Sendable {
  let error: ApiErrorBody

  enum CodingKeys: String, CodingKey {
    case error
  }
}

/// The OpenAPI schema `ApiErrorBodyDto`.
struct ApiErrorBody: Codable, Equatable, Sendable {
  /// HTTP status code.
  let statusCode: Int
  /// Stable, machine-readable error code. Present on every error; branch on this rather than on
  /// `message`.
  let code: String
  /// Human-readable English fallback message.
  let message: String
  /// ISO-8601 timestamp of when the error was produced.
  let timestamp: String
  /// Request path that produced the error.
  let path: String
  /// Request HTTP method.
  let method: String
  /// The request's correlation id, the same value as the `X-Correlation-Id` response header. Quote
  /// it to support: it finds this exact request in Canopy's logs and error reports.
  let correlationID: String?
  /// Field-level validation messages, present only on 400 responses from request-body validation.
  let details: [String]?
  /// Structured detail about the refusal, present only on the errors that carry it; its fields
  /// depend on `code`. For example, a version mismatch (`version_mismatch`, `409`) carries
  /// `current`, the record as the server holds it now, and `attempted_version`, the version the
  /// request sent; a plan limit (`plan_limit_exceeded`, `409`) carries `dimension`, `current_plan`,
  /// `limit`, `used`, `required_plan` and `upgrade_url`; and an identity invitation whose access
  /// window has ended (`invite.window_ended`, `400`) carries `effective_to`. Absent on every error
  /// that carries no detail.
  let data: [String: JSONValue]?

  enum CodingKeys: String, CodingKey {
    case statusCode
    case code
    case message
    case timestamp
    case path
    case method
    case correlationID = "correlation_id"
    case details
    case data
  }
}
