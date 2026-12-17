// GENERATED FILE: do not edit.
//
// Produced by `swift run --package-path Tools generate` from Canopy's published OpenAPI
// document, for the schemas listed in Tools/sources.json and every schema they refer to.
// Edit the API, not this file: `swift run --package-path Tools generate --check` fails when
// it is stale, so a hand edit is reverted by the next run.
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
public struct PageInfo: Codable, Equatable, Sendable {
  /// Current page number (1-based)
  public let page: Int
  /// Items per page
  public let take: Int
  /// Total number of items matching the query
  public let itemCount: Int
  /// Total number of pages
  public let pageCount: Int
  /// Whether a previous page exists
  public let hasPreviousPage: Bool
  /// Whether a next page exists
  public let hasNextPage: Bool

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

/// The OpenAPI schema `IdentityAuthConfigDto`.
public struct DirectAuthConfig: Codable, Equatable, Sendable {
  /// The Environment the publishable key names: the same id an identity access token carries as its
  /// `environment_id` claim, so a page can tell whether a session it holds belongs to this
  /// Environment.
  public let environmentID: String
  /// Whether password (email + password) login is enabled for this Environment.
  public let passwordLoginEnabled: Bool
  /// Whether passwordless email-OTP login is enabled for this Environment.
  public let emailOtpLoginEnabled: Bool
  /// Whether an identity holding a passkey can sign in with it alone (`POST
  /// /v1/identity/auth/login/passkey/options` and `/verify`). A passkey sign-in counts as the
  /// second factor.
  public let passkeyLoginEnabled: Bool
  /// Whether a phone app holding this publishable key can run a passkey ceremony in this
  /// Environment: the key is `native`, a relying party a phone will let the app use resolves (the
  /// Environment's `webauthn_rp_id` once its domain serves the files naming the apps, otherwise its
  /// active custom auth domain), and at least one active OAuth client names an iOS or Android app.
  /// Always `false` for a `web` key. When it is `false`, a passkey ceremony started with a `native`
  /// key answers `403` (`auth.native_passkeys_unavailable`), and a sign-in that requires a second
  /// factor offers none of the person's passkeys.
  public let nativePasskeysAvailable: Bool
  /// Whether single sign-on is a way into this Environment: an active end-user SSO connection is
  /// bound to it, the developer's or an organization's. With this, password and email-OTP login all
  /// off, an email leads nowhere, so a login page offers only its passkey and provider buttons.
  public let ssoLoginEnabled: Bool
  /// The social providers this Environment offers, in the order to show them: Google, GitHub,
  /// Microsoft and Apple, then custom providers by display name. Empty when none is enabled. An
  /// organization's policy may still refuse one for its members.
  public let socialProviders: [SocialProvider]
  /// Whether self-signup (public registration) is enabled.
  public let allowSelfSignup: Bool
  /// Whether a self-signup creates an organization for the new identity and makes them its first
  /// member, so the first session after verification already carries `org_id` and `org_roles`.
  public let organizationsCreateOnSignup: Bool
  /// Whether this Environment refuses a session to an identity that belongs to no organization
  /// (`403 auth.organization_membership_required`), so a sign-in screen can explain the refusal
  /// rather than treat it as a wrong password.
  public let organizationsMembershipRequired: Bool
  /// Whether login requires a CAPTCHA token.
  public let requireCaptchaLogin: Bool
  /// Whether self-signup requires a CAPTCHA token.
  public let requireCaptchaSignup: Bool
  /// The origin this Environment's auth-email links point at, or null when they land on Canopy's
  /// hosted pages. A consumer rendering its own auth screens can confirm at boot that links will
  /// reach it, at /verify-email, /reset-password and /accept-invite.
  public let authLinksBaseURL: String?
  /// How many days a device is remembered after a second-factor challenge answered with
  /// `remember_device: true`, so that browser is not challenged again. 0 means this Environment
  /// does not remember devices: `remember_device` is accepted and does nothing, so offer the choice
  /// only when this is above 0. Set under Authentication → MFA in the Console.
  public let mfaTrustedDeviceDays: Int
  /// The password rules this Environment enforces, for rendering signup and reset forms accurately.
  public let passwordPolicy: PasswordPolicy
  /// The Environment's branding, defaults filled in, so a consumer rendering its own sign-in
  /// screens and the organization admin portal show the same name, logo, and color as the hosted
  /// pages.
  public let branding: DirectAuthBranding
  /// The questions a sign-up form asks, in order: `email` and `password`, `first_name` and
  /// `last_name` where the Environment asks them, and each field of the customer's own the person
  /// may see, with its type, whether it is required and its settings. A field kept to
  /// administrators (`person_can_see: false`) is left out. The list's built-in fields alone on a
  /// plan without hosted page customization. A field's `label`, `help_text`, `pattern_message` and
  /// choice labels here are the field's own wording; `GET /v1/identity/auth/config/text` returns
  /// them in a language under `signupFields.<key>.`.
  public let signupFields: [SignupField]
  /// What to call the product in a sentence: `branding.product_name`, or the Application's name
  /// when none is set, as Canopy's emails do.
  public let productDisplayName: String
  /// The languages this Environment offers its end users, as lower-case tags (`en`, `pt-br`), in
  /// the order the catalogue lists them. Always includes `default_language`. A form asks `GET
  /// /v1/identity/auth/config/text` for one of these.
  public let languages: [String]
  /// The language to show when the reader's own is not offered. Always one of `languages`.
  public let defaultLanguage: String

  enum CodingKeys: String, CodingKey {
    case environmentID = "environment_id"
    case passwordLoginEnabled = "password_login_enabled"
    case emailOtpLoginEnabled = "email_otp_login_enabled"
    case passkeyLoginEnabled = "passkey_login_enabled"
    case nativePasskeysAvailable = "native_passkeys_available"
    case ssoLoginEnabled = "sso_login_enabled"
    case socialProviders = "social_providers"
    case allowSelfSignup = "allow_self_signup"
    case organizationsCreateOnSignup = "organizations_create_on_signup"
    case organizationsMembershipRequired = "organizations_membership_required"
    case requireCaptchaLogin = "require_captcha_login"
    case requireCaptchaSignup = "require_captcha_signup"
    case authLinksBaseURL = "auth_links_base_url"
    case mfaTrustedDeviceDays = "mfa_trusted_device_days"
    case passwordPolicy = "password_policy"
    case branding
    case signupFields = "signup_fields"
    case productDisplayName = "product_display_name"
    case languages
    case defaultLanguage = "default_language"
  }
}

/// The OpenAPI schema `IdentityAuthTextDto`.
public struct DirectAuthText: Codable, Equatable, Sendable {
  /// The language the text is in: the one asked for when the Environment offers it, else the
  /// Environment's default language.
  public let language: String
  /// Which way the language runs, for the form's `dir`: `rtl` for Arabic and Hebrew, `ltr` for the
  /// rest.
  public let direction: Direction
  /// Each text of the form's screens, by the key the hosted pages read it under, with the
  /// customer's own wording laid over it where the plan carries hosted page customization. The
  /// `sign-in` form: the sign-in, sign-up, password, emailed code, passkey, second-factor
  /// challenge, factor enrollment and recovery codes, email verification, forgotten and reset
  /// password, and invitation screens, and the form's own screen that takes an emailed verification
  /// code under `authHosted.formVerify.*`. The `account` form: the security overview, account
  /// changes, adding and removing a factor and regenerating recovery codes, and the form's own
  /// screen that confirms a new email address with an emailed code under
  /// `authHosted.formEmailChange.*`. Placeholders such as `{{email}}` are left in for the form to
  /// fill.
  public let texts: [String: String]
  /// The sentence to show for each refusal a sign-in can carry, by its error `code`: the `code` of
  /// an API refusal, and the `error` a social sign-in's return URL carries. A code not listed reads
  /// `texts["authHosted.common.genericError"]`.
  public let refusals: [String: String]

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct Direction: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `ltr`.
    public static let ltr = Direction(rawValue: "ltr")
    /// `rtl`.
    public static let rtl = Direction(rawValue: "rtl")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case language
    case direction
    case texts
    case refusals
  }
}

/// The OpenAPI schema `IdentityAuthCssDto`.
public struct DirectAuthCSS: Codable, Equatable, Sendable {
  /// The class the form's root element carries. Every rule in `css` is held to that element and
  /// what stands inside it. The root element also takes `dir` from the text read and `data-page`
  /// naming the screen it shows, as the hosted pages' root does.
  public let rootClass: String
  /// The whole stylesheet the form wears, in this order: the `@font-face` rules for the
  /// Environment's fonts, the hosted pages' own stylesheet in the cascade layer `hp`, the
  /// Environment's brand tokens on the root element (with the dark look's under `@media
  /// (prefers-color-scheme: dark)` when its color scheme follows the device), and last its custom
  /// CSS, compiled for its color scheme as the hosted pages wear it. Every rule is held to the root
  /// element: a rule written for `body`, `html` or `:root` styles the root itself, every other rule
  /// only what stands inside it, and only `@font-face` and `@keyframes`, which define by name,
  /// stand outside it. An at-rule in the custom CSS that would reach past the root (`@page`,
  /// `@scope`, `@property`, and every other at-rule but `@media`, `@supports`, `@layer`,
  /// `@container`, `@starting-style` and `@keyframes`) is left out, and custom CSS that does not
  /// pass the checks the Branding page applies is left out whole. On a plan without hosted page
  /// customization: the default look in the Environment's primary and background colors, and no
  /// custom CSS.
  public let css: String

  enum CodingKeys: String, CodingKey {
    case rootClass = "root_class"
    case css
  }
}

/// The OpenAPI schema `IdentityAuthThemeDto`.
public struct DirectAuthTheme: Codable, Equatable, Sendable {
  /// Which look the form wears: `light`, `dark`, or `system` to follow the device's appearance.
  public let colorScheme: ColorScheme
  /// The light look's colors, answered whichever look the form wears.
  public let light: DirectAuthThemeColors
  /// The dark look's colors, answered whichever look the form wears.
  public let dark: DirectAuthThemeColors
  /// The `radius` the API sends.
  public let radius: DirectAuthThemeRadius
  /// The `card` the API sends.
  public let card: DirectAuthThemeCard
  /// The `fonts` the API sends.
  public let fonts: DirectAuthThemeFonts
  /// The logo and product name above the heading, or null when neither is shown.
  public let brand: DirectAuthThemeBrand?
  /// The hosted pages' fixed measures, the same for every Environment: sizes and spacing in CSS px
  /// (one point on iOS, one dp on Android, one logical pixel in Flutter), letter spacing in em,
  /// weights and line heights as numbers.
  public let metrics: DirectAuthThemeMetrics

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct ColorScheme: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `light`.
    public static let light = ColorScheme(rawValue: "light")
    /// `dark`.
    public static let dark = ColorScheme(rawValue: "dark")
    /// `system`.
    public static let system = ColorScheme(rawValue: "system")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case colorScheme = "color_scheme"
    case light
    case dark
    case radius
    case card
    case fonts
    case brand
    case metrics
  }
}

/// The OpenAPI schema `CaptchaChallengeResponseDto`.
struct CaptchaChallengeResponse: Codable, Equatable, Sendable {
  let parameters: CaptchaChallengeParameters
  /// Canopy's signature over `parameters`
  let signature: String

  enum CodingKeys: String, CodingKey {
    case parameters
    case signature
  }
}

/// The OpenAPI schema `IdentityLoginDto`.
struct IdentityLogin: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) the developer embedded in their app. It names the
  /// Environment this login targets.
  let publishableKey: String
  /// Identity email address
  let email: String
  /// Identity password
  let password: String
  /// The solved CAPTCHA from `<canopy-captcha>` (its `token`). Required only when the Environment
  /// has login CAPTCHA enabled (`login_require_captcha`).
  let captchaToken: String?
  /// The organization (id) the session should start in, for a tenanted sign-in where the app
  /// already knows which organization the person is entering. It is entered as on Hosted Login: by
  /// a member, or by staff (an identity holding a role at the Environment root) while the
  /// organization allows staff. Anyone else is refused with `403 organization.not_a_member` once
  /// the credentials are proven, and so is an id that names no organization of this Environment;
  /// staff an organization refuses get `403 organization.staff_entry_refused`. The organization's
  /// policy (its sign-in methods, MFA) applies to this login. Without it, the session starts in the
  /// identity's only organization or the first one it joined.
  let organization: String?
  /// The `trusted_device_token` a second-factor challenge answered with `remember_device: true`
  /// returned in its body. Presenting it for the device it was issued to skips the second factor
  /// until it expires. Read only when the session is delivered in the body: from a trusted backend
  /// (BFF) that authenticates with a secret `X-API-Key`, or from an installed app with a `native`
  /// publishable key. A browser never sends it: for it the device rides in the httpOnly
  /// `ca_identity_mfa_trusted_device` cookie, and a body token is ignored.
  let trustedDeviceToken: String?

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case email
    case password
    case captchaToken = "captcha_token"
    case organization
    case trustedDeviceToken = "trusted_device_token"
  }
}

/// The OpenAPI schema `IdentityLoginResponseDto`.
struct IdentityLoginResponse: Codable, Equatable, Sendable {
  /// True when the env requires MFA and the identity has ≥ 1 enrolled factor. The client must POST
  /// one of `/v1/identity/auth/mfa/challenge/*` with the supplied `mfa_challenge.challenge_token`
  /// to mint a session.
  let requiresMfaChallenge: Bool
  let expiresIn: Int
  let identity: DirectIdentity
  let accessToken: String?
  let tokenType: String?
  /// Refresh token — present ONLY for trusted backend (BFF) callers that authenticate the request
  /// with a secret `X-API-Key` scoped to this environment. Browser callers never receive it here;
  /// for them it rides exclusively in the httpOnly `ca_identity_refresh_token` cookie.
  let refreshToken: String?
  /// Present when the challenge was answered with `remember_device: true`: whether this device is
  /// now remembered. False when the Environment does not remember devices
  /// (`mfa_trusted_device_days` is 0 in `GET /v1/identity/auth/config`), in which case nothing was
  /// stored and the next sign-in is challenged again.
  let deviceRemembered: Bool?
  /// The remembered device's token, present only when the session is delivered in the body (a
  /// trusted backend (BFF) with a secret `X-API-Key`, or an installed app with a `native`
  /// publishable key), in place of the httpOnly `ca_identity_mfa_trusted_device` cookie a browser
  /// receives. Keep it beside the refresh token (a backend in its own first-party cookie, an app in
  /// its own secure storage) and send it back as `trusted_device_token` on `login`,
  /// `login/email-otp/verify`, `login/passkey/verify` and `sso/authenticate` to skip the second
  /// factor on that device.
  let trustedDeviceToken: String?
  /// When the remembered device's token stops being honoured. Present with `trusted_device_token`.
  let trustedDeviceExpiresAt: String?
  let mfaChallenge: IdentityMfaChallengePrompt?
  /// True when the env requires MFA, the identity has not yet enrolled a factor, and the per-env
  /// grace timer has time on it. Session is fully issued; the client should nudge the user to
  /// enroll a factor before `grace_expires_at`.
  let mfaEnrollmentPending: Bool?
  /// Wall-clock deadline by which the identity must enroll a factor; after this, login issues no
  /// session and answers `requires_mfa_enrollment` with an enrollment token instead.
  let graceExpiresAt: String?
  /// True when the env requires MFA, the identity has no factor, and grace is unavailable/expired.
  /// No session is issued — the client must enroll a first factor via `login/mfa-enroll/*` with
  /// `mfa_enrollment.enrollment_token`.
  let requiresMfaEnrollment: Bool?
  let mfaEnrollment: IdentityMfaEnrollmentPrompt?
  /// True when every factor has cleared but the person has not answered a field the Environment's
  /// sign-up fields require. No session is issued: send `profile_completion.completion_token` and
  /// the answers to `POST /v1/identity/auth/login/profile` to receive it.
  let requiresProfileCompletion: Bool?
  /// Present with `requires_profile_completion`: the token that finishes the sign-in and the fields
  /// to ask.
  let profileCompletion: IdentityProfileCompletionPrompt?
  /// One-time recovery codes, returned ONLY when this response completes a FIRST-factor enrollment.
  /// Shown once — the client must surface them for the user to save.
  let recoveryCodes: [String]?

  enum CodingKeys: String, CodingKey {
    case requiresMfaChallenge = "requires_mfa_challenge"
    case expiresIn = "expires_in"
    case identity
    case accessToken = "access_token"
    case tokenType = "token_type"
    case refreshToken = "refresh_token"
    case deviceRemembered = "device_remembered"
    case trustedDeviceToken = "trusted_device_token"
    case trustedDeviceExpiresAt = "trusted_device_expires_at"
    case mfaChallenge = "mfa_challenge"
    case mfaEnrollmentPending = "mfa_enrollment_pending"
    case graceExpiresAt = "grace_expires_at"
    case requiresMfaEnrollment = "requires_mfa_enrollment"
    case mfaEnrollment = "mfa_enrollment"
    case requiresProfileCompletion = "requires_profile_completion"
    case profileCompletion = "profile_completion"
    case recoveryCodes = "recovery_codes"
  }
}

/// The OpenAPI schema `IdentityLoginSsoRecoveryDto`.
struct IdentityLoginSsoRecovery: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) the developer embedded in their app. It names the
  /// Environment this login targets.
  let publishableKey: String
  /// Identity email address
  let email: String
  /// One of the organization's SSO recovery codes. Dashes and case are normalised server-side.
  let code: String

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case email
    case code
  }
}

/// The OpenAPI schema `IdentityEmailOtpStartDto`.
struct IdentityEmailOtpStart: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) naming the Environment this login targets.
  let publishableKey: String
  /// Identity email address
  let email: String
  /// The solved CAPTCHA from `<canopy-captcha>` (its `token`). Required when the Environment has
  /// `login_require_captcha` enabled: requesting a login code is a login attempt and is gated by
  /// the same per-env CAPTCHA policy as password login.
  let captchaToken: String?
  /// The language the form asking is shown in, as a language tag (`fr`, `fr-CA`, `pt-BR`). The
  /// email this request sends is written in it when the Environment offers it, or offers the
  /// language a variety of it reads (`fr-CA` reads `fr`); otherwise in the person's own stored
  /// language, then the request's `Accept-Language`, then the Environment's default language, as on
  /// the hosted pages. Omitted, the email is written in the person's stored language, else the
  /// Environment's default.
  let language: String?

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case email
    case captchaToken = "captcha_token"
    case language
  }
}

/// The OpenAPI schema `MessageResponseDto`.
struct MessageResponse: Codable, Equatable, Sendable {
  let message: String

  enum CodingKeys: String, CodingKey {
    case message
  }
}

/// The OpenAPI schema `IdentityEmailOtpVerifyDto`.
struct IdentityEmailOtpVerify: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) naming the Environment this login targets.
  let publishableKey: String
  /// Identity email address
  let email: String
  /// The 6-digit login code from the email
  let code: String
  /// The organization (id) the session should start in, for a tenanted sign-in where the app
  /// already knows which organization the person is entering. It is entered as on Hosted Login: by
  /// a member, or by staff (an identity holding a role at the Environment root) while the
  /// organization allows staff. Anyone else is refused with `403 organization.not_a_member` once
  /// the credentials are proven, and so is an id that names no organization of this Environment;
  /// staff an organization refuses get `403 organization.staff_entry_refused`. The organization's
  /// policy (its sign-in methods, MFA) applies to this login. Without it, the session starts in the
  /// identity's only organization or the first one it joined.
  let organization: String?
  /// The `trusted_device_token` a second-factor challenge answered with `remember_device: true`
  /// returned in its body. Presenting it for the device it was issued to skips the second factor
  /// until it expires. Read only when the session is delivered in the body: from a trusted backend
  /// (BFF) that authenticates with a secret `X-API-Key`, or from an installed app with a `native`
  /// publishable key. A browser never sends it: for it the device rides in the httpOnly
  /// `ca_identity_mfa_trusted_device` cookie, and a body token is ignored.
  let trustedDeviceToken: String?

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case email
    case code
    case organization
    case trustedDeviceToken = "trusted_device_token"
  }
}

/// The OpenAPI schema `IdentityLoginMfaEnrollTotpVerifyDto`.
struct IdentityLoginMfaEnrollTotpVerify: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) naming the Environment this login targets.
  let publishableKey: String
  /// The sealed enrollment_token from the login `mfa_enrollment` continuation.
  let enrollmentToken: String
  /// The 6-digit code from the authenticator app.
  let code: String
  /// User-facing nickname for the factor (default "Authenticator app").
  let label: String?

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case enrollmentToken = "enrollment_token"
    case code
    case label
  }
}

/// The OpenAPI schema `IdentityLoginProfileDto`.
struct IdentityLoginProfile: Codable, Equatable, Sendable {
  /// The `profile_completion.completion_token` the sign-in answered with.
  let completionToken: String
  /// First name. Taken only where the held sign-in listed `first_name`; sent otherwise, it is
  /// refused with `400 auth.signup_fields_invalid`.
  let firstName: String?
  /// Last name. Taken only where the held sign-in listed `last_name`; sent otherwise, it is refused
  /// with `400 auth.signup_fields_invalid`.
  let lastName: String?
  /// The answers to the fields of your own the held sign-in listed, each under its field's key:
  /// text for a short text or long text field, a choice's `value` for a dropdown, a number for a
  /// number field, and `true` for a checkbox. An answer to a field it did not list is refused with
  /// `400 auth.signup_fields_invalid` (`not_asked`).
  let profile: [String: JSONValue]?

  enum CodingKeys: String, CodingKey {
    case completionToken = "completion_token"
    case firstName = "first_name"
    case lastName = "last_name"
    case profile
  }
}

/// The OpenAPI schema `RefreshTokenDto`.
struct RefreshToken: Codable, Equatable, Sendable {
  /// Refresh token for backend (BFF) callers that hold the session server-side instead of in the
  /// httpOnly cookie. Omit for browser callers — the token is read from the cookie. Requires a
  /// matching secret `X-API-Key` to have the rotated token returned in the body.
  let refreshToken: String?

  enum CodingKeys: String, CodingKey {
    case refreshToken = "refresh_token"
  }
}

/// The OpenAPI schema `IdentityRefreshResponseDto`.
struct IdentityRefreshResponse: Codable, Equatable, Sendable {
  let accessToken: String
  let tokenType: String
  let expiresIn: Int
  /// Rotated refresh token — present ONLY for trusted backend (BFF) callers that authenticate the
  /// request with a secret `X-API-Key` scoped to this environment. Browser callers never receive it
  /// here; for them it rides exclusively in the httpOnly `ca_identity_refresh_token` cookie.
  let refreshToken: String?
  let identity: DirectIdentity

  enum CodingKeys: String, CodingKey {
    case accessToken = "access_token"
    case tokenType = "token_type"
    case expiresIn = "expires_in"
    case refreshToken = "refresh_token"
    case identity
  }
}

/// The OpenAPI schema `SwitchOrganizationDto`.
struct SwitchOrganization: Codable, Equatable, Sendable {
  /// The organization to act in next. Must be one the session's identity belongs to.
  let orgID: String
  /// Refresh token, for callers that hold the session themselves instead of in the httpOnly cookie:
  /// an installed app with a `native` key, or a backend (BFF). Omit for browser callers: the token
  /// is read from the cookie.
  let refreshToken: String?

  enum CodingKeys: String, CodingKey {
    case orgID = "org_id"
    case refreshToken = "refresh_token"
  }
}

/// The OpenAPI schema `IdentityOrganizationSwitchResponseDto`.
struct IdentityOrganizationSwitchResponse: Codable, Equatable, Sendable {
  /// True when the target organization requires MFA and the session has not yet presented a factor.
  /// Complete `mfa_challenge` to receive the session in the target organization.
  let requiresMfaChallenge: Bool
  let expiresIn: Int
  let accessToken: String?
  let tokenType: String?
  /// Rotated refresh token — present ONLY for trusted backend (BFF) callers that authenticate the
  /// request with a secret `X-API-Key` scoped to this environment. Browser callers never receive it
  /// here; for them it rides exclusively in the httpOnly `ca_identity_refresh_token` cookie.
  let refreshToken: String?
  let mfaChallenge: IdentityMfaChallengePrompt?
  /// True when the target organization requires MFA, the identity has no factor, and its grace
  /// window still has time on it. The session is issued in the target organization; nudge the
  /// person to enroll before `grace_expires_at`. Once the window has passed, the switch is refused
  /// with `organization.mfa_enrollment_required` and the person enrolls from the session they
  /// already hold.
  let mfaEnrollmentPending: Bool?
  let graceExpiresAt: String?

  enum CodingKeys: String, CodingKey {
    case requiresMfaChallenge = "requires_mfa_challenge"
    case expiresIn = "expires_in"
    case accessToken = "access_token"
    case tokenType = "token_type"
    case refreshToken = "refresh_token"
    case mfaChallenge = "mfa_challenge"
    case mfaEnrollmentPending = "mfa_enrollment_pending"
    case graceExpiresAt = "grace_expires_at"
  }
}

/// The OpenAPI schema `IdentityLogoutDto`.
struct IdentityLogout: Codable, Equatable, Sendable {
  /// The refresh token of the session to end, for callers that hold it themselves (a backend proxy,
  /// or a native app whose publishable key delivers it in the body). Omit for browser callers,
  /// whose token is read from the cookie. Without an access token, the refresh token alone ends its
  /// own session. With an access token and neither refresh token, every session of the identity is
  /// revoked.
  let refreshToken: String?

  enum CodingKeys: String, CodingKey {
    case refreshToken = "refresh_token"
  }
}

/// The OpenAPI schema `IdentityVerifyEmailDto`.
struct IdentityVerifyEmail: Codable, Equatable, Sendable {
  /// Email verification token
  let token: String

  enum CodingKeys: String, CodingKey {
    case token
  }
}

/// The OpenAPI schema `IdentityVerifyEmailLinkStateDto`.
public struct EmailVerificationLink: Codable, Equatable, Sendable {
  /// `valid`: the link verifies its address when spent. `verified`: the address is already
  /// verified, by this link or another way. `invalid`: no link was issued with this token.
  /// `expired`: the link is past its 24 hours; `POST verify-email/resend-link` mails a new one.
  /// `replaced`: a newer verification email replaced it; the newest link works, or `POST
  /// verify-email/resend-link` mails a new one.
  public let state: State

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct State: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `valid`.
    public static let valid = State(rawValue: "valid")
    /// `verified`.
    public static let verified = State(rawValue: "verified")
    /// `invalid`.
    public static let invalid = State(rawValue: "invalid")
    /// `expired`.
    public static let expired = State(rawValue: "expired")
    /// `replaced`.
    public static let replaced = State(rawValue: "replaced")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case state
  }
}

/// The OpenAPI schema `IdentityResendVerificationLinkDto`.
struct IdentityResendVerificationLink: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) the developer embedded in their app. It names the
  /// Environment whose links the new one follows.
  let publishableKey: String
  /// The token of the expired or replaced verification link the person opened.
  let token: String
  /// The language the form asking is shown in, as a language tag (`fr`, `fr-CA`, `pt-BR`). The
  /// email this request sends is written in it when the Environment offers it, or offers the
  /// language a variety of it reads (`fr-CA` reads `fr`); otherwise in the person's own stored
  /// language, then the request's `Accept-Language`, then the Environment's default language, as on
  /// the hosted pages. Omitted, the email is written in the person's stored language, else the
  /// Environment's default.
  let language: String?

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case token
    case language
  }
}

/// The OpenAPI schema `IdentityVerifyEmailCodeDto`.
struct IdentityVerifyEmailCode: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) — names the Environment the identity registered into.
  let publishableKey: String
  /// The email address being verified
  let email: String
  /// The 6-digit verification code from the email
  let code: String

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case email
    case code
  }
}

/// The OpenAPI schema `IdentityResendVerificationDto`.
struct IdentityResendVerification: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) the developer embedded in their app. It identifies the
  /// tenant the end user belongs to.
  let publishableKey: String
  /// Identity email address
  let email: String
  /// The language the form asking is shown in, as a language tag (`fr`, `fr-CA`, `pt-BR`). The
  /// email this request sends is written in it when the Environment offers it, or offers the
  /// language a variety of it reads (`fr-CA` reads `fr`); otherwise in the person's own stored
  /// language, then the request's `Accept-Language`, then the Environment's default language, as on
  /// the hosted pages. Omitted, the email is written in the person's stored language, else the
  /// Environment's default.
  let language: String?

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case email
    case language
  }
}

/// The OpenAPI schema `IdentityRegisterDto`.
struct IdentityRegister: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) the developer embedded in their app. It identifies the
  /// Environment the new identity is registered into.
  let publishableKey: String
  /// Identity email address
  let email: String
  /// Password. 8-64 characters. No composition rules — NIST SP 800-63B aligned. A HaveIBeenPwned
  /// breach check runs server-side. The effective policy is published on `GET
  /// /v1/identity/auth/config`, so a client can state the rules before submit rather than after.
  let password: String
  /// First name. Taken only where the Environment's sign-up fields hold `first_name`, and required
  /// where the list marks it required; sent where the list does not hold it, it is refused with
  /// `400 auth.signup_fields_invalid`.
  let firstName: String?
  /// Last name. Taken only where the Environment's sign-up fields hold `last_name`, and required
  /// where the list marks it required; sent where the list does not hold it, it is refused with
  /// `400 auth.signup_fields_invalid`.
  let lastName: String?
  /// The person's answers to the Environment's own sign-up fields, each under its field's key: text
  /// for a short text or long text field, a choice's `value` for a dropdown, a number for a number
  /// field, and `true` or `false` for a checkbox. Only the fields the person is asked are taken
  /// (`signup_fields` of `GET /v1/identity/auth/config`, without those whose `person_can_see` is
  /// false). A required field left out or empty, an answer its field refuses and a key the person
  /// is not asked are refused together with `400 auth.signup_fields_invalid`: `error.data.fields`
  /// holds one entry for each, with its `key`, a `code` (`required`, `not_asked`, `not_text`,
  /// `not_a_number`, `not_a_boolean`, `not_a_choice`, `too_long` with `max_length`, `too_low` with
  /// `min`, `too_high` with `max`, `not_one_line`, `pattern`) and a `message`.
  let profile: [String: JSONValue]?
  /// The solved CAPTCHA from `<canopy-captcha>` on the signup page (its `token`). Required only
  /// when the target Environment has `settings.self_signup_require_captcha` enabled; Canopy
  /// verifies it and accepts each one once.
  let captchaToken: String?
  /// The language the form asking is shown in, as a language tag (`fr`, `fr-CA`, `pt-BR`). A new
  /// identity keeps it as its own language, and the verification email is written in it, when the
  /// Environment offers it, or offers the language a variety of it reads (`fr-CA` reads `fr`);
  /// otherwise the request's `Accept-Language`, then the Environment's default language, as a
  /// hosted sign-up does. Omitted, the new identity has no language of its own and its emails are
  /// written in the Environment's default.
  let language: String?

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case email
    case password
    case firstName = "first_name"
    case lastName = "last_name"
    case profile
    case captchaToken = "captcha_token"
    case language
  }
}

/// The OpenAPI schema `IdentityForgotPasswordDto`.
struct IdentityForgotPassword: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) the developer embedded in their app. It identifies the
  /// tenant the end user belongs to.
  let publishableKey: String
  /// Identity email address
  let email: String
  /// The language the form asking is shown in, as a language tag (`fr`, `fr-CA`, `pt-BR`). The
  /// email this request sends is written in it when the Environment offers it, or offers the
  /// language a variety of it reads (`fr-CA` reads `fr`); otherwise in the person's own stored
  /// language, then the request's `Accept-Language`, then the Environment's default language, as on
  /// the hosted pages. Omitted, the email is written in the person's stored language, else the
  /// Environment's default.
  let language: String?

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case email
    case language
  }
}

/// The OpenAPI schema `IdentityResetPasswordCodeDto`.
struct IdentityResetPasswordCode: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) — names the Environment the identity belongs to.
  let publishableKey: String
  /// The identity's email address
  let email: String
  /// The 6-digit reset code from the email
  let code: String
  /// New password. 8-64 characters. No composition rules — NIST SP 800-63B aligned. A
  /// HaveIBeenPwned breach check runs server-side. The effective policy is published on `GET
  /// /v1/identity/auth/config`, so a client can state the rules before submit rather than after.
  let password: String

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case email
    case code
    case password
  }
}

/// The OpenAPI schema `IdentityResetPasswordDto`.
struct IdentityResetPassword: Codable, Equatable, Sendable {
  /// Password reset token
  let token: String
  /// New password. 8-64 characters. No composition rules — NIST SP 800-63B aligned. A
  /// HaveIBeenPwned breach check runs server-side. The effective policy is published on `GET
  /// /v1/identity/auth/config`, so a client can state the rules before submit rather than after.
  let password: String

  enum CodingKeys: String, CodingKey {
    case token
    case password
  }
}

/// The OpenAPI schema `IdentityResetPasswordCheckDto`.
struct IdentityResetPasswordCheck: Codable, Equatable, Sendable {
  /// The password reset token from the emailed link. It is read, never spent.
  let token: String

  enum CodingKeys: String, CodingKey {
    case token
  }
}

/// The OpenAPI schema `IdentityResetPasswordLinkStateDto`.
public struct PasswordResetLink: Codable, Equatable, Sendable {
  /// `valid`: the link sets a new password when spent. `invalid`: no link was issued with this
  /// token. `expired`: the link is past its hour. `used`: a completed reset spent it. `replaced`: a
  /// newer reset email replaced it. Every state but `valid` means asking for a new reset email.
  public let state: State

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct State: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `valid`.
    public static let valid = State(rawValue: "valid")
    /// `invalid`.
    public static let invalid = State(rawValue: "invalid")
    /// `expired`.
    public static let expired = State(rawValue: "expired")
    /// `used`.
    public static let used = State(rawValue: "used")
    /// `replaced`.
    public static let replaced = State(rawValue: "replaced")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case state
  }
}

/// The OpenAPI schema `IdentityChangePasswordDto`.
struct IdentityChangePassword: Codable, Equatable, Sendable {
  /// Current password
  let currentPassword: String
  /// New password. 8-64 characters. No composition rules — NIST SP 800-63B aligned. A
  /// HaveIBeenPwned breach check runs server-side. The effective policy is published on `GET
  /// /v1/identity/auth/config`, so a client can state the rules before submit rather than after.
  let newPassword: String

  enum CodingKeys: String, CodingKey {
    case currentPassword = "current_password"
    case newPassword = "new_password"
  }
}

/// The OpenAPI schema `IdentitySetPasswordDto`.
struct IdentitySetPassword: Codable, Equatable, Sendable {
  /// The password to set. 8-64 characters. No composition rules — NIST SP 800-63B aligned. A
  /// HaveIBeenPwned breach check runs server-side. The effective policy is published on `GET
  /// /v1/identity/auth/config`, so a client can state the rules before submit rather than after.
  let newPassword: String

  enum CodingKeys: String, CodingKey {
    case newPassword = "new_password"
  }
}

/// The OpenAPI schema `IdentityRequestEmailChangeDto`.
struct IdentityRequestEmailChange: Codable, Equatable, Sendable {
  /// The new email address to move the account to
  let newEmail: String
  /// Current password — required to re-authenticate the session for password identities. Omit for
  /// passwordless/SSO identities (no local password).
  let currentPassword: String?
  /// The language the form asking is shown in, as a language tag (`fr`, `fr-CA`, `pt-BR`). The
  /// email this request sends is written in it when the Environment offers it, or offers the
  /// language a variety of it reads (`fr-CA` reads `fr`); otherwise in the person's own stored
  /// language, then the request's `Accept-Language`, then the Environment's default language, as on
  /// the hosted pages. Omitted, the email is written in the person's stored language, else the
  /// Environment's default.
  let language: String?

  enum CodingKeys: String, CodingKey {
    case newEmail = "new_email"
    case currentPassword = "current_password"
    case language
  }
}

/// The OpenAPI schema `IdentityConfirmEmailChangeDto`.
struct IdentityConfirmEmailChange: Codable, Equatable, Sendable {
  /// The 6-digit confirmation code sent to the new email
  let code: String

  enum CodingKeys: String, CodingKey {
    case code
  }
}

/// The OpenAPI schema `IdentityProfileDto`.
public struct AccountProfile: Codable, Equatable, Sendable {
  /// The `id` the API sends.
  public let id: String
  /// The `email` the API sends.
  public let email: String
  /// The `first_name` the API sends.
  public let firstName: String
  /// The `last_name` the API sends.
  public let lastName: String
  /// The `avatar_url` the API sends.
  public let avatarURL: String?
  /// The `email_verified` the API sends.
  public let emailVerified: Bool
  /// Whether the identity has a password. Decides the step-up proof when it holds no second factor:
  /// `password` when true, `email_code` when false.
  public let hasPassword: Bool
  /// Whether the identity's address is managed by its identity provider, so it cannot be changed
  /// here. When true, leave out any way to change email.
  public let emailManagedBySso: Bool
  /// Whether the identity's name comes from its organization's single sign-on or directory sync, so
  /// it cannot be changed here. When true, show the name without a way to edit it.
  public let nameManaged: Bool
  /// The identity's answers to the Environment's sign-up fields it may see, each under its field's
  /// key: text for a short text or long text field, a choice's `value` for a dropdown, a number for
  /// a number field, and `true` or `false` for a checkbox. A field with no answer is left out, and
  /// so is a field whose `person_can_see` is false. `{}` when there are none.
  public let profile: [String: SignupAnswer]
  /// The profile's version. Send it as `If-Match` on `PATCH /v1/identity/auth/me`.
  public let version: Int
  /// The `created_at` the API sends.
  public let createdAt: String

  enum CodingKeys: String, CodingKey {
    case id
    case email
    case firstName = "first_name"
    case lastName = "last_name"
    case avatarURL = "avatar_url"
    case emailVerified = "email_verified"
    case hasPassword = "has_password"
    case emailManagedBySso = "email_managed_by_sso"
    case nameManaged = "name_managed"
    case profile
    case version
    case createdAt = "created_at"
  }
}

/// The OpenAPI schema `IdentityUpdateProfileDto`.
struct IdentityUpdateProfile: Codable, Equatable, Sendable {
  /// The new first name, trimmed. Leave it out to keep the current one. Empty, or `null`, clears it
  /// unless the Environment's sign-up fields hold `first_name` as required; refused `required`
  /// then, and `too_long` over the limit, with `400 auth.signup_fields_invalid`.
  let firstName: String?
  /// The new last name, trimmed. Leave it out to keep the current one. Empty, or `null`, clears it
  /// unless the Environment's sign-up fields hold `last_name` as required; refused `required` then,
  /// and `too_long` over the limit, with `400 auth.signup_fields_invalid`.
  let lastName: String?
  /// Answers to change, each under its field's key; an answer not named stays as it is. Text for a
  /// short text or long text field, a choice's `value` for a dropdown, a number for a number field,
  /// and `true` or `false` for a checkbox. `null`, or text of only spaces, takes an optional answer
  /// away; a required one cannot be taken away, and a required checkbox cannot be unticked
  /// (`required`). A field whose `person_can_edit` is false is refused `not_editable`, and a key
  /// that is no field the person may see is refused `not_asked`, with `400
  /// auth.signup_fields_invalid`.
  let profile: [String: SignupAnswer?]?

  enum CodingKeys: String, CodingKey {
    case firstName = "first_name"
    case lastName = "last_name"
    case profile
  }
}

/// The OpenAPI schema `IdentitySecurityOverviewDto`.
public struct AccountSecurity: Codable, Equatable, Sendable {
  /// Whether two-step verification is on: the identity holds a factor that counts as a second
  /// factor in this Environment.
  public let twoStepEnabled: Bool
  /// How many unused recovery codes the identity has left.
  public let recoveryCodesRemaining: Int
  /// Whether a second factor may be added here: one is accepted for this identity and the allowed
  /// factors leave a kind to add. Equal to `second_factor_kinds` being non-empty.
  public let canAddSecondFactor: Bool
  /// The second-factor kinds that may be added, in the order to offer them. Empty when none may be
  /// added.
  public let secondFactorKinds: [SecondFactorKind]
  /// Whether a passkey to sign in with may be added (`use: sign_in` on `POST
  /// /v1/identity/auth/mfa/webauthn/enroll/options`).
  public let canAddSignInPasskey: Bool
  /// Whether the identity has no password and may set one with `POST
  /// /v1/identity/auth/set-password`: the Environment takes passwords and single sign-on does not
  /// manage the identity.
  public let canSetPassword: Bool
  /// Whether the identity has a password to change with `POST /v1/identity/auth/change-password`.
  public let canChangePassword: Bool
  /// Whether the email address may be changed with `POST /v1/identity/auth/change-email`. False
  /// when the identity's identity provider owns it.
  public let canChangeEmail: Bool
  /// The proofs the identity can give for a step-up, in the order to offer them: its second factors
  /// when it holds one (a passkey through `POST /v1/identity/auth/mfa/step-up/webauthn/options`,
  /// the rest through `POST /v1/identity/auth/mfa/step-up`); otherwise `password`; otherwise
  /// `email_code`, sent by `POST /v1/identity/auth/mfa/step-up/email`. Empty when it has no proof
  /// to give.
  public let stepUpProofs: [StepUpProof]
  /// The Environment's enabled social providers the identity has not linked yet. Empty for an
  /// identity single sign-on manages, which signs in there only.
  public let linkableSocialProviders: [LinkableSocialProvider]

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct SecondFactorKind: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `totp`.
    public static let totp = SecondFactorKind(rawValue: "totp")
    /// `webauthn`.
    public static let webauthn = SecondFactorKind(rawValue: "webauthn")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct StepUpProof: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `webauthn`.
    public static let webauthn = StepUpProof(rawValue: "webauthn")
    /// `totp`.
    public static let totp = StepUpProof(rawValue: "totp")
    /// `recovery_code`.
    public static let recoveryCode = StepUpProof(rawValue: "recovery_code")
    /// `password`.
    public static let password = StepUpProof(rawValue: "password")
    /// `email_code`.
    public static let emailCode = StepUpProof(rawValue: "email_code")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case twoStepEnabled = "two_step_enabled"
    case recoveryCodesRemaining = "recovery_codes_remaining"
    case canAddSecondFactor = "can_add_second_factor"
    case secondFactorKinds = "second_factor_kinds"
    case canAddSignInPasskey = "can_add_sign_in_passkey"
    case canSetPassword = "can_set_password"
    case canChangePassword = "can_change_password"
    case canChangeEmail = "can_change_email"
    case stepUpProofs = "step_up_proofs"
    case linkableSocialProviders = "linkable_social_providers"
  }
}

/// The OpenAPI schema `IdentitySessionDto`.
public struct AccountSession: Codable, Equatable, Sendable {
  /// The session's current refresh token id: what `DELETE /sessions/:id` takes. It changes on every
  /// refresh; `is_current` is how a client finds its own row. A hosted sign-in no application has
  /// exchanged a code for yet is listed by its session id instead.
  public let id: String
  /// The address the session was signed in from. For a sign-in made through a trusted backend (BFF)
  /// presenting a valid secret `X-API-Key`, the browser's address forwarded in
  /// `X-Canopy-Client-IP`; otherwise the connection's.
  public let ipAddress: String?
  /// The user agent the session was signed in from. For a sign-in made through a trusted backend,
  /// the browser's, forwarded in `X-Canopy-Client-User-Agent`; otherwise the connection's.
  public let userAgent: String?
  /// Whether this is the session the request's own access token belongs to (its `sid` claim). A UI
  /// marks this row "this device" and should not offer to end it from the list; signing out is what
  /// ends it.
  public let isCurrent: Bool
  /// The `created_at` the API sends.
  public let createdAt: String
  /// The `expires_at` the API sends.
  public let expiresAt: String

  enum CodingKeys: String, CodingKey {
    case id
    case ipAddress = "ip_address"
    case userAgent = "user_agent"
    case isCurrent = "is_current"
    case createdAt = "created_at"
    case expiresAt = "expires_at"
  }
}

/// The OpenAPI schema `IdentityRevokeOtherSessionsResponseDto`.
struct IdentityRevokeOtherSessionsResponse: Codable, Equatable, Sendable {
  /// How many of the identity's other sessions were ended. The caller's own session is never
  /// counted.
  let revokedCount: Int

  enum CodingKeys: String, CodingKey {
    case revokedCount = "revoked_count"
  }
}

/// The OpenAPI schema `InviteInfoRequestDto`.
struct InviteInfoRequest: Codable, Equatable, Sendable {
  /// Invite token from the email link
  let token: String

  enum CodingKeys: String, CodingKey {
    case token
  }
}

/// The OpenAPI schema `IdentityInviteInfoResponseDto`.
public struct InvitationInfo: Codable, Equatable, Sendable {
  /// The `email` the API sends.
  public let email: String
  /// What this invite does, and which form to render. `activate` creates a net-new identity:
  /// collect first name, last name, and a new password. `add_to_app` adds an existing identity to
  /// this Environment: collect the existing password (checked, never changed), or accept with the
  /// invitee's bearer token. `grant` asks someone already in this Environment to join another
  /// organization: accepting is their consent, proven by password or by the bearer token, as
  /// `proof_methods` allows. `password_reset` rotates the password on an existing identity: collect
  /// only the new password.
  public let intent: Intent
  /// The organization the invitation joins, or null.
  public let organizationName: String?
  /// The office or team beneath the organization the role is held at; null at the organization
  /// itself.
  public let nodeName: String?
  /// The role the invitation grants; null for a membership with no role.
  public let roleName: String?
  /// When the role starts to count.
  public let effectiveFrom: String?
  /// When the role stops counting.
  public let effectiveTo: String?
  /// The sender's name: the organization's administrator, or the platform user who sent it.
  public let inviterName: String?
  /// How the invitee may prove they control the invited identity: `password` (the existing one,
  /// sent as `password`) and `session` (the invitee's identity access token, sent as
  /// `Authorization: Bearer`). Empty for `password_reset`. Password is left out when the identity
  /// has none, has a second factor enrolled, or joins an organization that does not allow password
  /// sign-in.
  public let proofMethods: [ProofMethod]
  /// The `first_name` the API sends.
  public let firstName: String
  /// The `last_name` the API sends.
  public let lastName: String
  /// Display name of the App the recipient is being invited to. Used by the SPA to render welcome
  /// copy without a separate lookup.
  public let appName: String
  /// Email of the admin who issued the invite. Optional in the response — null when the inviter has
  /// been deleted.
  public let inviterEmail: String?
  /// Admin invites only: true when the invite's Account has an active admin SSO connection covering
  /// the invitee's email domain. The SPA then accepts the invite password-less and sends the admin
  /// to SSO sign-in.
  public let ssoAvailable: Bool?
  /// Admin invites only: true when the invited email already has a Canopy login. Accepting then
  /// adds the Account to that login and keeps its password; the SPA asks for no new one.
  public let existingLogin: Bool?
  /// True when `password` is left out of `proof_methods` because the organization the invitation
  /// joins requires single sign-on: the accept page then says the organization signs its members in
  /// with single sign-on, rather than only asking for a sign-in. False otherwise, and always false
  /// for `password_reset`.
  public let requiresSso: Bool
  /// What accepting asks of a new person (`intent: activate`), in order, as `GET
  /// /v1/identity/auth/config` lists a sign-up's fields: `first_name` and `last_name` where the
  /// invitation's Environment asks them, and each field of the customer's own the person may see,
  /// answered in `profile` on accept. An invitation into no Environment asks both names. Null for
  /// every other intent, which asks none.
  public let signupFields: [SignupField]?
  /// Present only when the request carries a valid identity access token in `Authorization:
  /// Bearer`: true when that token is the invitee's own, so accepting needs no password, and false
  /// when it is someone else's. Compared by identity, as the hosted accept page compares its
  /// signed-in identity with the invitee, and never names either identity. Absent with no token or
  /// one that does not verify.
  public let signedInAsInvitee: Bool?

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct Intent: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `activate`.
    public static let activate = Intent(rawValue: "activate")
    /// `add_to_app`.
    public static let addToApp = Intent(rawValue: "add_to_app")
    /// `grant`.
    public static let grant = Intent(rawValue: "grant")
    /// `password_reset`.
    public static let passwordReset = Intent(rawValue: "password_reset")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct ProofMethod: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `password`.
    public static let password = ProofMethod(rawValue: "password")
    /// `session`.
    public static let session = ProofMethod(rawValue: "session")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case email
    case intent
    case organizationName = "organization_name"
    case nodeName = "node_name"
    case roleName = "role_name"
    case effectiveFrom = "effective_from"
    case effectiveTo = "effective_to"
    case inviterName = "inviter_name"
    case proofMethods = "proof_methods"
    case firstName = "first_name"
    case lastName = "last_name"
    case appName = "app_name"
    case inviterEmail = "inviter_email"
    case ssoAvailable = "sso_available"
    case existingLogin = "existing_login"
    case requiresSso = "requires_sso"
    case signupFields = "signup_fields"
    case signedInAsInvitee = "signed_in_as_invitee"
  }
}

/// The OpenAPI schema `IdentityAcceptInviteDto`.
struct IdentityAcceptInvite: Codable, Equatable, Sendable {
  let token: String
  /// First name, read for an `activate` invitation only. Taken where the sign-up fields of the
  /// invitation's Environment hold `first_name`, and required where the list marks it required;
  /// sent where the list does not hold it, it is refused with `400 auth.signup_fields_invalid`, and
  /// the new identity keeps the name the invitation was sent with. An invitation that names no
  /// Environment requires it.
  let firstName: String?
  /// Last name, read for an `activate` invitation only. Taken where the sign-up fields of the
  /// invitation's Environment hold `last_name`, and required where the list marks it required; sent
  /// where the list does not hold it, it is refused with `400 auth.signup_fields_invalid`, and the
  /// new identity keeps the name the invitation was sent with. An invitation that names no
  /// Environment requires it.
  let lastName: String?
  /// A new person's answers to the own sign-up fields of the invitation's Environment, read for an
  /// `activate` invitation only, each under its field's key and checked as `profile` of `POST
  /// /v1/identity/auth/register` is: a required field left out or empty, an answer its field
  /// refuses and a key the person is not asked are refused together with `400
  /// auth.signup_fields_invalid`, `error.data.fields` holding one entry for each.
  let profile: [String: JSONValue]?
  /// Password. For `activate` and `password_reset` the new one (8-64 characters. No composition
  /// rules — NIST SP 800-63B aligned. A HaveIBeenPwned breach check runs server-side. The effective
  /// policy is published on `GET /v1/identity/auth/config`, so a client can state the rules before
  /// submit rather than after.), refused with `400 auth.password_length` outside that length; for
  /// `add_to_app` and `grant` the existing one, whatever its length, checked as sign-in checks it
  /// and never changed. Leave it out to accept `add_to_app` or `grant` with the invitee's own
  /// access token in `Authorization: Bearer`.
  let password: String?
  /// The language the form asking is shown in, as a language tag (`fr`, `fr-CA`, `pt-BR`). On an
  /// `activate` invitation the new identity keeps it as its own language when the invitation's
  /// Environment offers it, or offers the language a variety of it reads (`fr-CA` reads `fr`), as
  /// the hosted accept page does; otherwise the invitation's own language when the Environment
  /// offers that, then the request's `Accept-Language`, then the Environment's default. An
  /// invitation into no Environment keeps any language there is a catalogue for. The notice a
  /// `password_reset` invitation emails is written in it when the Environment offers it; otherwise
  /// in the person's stored language, then `Accept-Language`, then the Environment's default.
  /// Omitted, the new identity keeps the invitation's own language, and the notice is written in
  /// the person's stored language, else the Environment's default.
  let language: String?

  enum CodingKeys: String, CodingKey {
    case token
    case firstName = "first_name"
    case lastName = "last_name"
    case profile
    case password
    case language
  }
}

/// The OpenAPI schema `IdentityAcceptInviteResponseDto`.
public struct AcceptedInvitation: Codable, Equatable, Sendable {
  /// The invitation's intent. `password_reset` answers with the new-password success; `grant` adds
  /// that the person's other organizations are unchanged.
  public let intent: Intent
  /// The Application the invitation joined. Null for an Account invitation into no Environment: the
  /// identity now exists in the Account's directory with nowhere to sign in yet, which the success
  /// says instead of offering a sign-in.
  public let appName: String?
  /// The organization the person joined; null for an invitation into no organization, which answers
  /// with the plain success.
  public let organizationName: String?
  /// The office or team beneath the organization the role is held at; null at the organization
  /// itself.
  public let nodeName: String?
  /// The role the person now holds; null for a membership with no role.
  public let roleName: String?
  /// When the role starts to count. A time still ahead means the access starts later, and the
  /// success says from when; a time already past, or null, says nothing about a start.
  public let effectiveFrom: String?
  /// True when the person was already a member of the organization: the success then says so rather
  /// than that they joined.
  public let alreadyMember: Bool

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct Intent: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `activate`.
    public static let activate = Intent(rawValue: "activate")
    /// `add_to_app`.
    public static let addToApp = Intent(rawValue: "add_to_app")
    /// `grant`.
    public static let grant = Intent(rawValue: "grant")
    /// `password_reset`.
    public static let passwordReset = Intent(rawValue: "password_reset")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case intent
    case appName = "app_name"
    case organizationName = "organization_name"
    case nodeName = "node_name"
    case roleName = "role_name"
    case effectiveFrom = "effective_from"
    case alreadyMember = "already_member"
  }
}

/// The OpenAPI schema `IdentityMfaFactorResponseDto`.
public struct AccountFactor: Codable, Equatable, Sendable {
  /// The `id` the API sends.
  public let id: String
  /// The `type` the API sends.
  public let type: Kind
  /// The `label` the API sends.
  public let label: String
  /// The `enrolled_at` the API sends.
  public let enrolledAt: String
  /// Last time this factor satisfied a challenge. `null` until the first use.
  public let lastUsedAt: String?
  /// For a passkey, the relying-party id it was created under and the only domain it answers on:
  /// the Environment's `webauthn_rp_id`, or Canopy's own when the Environment names none. `null`
  /// for every other factor type.
  public let webauthnRpID: String?
  /// Whether the factor was enrolled as a second factor. An authenticator app always is. A passkey
  /// is `false` when it was added only to sign in with, which happens where the Account's plan does
  /// not include multi-factor authentication and nothing else asks for a second factor; such a
  /// passkey is still challenged as a second factor wherever MFA is required.
  public let secondFactor: Bool
  /// Whether the Environment's `mfa_factor_allowlist`, narrowed by the policy of the organization
  /// the session acts in, still accepts this kind of factor. A factor whose kind was dropped from
  /// the list stays here so the person can remove it, but it answers no sign-in challenge and
  /// proves no step-up. A person holding no allowed factor is treated as holding none.
  public let allowed: Bool
  /// Whether the factor counts as a second factor for this session: where the hosted security page
  /// lists it, under two-step verification (`true`) or under how the person signs in (`false`). A
  /// factor enrolled as a second factor always counts (`second_factor`); where the Environment, or
  /// the organization the session acts in, requires MFA, every passkey counts too, because a
  /// passkey added only to sign in with is then challenged as a second factor. Read beside
  /// `allowed`, which says whether its kind is still accepted.
  public let countsAsSecondFactor: Bool

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct Kind: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `totp`.
    public static let totp = Kind(rawValue: "totp")
    /// `webauthn`.
    public static let webauthn = Kind(rawValue: "webauthn")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case id
    case type
    case label
    case enrolledAt = "enrolled_at"
    case lastUsedAt = "last_used_at"
    case webauthnRpID = "webauthn_rp_id"
    case secondFactor = "second_factor"
    case allowed
    case countsAsSecondFactor = "counts_as_second_factor"
  }
}

/// The OpenAPI schema `MfaTotpEnrollStartResponseDto`.
public struct TotpEnrollmentStart: Codable, Equatable, Sendable {
  /// Opaque short-lived (5 min) sealed token carrying the provisional TOTP secret. Must be returned
  /// to the verify endpoint exactly.
  public let enrollmentToken: String
  /// `otpauth://totp/...` URI for the authenticator app to import. Render as a QR code on the
  /// client.
  public let otpauthURI: String
  /// Human-readable fallback for users who can't scan the QR. Base32-encoded secret string.
  public let manualEntryKey: String

  enum CodingKeys: String, CodingKey {
    case enrollmentToken = "enrollment_token"
    case otpauthURI = "otpauth_uri"
    case manualEntryKey = "manual_entry_key"
  }
}

/// The OpenAPI schema `IdentityMfaTotpEnrollVerifyDto`.
struct IdentityMfaTotpEnrollVerify: Codable, Equatable, Sendable {
  /// The sealed enrollment_token returned by the `start` endpoint. Carries the provisional TOTP
  /// secret server-side.
  let enrollmentToken: String
  /// 6-digit code from the authenticator app.
  let code: String
  /// User-facing nickname for the factor ("iPhone 15", "Work Laptop"). Shown on the
  /// factor-management surface.
  let label: String
  /// The language the form asking is shown in, as a language tag (`fr`, `fr-CA`, `pt-BR`). The
  /// email this request sends is written in it when the Environment offers it, or offers the
  /// language a variety of it reads (`fr-CA` reads `fr`); otherwise in the person's own stored
  /// language, then the request's `Accept-Language`, then the Environment's default language, as on
  /// the hosted pages. Omitted, the email is written in the person's stored language, else the
  /// Environment's default.
  let language: String?

  enum CodingKeys: String, CodingKey {
    case enrollmentToken = "enrollment_token"
    case code
    case label
    case language
  }
}

/// The OpenAPI schema `IdentityMfaTotpEnrollVerifyResponseDto`.
public struct FactorEnrolled: Codable, Equatable, Sendable {
  /// The `factor` the API sends.
  public let factor: EnrolledFactor
  /// Ten single-use recovery codes. **Shown exactly once** — the server only stores hashes.
  /// Display, allow copy/download, and proceed only after the user confirms they have saved them.
  public let recoveryCodes: [String]
  /// Monotonically-increasing generation number for this batch. Used by the portal admin surface to
  /// show "X of 10 remaining" against the current batch.
  public let recoveryCodesGeneration: Int

  enum CodingKeys: String, CodingKey {
    case factor
    case recoveryCodes = "recovery_codes"
    case recoveryCodesGeneration = "recovery_codes_generation"
  }
}

/// The OpenAPI schema `IdentityMfaStepUpDto`.
struct IdentityMfaStepUp: Codable, Equatable, Sendable {
  /// The proof the caller is giving. `password` is offered only to an identity with a password and
  /// no second factor. `email_code` is the code `POST /v1/identity/auth/mfa/step-up/email` sent,
  /// offered only to an identity with no password and no second factor.
  let factor: Factor
  /// A 6-digit TOTP code, a single-use recovery code (case and dash insensitive), or the 6-digit
  /// emailed code. Required unless `factor` is `password`.
  let code: String?
  /// The current password. Required when `factor` is `password`.
  let password: String?

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct Factor: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let totp = Factor(rawValue: "totp")
    static let recoveryCode = Factor(rawValue: "recovery_code")
    static let password = Factor(rawValue: "password")
    static let emailCode = Factor(rawValue: "email_code")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case factor
    case code
    case password
  }
}

/// The OpenAPI schema `MfaStepUpResponseDto`.
struct MfaStepUpResponse: Codable, Equatable, Sendable {
  /// Opaque sealed token (AES-256-GCM, base64url). Pass back on the next mutation via the
  /// `X-Mfa-Step-Up-Token` header. Valid for 5 minutes.
  let stepUpToken: String
  /// After this timestamp the token is rejected and the caller must POST /mfa/step-up again.
  let expiresAt: String

  enum CodingKeys: String, CodingKey {
    case stepUpToken = "step_up_token"
    case expiresAt = "expires_at"
  }
}

/// The OpenAPI schema `EmailLanguageDto`.
struct EmailLanguage: Codable, Equatable, Sendable {
  /// The language the form asking is shown in, as a language tag (`fr`, `fr-CA`, `pt-BR`). The
  /// email this request sends is written in it when the Environment offers it, or offers the
  /// language a variety of it reads (`fr-CA` reads `fr`); otherwise in the person's own stored
  /// language, then the request's `Accept-Language`, then the Environment's default language, as on
  /// the hosted pages. Omitted, the email is written in the person's stored language, else the
  /// Environment's default.
  let language: String?

  enum CodingKeys: String, CodingKey {
    case language
  }
}

/// The OpenAPI schema `MfaRecoveryCodesResponseDto`.
public struct RecoveryCodes: Codable, Equatable, Sendable {
  /// Ten freshly-minted single-use codes. **Shown exactly once** — the prior generation is
  /// invalidated in the same call and the server only stores hashes from here on.
  public let recoveryCodes: [String]
  /// Monotonically-increasing generation number for this batch. Used by the portal admin surface to
  /// show "X of 10 remaining" against the current batch.
  public let recoveryCodesGeneration: Int

  enum CodingKeys: String, CodingKey {
    case recoveryCodes = "recovery_codes"
    case recoveryCodesGeneration = "recovery_codes_generation"
  }
}

/// The OpenAPI schema `MfaTrustedDeviceResponseDto`.
public struct TrustedDevice: Codable, Equatable, Sendable {
  /// The `id` the API sends.
  public let id: String
  /// Environment this device was trusted under. The cookie satisfies the MFA gate only for this
  /// env; logging into a different env's surface always requires a fresh challenge.
  public let environmentID: String
  /// Short human-readable label derived from the User-Agent at issuance time (e.g. 'Mozilla/5.0
  /// ...'). Truncated to 100 chars.
  public let label: String?
  /// IP the cookie was issued from.
  public let ipAddress: String?
  /// The `created_at` the API sends.
  public let createdAt: String
  /// Bumped on every login that presents this cookie successfully.
  public let lastSeenAt: String
  /// The `expires_at` the API sends.
  public let expiresAt: String

  enum CodingKeys: String, CodingKey {
    case id
    case environmentID = "environment_id"
    case label
    case ipAddress = "ip_address"
    case createdAt = "created_at"
    case lastSeenAt = "last_seen_at"
    case expiresAt = "expires_at"
  }
}

/// The OpenAPI schema `MfaChallengeTotpDto`.
struct MfaChallengeTotp: Codable, Equatable, Sendable {
  /// Challenge token returned by /v1/identity/auth/login when `requires_mfa_challenge` was true.
  let challengeToken: String
  /// 6-digit code from the authenticator app.
  let code: String
  /// When true and the env's `mfa_trusted_device_days` > 0, issue a 'remember this device' cookie
  /// so future logins from this browser skip the MFA challenge. Default false.
  let rememberDevice: Bool?

  enum CodingKeys: String, CodingKey {
    case challengeToken = "challenge_token"
    case code
    case rememberDevice = "remember_device"
  }
}

/// The OpenAPI schema `MfaChallengeRecoveryCodeDto`.
struct MfaChallengeRecoveryCode: Codable, Equatable, Sendable {
  /// Challenge token returned by /v1/identity/auth/login when `requires_mfa_challenge` was true.
  let challengeToken: String
  /// A single-use recovery code shown during enrollment. Dashes and case are normalised server-side
  /// — `ABCD-EFGH-IJKL-MNOP` and `abcdefghijklmnop` are accepted equivalently.
  let code: String
  /// When true and the env's `mfa_trusted_device_days` > 0, issue a 'remember this device' cookie
  /// so future logins from this browser skip the MFA challenge. Default false.
  let rememberDevice: Bool?

  enum CodingKeys: String, CodingKey {
    case challengeToken = "challenge_token"
    case code
    case rememberDevice = "remember_device"
  }
}

/// The OpenAPI schema `MfaChallengeEmailOtpSendDto`.
struct MfaChallengeEmailOtpSend: Codable, Equatable, Sendable {
  /// Challenge token returned by /v1/identity/auth/login when `requires_mfa_challenge` was true.
  let challengeToken: String
  /// The language the form asking is shown in, as a language tag (`fr`, `fr-CA`, `pt-BR`). The
  /// email this request sends is written in it when the Environment offers it, or offers the
  /// language a variety of it reads (`fr-CA` reads `fr`); otherwise in the person's own stored
  /// language, then the request's `Accept-Language`, then the Environment's default language, as on
  /// the hosted pages. Omitted, the email is written in the person's stored language, else the
  /// Environment's default.
  let language: String?

  enum CodingKeys: String, CodingKey {
    case challengeToken = "challenge_token"
    case language
  }
}

/// The OpenAPI schema `MfaChallengeEmailOtpVerifyDto`.
struct MfaChallengeEmailOtpVerify: Codable, Equatable, Sendable {
  /// Challenge token from the prior /login.
  let challengeToken: String
  /// 8-digit numeric code received via email.
  let code: String
  /// When true and the env's `mfa_trusted_device_days` > 0, issue a 'remember this device' cookie
  /// so future logins from this browser skip the MFA challenge.
  let rememberDevice: Bool?

  enum CodingKeys: String, CodingKey {
    case challengeToken = "challenge_token"
    case code
    case rememberDevice = "remember_device"
  }
}

/// The OpenAPI schema `ResolveIdentitySsoDto`.
struct ResolveIdentitySso: Codable, Equatable, Sendable {
  /// The Environment's publishable key (pk_…).
  let publishableKey: String
  /// The end user's email address.
  let email: String

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case email
  }
}

/// The OpenAPI schema `ResolveIdentitySsoResponseDto`.
public struct SsoRoute: Codable, Equatable, Sendable {
  /// Whether SSO is available for this email.
  public let ssoAvailable: Bool
  /// The SSO connection id, when available.
  public let connectionID: String?
  /// Connection protocol: saml | oidc.
  public let type: String?
  /// The sign-in methods this email may use, so a sign-in page shows only what will work: the
  /// Environment's methods, narrowed by the organization the email's domain routes to (`sso` alone
  /// while it requires SSO), and without `sso` when no connection routes the email. Absent only
  /// when the publishable key is unknown. Each is `password`, `email_otp`, `passkey`, `sso`, a
  /// social provider (`google`, `github`, `microsoft`, `apple`), or `oidc:<slug>` for a custom
  /// OpenID Connect provider.
  public let allowedMethods: [String]?

  enum CodingKeys: String, CodingKey {
    case ssoAvailable = "sso_available"
    case connectionID = "connection_id"
    case type
    case allowedMethods = "allowed_methods"
  }
}

/// The OpenAPI schema `AuthenticateIdentitySsoDto`.
struct AuthenticateIdentitySso: Codable, Equatable, Sendable {
  /// The Environment's publishable key (pk_…).
  let publishableKey: String
  /// The single-use sso_token from the return URL.
  let ssoToken: String
  /// The `trusted_device_token` a second-factor challenge answered with `remember_device: true`
  /// returned in its body. Presenting it for the device it was issued to skips the second factor
  /// until it expires. Read only when the session is delivered in the body: from a trusted backend
  /// (BFF) that authenticates with a secret `X-API-Key`, or from an installed app with a `native`
  /// publishable key. A browser never sends it: for it the device rides in the httpOnly
  /// `ca_identity_mfa_trusted_device` cookie, and a body token is ignored.
  let trustedDeviceToken: String?
  /// The organization (id) the session should start in, for a tenanted sign-in where the app
  /// already knows which organization the person is entering. It is entered as on Hosted Login: by
  /// a member, or by staff (an identity holding a role at the Environment root) while the
  /// organization allows staff. Anyone else is refused with `403 organization.not_a_member` once
  /// the credentials are proven, and so is an id that names no organization of this Environment;
  /// staff an organization refuses get `403 organization.staff_entry_refused`. The organization's
  /// policy (its sign-in methods, MFA) applies to this login. Without it, the session starts in the
  /// organization the SSO connection belongs to when the identity is in it, else the identity's
  /// only organization or the first one it joined. A social sign-in finishes here too, so it names
  /// its organization here.
  let organization: String?
  /// PKCE (RFC 7636): the `code_verifier` whose S256 challenge the sign-in's start sent as
  /// `code_challenge`, 43 to 128 characters of `A-Z a-z 0-9 - . _ ~`. Required when the start sent
  /// a `code_challenge`, and refused when it did not; either refusal is `401
  /// auth.sso_token_invalid` and spends the token.
  let codeVerifier: String?

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case ssoToken = "sso_token"
    case trustedDeviceToken = "trusted_device_token"
    case organization
    case codeVerifier = "code_verifier"
  }
}

/// The OpenAPI schema `IdentityLinkedAccountResponseDto`.
public struct LinkedAccount: Codable, Equatable, Sendable {
  /// The link's ID, which `DELETE social-links/:id` takes.
  public let id: String
  /// The provider's name as the sign-in page shows it, or, when the provider has been removed, the
  /// host the account signed in at.
  public let label: String
  /// The slug of the provider it signs in through, or null when the provider has been removed.
  public let slug: String?
  /// The provider's kind, `oidc` for a custom OpenID Connect provider, or null when the provider
  /// has been removed.
  public let kind: Kind?
  /// The email the provider reported when the account was linked. It need not match the identity's.
  public let email: String?
  /// The `linked_at` the API sends.
  public let linkedAt: String
  /// The last time the identity signed in with this account.
  public let lastUsedAt: String?

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct Kind: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `google`.
    public static let google = Kind(rawValue: "google")
    /// `github`.
    public static let github = Kind(rawValue: "github")
    /// `microsoft`.
    public static let microsoft = Kind(rawValue: "microsoft")
    /// `apple`.
    public static let apple = Kind(rawValue: "apple")
    /// `oidc`.
    public static let oidc = Kind(rawValue: "oidc")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case id
    case label
    case slug
    case kind
    case email
    case linkedAt = "linked_at"
    case lastUsedAt = "last_used_at"
  }
}

/// The OpenAPI schema `IdentitySocialLinkStartDto`.
struct IdentitySocialLinkStart: Codable, Equatable, Sendable {
  /// Where the provider's answer returns, with `link_code=<code>` to claim at `POST
  /// social-links/complete`, or `error=<code>`, and `state`. Must match one of the Environment's
  /// Redirect URLs exactly.
  let returnURL: String
  /// Opaque value echoed back unchanged.
  let state: String?
  /// The identity's current password. Required when it has one; omit it for an identity with no
  /// password, which proves itself with a step-up token instead.
  let currentPassword: String?

  enum CodingKeys: String, CodingKey {
    case returnURL = "return_url"
    case state
    case currentPassword = "current_password"
  }
}

/// The OpenAPI schema `IdentitySocialLinkStartResponseDto`.
struct IdentitySocialLinkStartResponse: Codable, Equatable, Sendable {
  /// The provider's sign-in address. Send the browser there; the provider's answer returns to
  /// `return_url` with a `link_code` to claim.
  let authorizationURL: String

  enum CodingKeys: String, CodingKey {
    case authorizationURL = "authorization_url"
  }
}

/// The OpenAPI schema `IdentitySocialLinkCompleteDto`.
struct IdentitySocialLinkComplete: Codable, Equatable, Sendable {
  /// The single-use `link_code` the link's provider answer returned to `return_url` with. Spent by
  /// this call whatever it answers.
  let linkCode: String

  enum CodingKeys: String, CodingKey {
    case linkCode = "link_code"
  }
}

/// The OpenAPI schema `IdentitySocialUnlinkDto`.
struct IdentitySocialUnlink: Codable, Equatable, Sendable {
  /// The identity's current password. Required when it has one; omit it for an identity with no
  /// password, which proves itself with a step-up token instead.
  let currentPassword: String?

  enum CodingKeys: String, CodingKey {
    case currentPassword = "current_password"
  }
}

/// The OpenAPI schema `IdentityPasskeyOptionsDto`.
struct IdentityPasskeyOptions: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) naming the Environment this login targets.
  let publishableKey: String

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
  }
}

/// The OpenAPI schema `IdentityPasskeyOptionsResponseDto`.
struct IdentityPasskeyOptionsResponse: Codable, Equatable, Sendable {
  /// Single-use token carrying this sign-in's challenge, valid five minutes. Send it back with the
  /// assertion.
  let passkeyToken: String
  /// `PublicKeyCredentialRequestOptionsJSON` to pass to `navigator.credentials.get()`.
  /// `allowCredentials` is empty, so the browser offers the passkeys it holds for the relying
  /// party, and `userVerification` is `required`.
  let options: WebAuthnRequestOptions

  enum CodingKeys: String, CodingKey {
    case passkeyToken = "passkey_token"
    case options
  }
}

/// The OpenAPI schema `IdentityPasskeyVerifyDto`.
struct IdentityPasskeyVerify: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) naming the Environment this login targets.
  let publishableKey: String
  /// The `passkey_token` from `POST /v1/identity/auth/login/passkey/options`.
  let passkeyToken: String
  /// The PublicKeyCredential JSON returned by `navigator.credentials.get()`: id, rawId, type,
  /// response { clientDataJSON, authenticatorData, signature, userHandle }, clientExtensionResults.
  let response: WebAuthnAssertionCredential
  /// The organization (id) the session should start in, for a tenanted sign-in where the app
  /// already knows which organization the person is entering. It is entered as on Hosted Login: by
  /// a member, or by staff (an identity holding a role at the Environment root) while the
  /// organization allows staff. Anyone else is refused with `403 organization.not_a_member` once
  /// the credentials are proven, and so is an id that names no organization of this Environment;
  /// staff an organization refuses get `403 organization.staff_entry_refused`. The organization's
  /// policy (its sign-in methods, MFA) applies to this login. Without it, the session starts in the
  /// identity's only organization or the first one it joined.
  let organization: String?
  /// The `trusted_device_token` a second-factor challenge answered with `remember_device: true`
  /// returned in its body. Presenting it for the device it was issued to skips the second factor
  /// until it expires. Read only when the session is delivered in the body: from a trusted backend
  /// (BFF) that authenticates with a secret `X-API-Key`, or from an installed app with a `native`
  /// publishable key. A browser never sends it: for it the device rides in the httpOnly
  /// `ca_identity_mfa_trusted_device` cookie, and a body token is ignored.
  let trustedDeviceToken: String?

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case passkeyToken = "passkey_token"
    case response
    case organization
    case trustedDeviceToken = "trusted_device_token"
  }
}

/// The OpenAPI schema `MfaChallengeWebAuthnOptionsDto`.
struct MfaChallengeWebAuthnOptions: Codable, Equatable, Sendable {
  /// Challenge token returned by /v1/identity/auth/login when `requires_mfa_challenge` was true.
  let challengeToken: String

  enum CodingKeys: String, CodingKey {
    case challengeToken = "challenge_token"
  }
}

/// The OpenAPI schema `MfaChallengeWebAuthnOptionsResponseDto`.
struct MfaChallengeWebAuthnOptionsResponse: Codable, Equatable, Sendable {
  /// The random challenge the authenticator signs, base64url without padding.
  let challenge: String
  /// How long the ceremony may take, in milliseconds.
  let timeout: Int
  /// The relying party id: the domain the credential is bound to.
  let rpId: String
  /// The credentials that may answer. Empty for a passkey sign-in, so the authenticator offers
  /// every passkey it holds for the relying party; the person's security keys and passkeys bound to
  /// this relying party for a second factor or a step-up.
  let allowCredentials: [WebAuthnCredentialDescriptor]
  /// Whether the authenticator must verify the person (biometrics or a PIN): `required` for a
  /// passkey sign-in, `preferred` otherwise.
  let userVerification: UserVerification
  /// Which kind of authenticator the client should offer first. Canopy sends none on a request, so
  /// the field is absent there, and an empty list on a registration.
  let hints: [Hint]?
  /// Extension inputs for the ceremony. Canopy asks for none, so the field is absent.
  let extensions: [String: JSONValue]?

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct UserVerification: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let required = UserVerification(rawValue: "required")
    static let preferred = UserVerification(rawValue: "preferred")
    static let discouraged = UserVerification(rawValue: "discouraged")

    let rawValue: String
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct Hint: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let hybrid = Hint(rawValue: "hybrid")
    static let securityKey = Hint(rawValue: "security-key")
    static let clientDevice = Hint(rawValue: "client-device")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case challenge
    case timeout
    case rpId
    case allowCredentials
    case userVerification
    case hints
    case extensions
  }
}

/// The OpenAPI schema `MfaChallengeWebAuthnVerifyDto`.
struct MfaChallengeWebAuthnVerify: Codable, Equatable, Sendable {
  /// Challenge token returned by /v1/identity/auth/login when `requires_mfa_challenge` was true.
  let challengeToken: String
  /// The PublicKeyCredential JSON returned by `navigator.credentials.get()`: id, rawId, type,
  /// response { clientDataJSON, authenticatorData, signature, userHandle }, clientExtensionResults.
  let response: WebAuthnAssertionCredential
  /// When true and the env's `mfa_trusted_device_days` > 0, issue a 'remember this device' cookie
  /// so future logins from this browser skip the MFA challenge. Default false.
  let rememberDevice: Bool?

  enum CodingKeys: String, CodingKey {
    case challengeToken = "challenge_token"
    case response
    case rememberDevice = "remember_device"
  }
}

/// The OpenAPI schema `IdentityLoginMfaEnrollWebAuthnOptionsDto`.
struct IdentityLoginMfaEnrollWebAuthnOptions: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) naming the Environment this login targets.
  let publishableKey: String
  /// The sealed enrollment_token from the login `mfa_enrollment` continuation.
  let enrollmentToken: String

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case enrollmentToken = "enrollment_token"
  }
}

/// The OpenAPI schema `MfaWebAuthnEnrollOptionsResponseDto`.
struct MfaWebAuthnEnrollOptionsResponse: Codable, Equatable, Sendable {
  /// Opaque short-lived (5 min) sealed token carrying the WebAuthn challenge nonce. Must be
  /// returned to /mfa/webauthn/enroll/verify exactly.
  let enrollmentToken: String
  /// `PublicKeyCredentialCreationOptionsJSON` to pass to `navigator.credentials.create()`.
  let options: WebAuthnCreationOptions

  enum CodingKeys: String, CodingKey {
    case enrollmentToken = "enrollment_token"
    case options
  }
}

/// The OpenAPI schema `IdentityLoginMfaEnrollWebAuthnVerifyDto`.
struct IdentityLoginMfaEnrollWebAuthnVerify: Codable, Equatable, Sendable {
  /// Non-secret publishable key (`pk_…`) naming the Environment this login targets.
  let publishableKey: String
  /// The sealed enrollment_token returned by `login/mfa-enroll/webauthn/options`.
  let enrollmentToken: String
  /// The PublicKeyCredential JSON returned by `navigator.credentials.create()`.
  let response: WebAuthnAttestationCredential
  /// User-facing nickname for the factor (default "Security key").
  let label: String?

  enum CodingKeys: String, CodingKey {
    case publishableKey = "publishable_key"
    case enrollmentToken = "enrollment_token"
    case response
    case label
  }
}

/// The OpenAPI schema `IdentityMfaWebAuthnEnrollOptionsDto`.
struct IdentityMfaWebAuthnEnrollOptions: Codable, Equatable, Sendable {
  /// What the passkey is for. `second_factor` (the default) adds a second factor. `sign_in` adds a
  /// passkey to sign in with only, which is not a second factor: it is created as a discoverable
  /// credential that verifies the user, and is accepted wherever the Environment has passkey
  /// sign-in on (`passkey_login_enabled`), whatever its MFA rules and allowed factors. A use that
  /// is not accepted here is refused, never exchanged for the other.
  let use: Use?

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct Use: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let secondFactor = Use(rawValue: "second_factor")
    static let signIn = Use(rawValue: "sign_in")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case use
  }
}

/// The OpenAPI schema `IdentityMfaWebAuthnEnrollVerifyDto`.
struct IdentityMfaWebAuthnEnrollVerify: Codable, Equatable, Sendable {
  /// The sealed enrollment_token returned by /mfa/webauthn/enroll/options. Carries the WebAuthn
  /// challenge nonce server-side.
  let enrollmentToken: String
  /// The PublicKeyCredential JSON returned by `navigator.credentials.create()`: id, rawId, type,
  /// response { clientDataJSON, attestationObject, transports }, clientExtensionResults.
  let response: WebAuthnAttestationCredential
  /// User-facing nickname for the factor ("YubiKey 5C", "MacBook passkey").
  let label: String
  /// The language the form asking is shown in, as a language tag (`fr`, `fr-CA`, `pt-BR`). The
  /// email this request sends is written in it when the Environment offers it, or offers the
  /// language a variety of it reads (`fr-CA` reads `fr`); otherwise in the person's own stored
  /// language, then the request's `Accept-Language`, then the Environment's default language, as on
  /// the hosted pages. Omitted, the email is written in the person's stored language, else the
  /// Environment's default.
  let language: String?

  enum CodingKeys: String, CodingKey {
    case enrollmentToken = "enrollment_token"
    case response
    case label
    case language
  }
}

/// The OpenAPI schema `IdentityMfaWebAuthnEnrollVerifyResponseDto`.
public struct KeyEnrolled: Codable, Equatable, Sendable {
  /// The `factor` the API sends.
  public let factor: EnrolledFactor
  /// Ten freshly-minted single-use recovery codes — **only present on the first factor
  /// enrollment**. Subsequent enrollments return `null` here because the prior batch is still
  /// valid; the user already saw it the first time around.
  public let recoveryCodes: [String]?
  /// Generation number of the active batch — `null` when no codes were issued from this enrollment
  /// (subsequent factor).
  public let recoveryCodesGeneration: Int?

  enum CodingKeys: String, CodingKey {
    case factor
    case recoveryCodes = "recovery_codes"
    case recoveryCodesGeneration = "recovery_codes_generation"
  }
}

/// The OpenAPI schema `MfaStepUpWebAuthnOptionsResponseDto`.
struct MfaStepUpWebAuthnOptionsResponse: Codable, Equatable, Sendable {
  /// Sealed 5-min token carrying the WebAuthn nonce. Must be returned to /verify exactly.
  let transitToken: String
  /// `PublicKeyCredentialRequestOptionsJSON` for `navigator.credentials.get()`, offering the
  /// security keys and passkeys bound to this relying party.
  let options: WebAuthnRequestOptions

  enum CodingKeys: String, CodingKey {
    case transitToken = "transit_token"
    case options
  }
}

/// The OpenAPI schema `MfaStepUpWebAuthnVerifyDto`.
struct MfaStepUpWebAuthnVerify: Codable, Equatable, Sendable {
  /// Sealed transit_token from /mfa/step-up/webauthn/options. Carries the WebAuthn challenge nonce
  /// server-side.
  let transitToken: String
  /// The PublicKeyCredential JSON returned by `navigator.credentials.get()`.
  let response: WebAuthnAssertionCredential

  enum CodingKeys: String, CodingKey {
    case transitToken = "transit_token"
    case response
  }
}

/// The OpenAPI schema `SignupFieldsRefusalDataDto`.
struct SignupFieldsRefusalData: Codable, Equatable, Sendable {
  /// Every refused field, in the order the Environment lists its fields.
  let fields: [SignupFieldProblem]

  enum CodingKeys: String, CodingKey {
    case fields
  }
}

/// The OpenAPI schema `IdentitySocialProviderDto`.
public struct SocialProvider: Codable, Equatable, Sendable {
  /// The provider's name in this Environment, which its sign-in route takes: the kind for a named
  /// provider, the developer's own name for a custom one.
  public let slug: String
  /// The `kind` the API sends.
  public let kind: Kind
  /// What the button says: the provider's own name for a named provider, the developer's choice for
  /// a custom one.
  public let displayName: String

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct Kind: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `google`.
    public static let google = Kind(rawValue: "google")
    /// `github`.
    public static let github = Kind(rawValue: "github")
    /// `microsoft`.
    public static let microsoft = Kind(rawValue: "microsoft")
    /// `apple`.
    public static let apple = Kind(rawValue: "apple")
    /// `oidc`.
    public static let oidc = Kind(rawValue: "oidc")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case slug
    case kind
    case displayName = "display_name"
  }
}

/// The OpenAPI schema `IdentityPasswordPolicyDto`.
public struct PasswordPolicy: Codable, Equatable, Sendable {
  /// Minimum password length, in characters.
  public let minLength: Int
  /// Maximum password length, in characters.
  public let maxLength: Int
  /// Whether at least one uppercase letter is required.
  public let requireUppercase: Bool
  /// Whether at least one lowercase letter is required.
  public let requireLowercase: Bool
  /// Whether at least one digit is required.
  public let requireNumbers: Bool
  /// Whether at least one special character is required.
  public let requireSpecialChar: Bool
  /// Whether the password is checked against the HaveIBeenPwned breach corpus. The check is
  /// k-anonymous: only the first five characters of the password's SHA-1 leave the server. It fails
  /// open — if that service is unreachable the password is allowed — so read this as 'Canopy
  /// checks', not as a guarantee that every breached password is refused.
  public let breachCheck: Bool

  enum CodingKeys: String, CodingKey {
    case minLength = "min_length"
    case maxLength = "max_length"
    case requireUppercase = "require_uppercase"
    case requireLowercase = "require_lowercase"
    case requireNumbers = "require_numbers"
    case requireSpecialChar = "require_special_char"
    case breachCheck = "breach_check"
  }
}

/// The OpenAPI schema `IdentityAuthBrandingDto`.
public struct DirectAuthBranding: Codable, Equatable, Sendable {
  /// Null when the customer set none; surfaces then show no name.
  public let productName: String?
  /// The `logo_url` the API sends.
  public let logoURL: String?
  /// `full`: the logo is shown alone. `icon`: it is shown at icon size with the product name beside
  /// it.
  public let logoKind: LogoKind
  /// Whether the hosted pages show the product name above the heading: `show` or `hide`. Hidden
  /// there, the name still shows in the browser tab, the organization admin portal and the emails.
  public let hostedProductName: HostedProductName
  /// Whether the hosted pages show the logo above the heading: `show` or `hide`. Hidden there, the
  /// logo still shows in the organization admin portal and the emails.
  public let hostedLogo: HostedLogo
  /// The logo the dark look shows in place of `logo_url`, or null to show the same one.
  public let logoDarkURL: String?
  /// The `favicon_url` the API sends.
  public let faviconURL: String?
  /// Which look the hosted pages wear: `light`, `dark`, or `system` for whichever the visitor's
  /// device asks for; `light` when unset.
  public let colorScheme: ColorScheme
  /// Six-digit hex.
  public let primaryColor: String
  /// Six-digit hex, or null for the neutral grey.
  public let backgroundColor: String?
  /// Six-digit hex for text on the card, or null for the neutral ink.
  public let textColor: String?
  /// Six-digit hex for the card, or null for white.
  public let surfaceColor: String?
  /// Six-digit hex for buttons and links in the dark look, or null to derive it from
  /// `primary_color`.
  public let primaryDarkColor: String?
  /// Six-digit hex for the page behind the card in the dark look, or null for the neutral
  /// near-black.
  public let backgroundDarkColor: String?
  /// Six-digit hex for text on the card in the dark look, or null for the neutral light ink.
  public let textDarkColor: String?
  /// Six-digit hex for the card in the dark look, or null for the neutral dark card.
  public let surfaceDarkColor: String?
  /// How the pages are laid out: one centred `card`, or `split` with a panel beside it. `card` when
  /// unset.
  public let layout: Layout
  /// What is painted behind the card in the `card` layout: the background `color`, a `gradient` or
  /// an `image`. `color` when unset.
  public let backgroundStyle: BackgroundStyle
  /// Six-digit hex at the top of a gradient background, or null for the background color.
  public let gradientStartColor: String?
  /// Six-digit hex at the bottom of a gradient background, or null for the background color.
  public let gradientEndColor: String?
  /// The dark look's color at the top of the gradient, or null to darken the light look's.
  public let gradientStartDarkColor: String?
  /// The dark look's color at the bottom of the gradient, or null to darken the light look's.
  public let gradientEndDarkColor: String?
  /// The image behind the card, or null for none.
  public let backgroundImageURL: String?
  /// The image the dark look shows behind the card, or null to dim the same one.
  public let backgroundImageDarkURL: String?
  /// The heading on the split layout's panel, or null for none.
  public let panelHeading: String?
  /// The text under the panel's heading, or null for none.
  public let panelText: String?
  /// The image that fills the split layout's panel, or null to fill it from the primary color.
  public let panelImageURL: String?
  /// The image the dark look shows on the panel, or null to show the same one.
  public let panelImageDarkURL: String?
  /// How round the corners are; `medium` when unset.
  public let cornerRadius: CornerRadius
  /// Whether the card has a border: `border` (a hairline) or `flat` (none); `border` when unset.
  public let cardStyle: CardStyle
  /// The shadow under the card: `none`, `soft` or `strong`; `soft` when unset.
  public let cardShadow: CardShadow
  /// The font headings are set in: a curated font's id (served at
  /// `/auth/static/fonts/<id>-400.woff2` and `-600.woff2`) or the https URL of a WOFF2 file. Null
  /// follows `body_font`.
  public let headingFont: String?
  /// The font everything but headings is set in, likewise. Null is the system font.
  public let bodyFont: String?
  /// The `support_url` the API sends.
  public let supportURL: String?
  /// The `terms_url` the API sends.
  public let termsURL: String?
  /// The `privacy_url` the API sends.
  public let privacyURL: String?
  /// The customer's notice shown above the sign-in card, already cleaned to the allow-listed markup
  /// the hosted pages show, or null for none. Insert it as markup.
  public let noticeHtml: String?
  /// The customer's content shown under the sign-in card, before the support, terms and privacy
  /// links, already cleaned to the allow-listed markup the hosted pages show, or null for none.
  /// Insert it as markup.
  public let footerHtml: String?
  /// Whether to keep the attribution mark. False only when the Account's plan removes it.
  public let attribution: Bool

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct LogoKind: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `full`.
    public static let full = LogoKind(rawValue: "full")
    /// `icon`.
    public static let icon = LogoKind(rawValue: "icon")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct HostedProductName: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `show`.
    public static let show = HostedProductName(rawValue: "show")
    /// `hide`.
    public static let hide = HostedProductName(rawValue: "hide")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct HostedLogo: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `show`.
    public static let show = HostedLogo(rawValue: "show")
    /// `hide`.
    public static let hide = HostedLogo(rawValue: "hide")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct ColorScheme: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `light`.
    public static let light = ColorScheme(rawValue: "light")
    /// `dark`.
    public static let dark = ColorScheme(rawValue: "dark")
    /// `system`.
    public static let system = ColorScheme(rawValue: "system")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct Layout: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `card`.
    public static let card = Layout(rawValue: "card")
    /// `split`.
    public static let split = Layout(rawValue: "split")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct BackgroundStyle: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `color`.
    public static let color = BackgroundStyle(rawValue: "color")
    /// `gradient`.
    public static let gradient = BackgroundStyle(rawValue: "gradient")
    /// `image`.
    public static let image = BackgroundStyle(rawValue: "image")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct CornerRadius: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `none`.
    public static let none = CornerRadius(rawValue: "none")
    /// `small`.
    public static let small = CornerRadius(rawValue: "small")
    /// `medium`.
    public static let medium = CornerRadius(rawValue: "medium")
    /// `large`.
    public static let large = CornerRadius(rawValue: "large")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct CardStyle: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `border`.
    public static let border = CardStyle(rawValue: "border")
    /// `flat`.
    public static let flat = CardStyle(rawValue: "flat")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct CardShadow: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `none`.
    public static let none = CardShadow(rawValue: "none")
    /// `soft`.
    public static let soft = CardShadow(rawValue: "soft")
    /// `strong`.
    public static let strong = CardShadow(rawValue: "strong")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case productName = "product_name"
    case logoURL = "logo_url"
    case logoKind = "logo_kind"
    case hostedProductName = "hosted_product_name"
    case hostedLogo = "hosted_logo"
    case logoDarkURL = "logo_dark_url"
    case faviconURL = "favicon_url"
    case colorScheme = "color_scheme"
    case primaryColor = "primary_color"
    case backgroundColor = "background_color"
    case textColor = "text_color"
    case surfaceColor = "surface_color"
    case primaryDarkColor = "primary_dark_color"
    case backgroundDarkColor = "background_dark_color"
    case textDarkColor = "text_dark_color"
    case surfaceDarkColor = "surface_dark_color"
    case layout
    case backgroundStyle = "background_style"
    case gradientStartColor = "gradient_start_color"
    case gradientEndColor = "gradient_end_color"
    case gradientStartDarkColor = "gradient_start_dark_color"
    case gradientEndDarkColor = "gradient_end_dark_color"
    case backgroundImageURL = "background_image_url"
    case backgroundImageDarkURL = "background_image_dark_url"
    case panelHeading = "panel_heading"
    case panelText = "panel_text"
    case panelImageURL = "panel_image_url"
    case panelImageDarkURL = "panel_image_dark_url"
    case cornerRadius = "corner_radius"
    case cardStyle = "card_style"
    case cardShadow = "card_shadow"
    case headingFont = "heading_font"
    case bodyFont = "body_font"
    case supportURL = "support_url"
    case termsURL = "terms_url"
    case privacyURL = "privacy_url"
    case noticeHtml = "notice_html"
    case footerHtml = "footer_html"
    case attribution
  }
}

/// The OpenAPI schema `SignupFieldResponseDto`.
public struct SignupField: Codable, Equatable, Sendable {
  /// The field's key: `first_name`, `last_name`, `email` or `password` for a built-in field, and
  /// the key it was created with for a field of the customer's own.
  public let key: String
  /// What the field is. `built_in` for a built-in field.
  public let type: Kind
  /// Whether the person must answer.
  public let required: Bool
  /// What the person reads above the field.
  public let label: String?
  /// A line under the field, or null for none.
  public let helpText: String?
  /// Whether the person is asked the field and sees their answer. False keeps it to administrators.
  public let personCanSee: Bool?
  /// Whether the person may change their answer after sign-up. An administrator always can.
  public let personCanEdit: Bool?
  /// A dropdown's choices, in the order shown; null on every other type.
  public let choices: [SignupFieldChoice]?
  /// The longest answer a text field takes, in characters, or null for the type's own limit.
  public let maxLength: Int?
  /// The lowest a number field takes, or null for no lower bound.
  public let min: Double?
  /// The highest a number field takes, or null for no upper bound.
  public let max: Double?
  /// A regular expression a short text answer must match in full, or null for none.
  public let pattern: String?
  /// What the person is told when their answer does not match `pattern`, or null for a general
  /// message.
  public let patternMessage: String?

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct Kind: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `built_in`.
    public static let builtIn = Kind(rawValue: "built_in")
    /// `short_text`.
    public static let shortText = Kind(rawValue: "short_text")
    /// `long_text`.
    public static let longText = Kind(rawValue: "long_text")
    /// `dropdown`.
    public static let dropdown = Kind(rawValue: "dropdown")
    /// `checkbox`.
    public static let checkbox = Kind(rawValue: "checkbox")
    /// `number`.
    public static let number = Kind(rawValue: "number")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case key
    case type
    case required
    case label
    case helpText = "help_text"
    case personCanSee = "person_can_see"
    case personCanEdit = "person_can_edit"
    case choices
    case maxLength = "max_length"
    case min
    case max
    case pattern
    case patternMessage = "pattern_message"
  }
}

/// The OpenAPI schema `IdentityAuthThemeColorsDto`.
public struct DirectAuthThemeColors: Codable, Equatable, Sendable {
  /// The page behind the card, which the footer's color is worked out against. A form on a web page
  /// does not paint it: the page around the form is the customer's.
  public let background: String
  /// The support, terms and privacy links and the attribution mark under the card.
  public let footer: String
  /// The card.
  public let surface: String
  /// A panel on the card: the recovery codes, the tab bar, the setup key's box.
  public let surface2: String
  /// A faint panel on the card.
  public let surface3: String
  /// A field's fill.
  public let fieldBackground: String
  /// Text on the card, the labels and the typed text.
  public let text: String
  /// Strong secondary text.
  public let textSecondary: String
  /// Muted text: subtitles, hints and details.
  public let textMuted: String
  /// Hairlines between rows, the divider, and the card's border.
  public let line: String
  /// A field's border, and a secondary button's.
  public let fieldBorder: String
  /// The primary button's fill.
  public let button: String
  /// The primary button's label.
  public let buttonText: String
  /// The primary button's fill while it is pressed (on a web page, under the pointer).
  public let buttonHover: String
  /// Links, selected states, a checked box, and the icons in tiles.
  public let link: String
  /// A focused field's border and ring.
  public let focus: String
  /// Selected and pressed rows, and icon tiles.
  public let tint: String
  /// The halo around a focused field, and the edge of a tinted tile.
  public let tintStrong: String
  /// A field's refusal and its border.
  public let error: String
  /// A destructive button's fill.
  public let dangerButton: String
  /// A destructive button's label.
  public let dangerButtonText: String
  /// Red, green and amber, each with the tint, line and ink of a message drawn in it.
  public let status: DirectAuthThemeStatuses

  enum CodingKeys: String, CodingKey {
    case background
    case footer
    case surface
    case surface2 = "surface_2"
    case surface3 = "surface_3"
    case fieldBackground = "field_background"
    case text
    case textSecondary = "text_secondary"
    case textMuted = "text_muted"
    case line
    case fieldBorder = "field_border"
    case button
    case buttonText = "button_text"
    case buttonHover = "button_hover"
    case link
    case focus
    case tint
    case tintStrong = "tint_strong"
    case error
    case dangerButton = "danger_button"
    case dangerButtonText = "danger_button_text"
    case status
  }
}

/// The OpenAPI schema `IdentityAuthThemeRadiusDto`.
public struct DirectAuthThemeRadius: Codable, Equatable, Sendable {
  /// The card.
  public let card: Double
  /// The icon tile above an outcome's heading.
  public let mark: Double
  /// Panels on the card: method rows, the recovery codes, the tab bar, the QR code.
  public let panel: Double
  /// An icon logo and the icon tiles in method rows.
  public let icon: Double
  /// Fields, buttons, messages, tabs and the setup key's box.
  public let control: Double

  enum CodingKeys: String, CodingKey {
    case card
    case mark
    case panel
    case icon
    case control
  }
}

/// The OpenAPI schema `IdentityAuthThemeCardDto`.
public struct DirectAuthThemeCard: Codable, Equatable, Sendable {
  /// Whether the card's border is drawn, in the look's `line` color. A card with none keeps the
  /// clear edge's width, so it keeps its size.
  public let bordered: Bool
  /// The border's width, in px, drawn or clear.
  public let borderWidth: Double
  /// The card's shadow, its layers from the top; no layers for none.
  public let shadow: [DirectAuthThemeShadowLayer]

  enum CodingKeys: String, CodingKey {
    case bordered
    case borderWidth = "border_width"
    case shadow
  }
}

/// The OpenAPI schema `IdentityAuthThemeFontsDto`.
public struct DirectAuthThemeFonts: Codable, Equatable, Sendable {
  /// The font everything but headings is set in, or null for the system font: no font is set, or a
  /// font file is set by URL, which names no family a phone can match.
  public let body: DirectAuthThemeFont?
  /// The font headings, the product name and a split layout's heading are set in: the body's where
  /// none of its own is set, and null for the system font.
  public let heading: DirectAuthThemeFont?

  enum CodingKeys: String, CodingKey {
    case body
    case heading
  }
}

/// The OpenAPI schema `IdentityAuthThemeBrandDto`.
public struct DirectAuthThemeBrand: Codable, Equatable, Sendable {
  /// The logo, or null when none is shown.
  public let logo: DirectAuthThemeLogo?
  /// The product name drawn beside an icon logo, or alone as a wordmark when there is no logo, in
  /// the heading font; null when none is drawn (a full logo carries it).
  public let name: String?

  enum CodingKeys: String, CodingKey {
    case logo
    case name
  }
}

/// The OpenAPI schema `IdentityAuthThemeMetricsDto`.
public struct DirectAuthThemeMetrics: Codable, Equatable, Sendable {
  /// The `text` the API sends.
  public let text: DirectAuthThemeTextMetrics
  /// The `card` the API sends.
  public let card: DirectAuthThemeCardMetrics
  /// The `brand` the API sends.
  public let brand: DirectAuthThemeBrandMetrics
  /// The `heading` the API sends.
  public let heading: DirectAuthThemeHeadingMetrics
  /// The `spacing` the API sends.
  public let spacing: DirectAuthThemeSpacingMetrics
  /// The `fields` the API sends.
  public let fields: DirectAuthThemeFieldsMetrics
  /// The `buttons` the API sends.
  public let buttons: DirectAuthThemeButtonsMetrics
  /// The `links` the API sends.
  public let links: DirectAuthThemeLinksMetrics
  /// The `alerts` the API sends.
  public let alerts: DirectAuthThemeAlertsMetrics
  /// The `checkbox` the API sends.
  public let checkbox: DirectAuthThemeCheckboxMetrics
  /// The `method_rows` the API sends.
  public let methodRows: DirectAuthThemeMethodRowsMetrics
  /// The `codes` the API sends.
  public let codes: DirectAuthThemeCodesMetrics
  /// The `qr` the API sends.
  public let qr: DirectAuthThemeQrMetrics
  /// The `tabs` the API sends.
  public let tabs: DirectAuthThemeTabsMetrics
  /// The `footer` the API sends.
  public let footer: DirectAuthThemeFooterMetrics
  /// The `compact` the API sends.
  public let compact: DirectAuthThemeCompactMetrics

  enum CodingKeys: String, CodingKey {
    case text
    case card
    case brand
    case heading
    case spacing
    case fields
    case buttons
    case links
    case alerts
    case checkbox
    case methodRows = "method_rows"
    case codes
    case qr
    case tabs
    case footer
    case compact
  }
}

/// The OpenAPI schema `CaptchaChallengeParametersDto`.
struct CaptchaChallengeParameters: Codable, Equatable, Sendable {
  /// Key derivation the browser runs
  let algorithm: String
  /// Random nonce, hex
  let nonce: String
  /// Random salt, hex
  let salt: String
  /// Derivation iterations per attempt
  let cost: Int
  /// Derived key length in bytes
  let keyLength: Int
  /// Hex prefix the derived key of the solution starts with
  let keyPrefix: String
  /// Signature over the expected derived key
  let keySignature: String
  /// When the challenge stops verifying, in seconds since the epoch
  let expiresAt: Int

  enum CodingKeys: String, CodingKey {
    case algorithm
    case nonce
    case salt
    case cost
    case keyLength
    case keyPrefix
    case keySignature
    case expiresAt
  }
}

/// The OpenAPI schema `IdentityUserDto`.
public struct DirectIdentity: Codable, Equatable, Sendable {
  /// The `id` the API sends.
  public let id: String
  /// The `email` the API sends.
  public let email: String
  /// The `first_name` the API sends.
  public let firstName: String
  /// The `last_name` the API sends.
  public let lastName: String

  enum CodingKeys: String, CodingKey {
    case id
    case email
    case firstName = "first_name"
    case lastName = "last_name"
  }
}

/// The OpenAPI schema `IdentityMfaChallengePromptDto`.
struct IdentityMfaChallengePrompt: Codable, Equatable, Sendable {
  /// Opaque random token (256-bit, base64url) the client must return verbatim to a factor-verify
  /// endpoint. Server stores only its SHA-256 hash.
  let challengeToken: String
  /// Factors the caller may use to satisfy this challenge. Order is informational — the client
  /// picks based on what the identity has and what the user prefers.
  let availableFactors: [AvailableFactor]
  /// After this timestamp the challenge is invalid and the client must restart from /login.
  let expiresAt: String

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct AvailableFactor: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let totp = AvailableFactor(rawValue: "totp")
    static let webauthn = AvailableFactor(rawValue: "webauthn")
    static let emailOtp = AvailableFactor(rawValue: "email_otp")
    static let recoveryCode = AvailableFactor(rawValue: "recovery_code")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case challengeToken = "challenge_token"
    case availableFactors = "available_factors"
    case expiresAt = "expires_at"
  }
}

/// The OpenAPI schema `IdentityMfaEnrollmentPromptDto`.
struct IdentityMfaEnrollmentPrompt: Codable, Equatable, Sendable {
  /// Sealed enrollment token — return it verbatim to a `/v1/identity/auth/login/mfa-enroll/*`
  /// endpoint to enroll a first factor and complete login. Carries the identity + the primary amr
  /// proved at login.
  let enrollmentToken: String
  /// Factor types the caller may enroll to satisfy MFA.
  let availableFactors: [AvailableFactor]
  let totp: MfaEnrollmentTotp?

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct AvailableFactor: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let totp = AvailableFactor(rawValue: "totp")
    static let webauthn = AvailableFactor(rawValue: "webauthn")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case enrollmentToken = "enrollment_token"
    case availableFactors = "available_factors"
    case totp
  }
}

/// The OpenAPI schema `IdentityProfileCompletionPromptDto`.
struct IdentityProfileCompletionPrompt: Codable, Equatable, Sendable {
  /// Opaque single-use token that finishes the held sign-in. Return it verbatim to `POST
  /// /v1/identity/auth/login/profile`; it stays usable after a refused answer and expires at
  /// `expires_at`.
  let completionToken: String
  /// The required sign-up fields the person has not answered, in the order the Environment lists
  /// them, shaped as `signup_fields` of `GET /v1/identity/auth/config`.
  let fields: [SignupField]
  /// When the held sign-in lapses; after it, the person signs in again.
  let expiresAt: String

  enum CodingKeys: String, CodingKey {
    case completionToken = "completion_token"
    case fields
    case expiresAt = "expires_at"
  }
}

/// The OpenAPI schema `IdentityLinkableProviderDto`.
public struct LinkableSocialProvider: Codable, Equatable, Sendable {
  /// The provider's slug, for `POST /v1/identity/auth/social-links/:provider/start`.
  public let slug: String
  /// The provider's kind, such as `google`.
  public let kind: String
  /// The provider's display name.
  public let label: String

  enum CodingKeys: String, CodingKey {
    case slug
    case kind
    case label
  }
}

/// The OpenAPI schema `IdentityEnrolledFactorResponseDto`.
public struct EnrolledFactor: Codable, Equatable, Sendable {
  /// The `id` the API sends.
  public let id: String
  /// The `type` the API sends.
  public let type: Kind
  /// The `label` the API sends.
  public let label: String
  /// The `enrolled_at` the API sends.
  public let enrolledAt: String
  /// Last time this factor satisfied a challenge. `null` until the first use.
  public let lastUsedAt: String?
  /// For a passkey, the relying-party id it was created under and the only domain it answers on:
  /// the Environment's `webauthn_rp_id`, or Canopy's own when the Environment names none. `null`
  /// for every other factor type.
  public let webauthnRpID: String?
  /// Whether the factor was enrolled as a second factor. An authenticator app always is. A passkey
  /// is `false` when it was added only to sign in with, which happens where the Account's plan does
  /// not include multi-factor authentication and nothing else asks for a second factor; such a
  /// passkey is still challenged as a second factor wherever MFA is required.
  public let secondFactor: Bool

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct Kind: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `totp`.
    public static let totp = Kind(rawValue: "totp")
    /// `webauthn`.
    public static let webauthn = Kind(rawValue: "webauthn")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case id
    case type
    case label
    case enrolledAt = "enrolled_at"
    case lastUsedAt = "last_used_at"
    case webauthnRpID = "webauthn_rp_id"
    case secondFactor = "second_factor"
  }
}

/// The OpenAPI schema `WebAuthnRequestOptionsDto`.
struct WebAuthnRequestOptions: Codable, Equatable, Sendable {
  /// The relying party id: the domain the credential is bound to.
  let rpId: String
  /// The random challenge the authenticator signs, base64url without padding.
  let challenge: String
  /// The credentials that may answer. Empty for a passkey sign-in, so the authenticator offers
  /// every passkey it holds for the relying party; the person's security keys and passkeys bound to
  /// this relying party for a second factor or a step-up.
  let allowCredentials: [WebAuthnCredentialDescriptor]
  /// How long the ceremony may take, in milliseconds.
  let timeout: Int
  /// Whether the authenticator must verify the person (biometrics or a PIN): `required` for a
  /// passkey sign-in, `preferred` otherwise.
  let userVerification: UserVerification
  /// Which kind of authenticator the client should offer first. Canopy sends none on a request, so
  /// the field is absent there, and an empty list on a registration.
  let hints: [Hint]?
  /// Extension inputs for the ceremony. Canopy asks for none, so the field is absent.
  let extensions: [String: JSONValue]?

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct UserVerification: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let required = UserVerification(rawValue: "required")
    static let preferred = UserVerification(rawValue: "preferred")
    static let discouraged = UserVerification(rawValue: "discouraged")

    let rawValue: String
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct Hint: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let hybrid = Hint(rawValue: "hybrid")
    static let securityKey = Hint(rawValue: "security-key")
    static let clientDevice = Hint(rawValue: "client-device")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case rpId
    case challenge
    case allowCredentials
    case timeout
    case userVerification
    case hints
    case extensions
  }
}

/// The OpenAPI schema `WebAuthnAssertionCredentialDto`.
struct WebAuthnAssertionCredential: Codable, Equatable, Sendable {
  /// The credential's id, base64url without padding.
  let id: String
  /// The credential's raw id, base64url without padding: the same text as `id`.
  let rawId: String
  /// The authenticator's assertion.
  let response: WebAuthnAssertionResponse
  /// Whether the authenticator is built into the device (`platform`) or separate from it
  /// (`cross-platform`), when the platform reports it.
  let authenticatorAttachment: AuthenticatorAttachment?
  /// The extension outputs the platform reported, as it reported them. Canopy reads none of them.
  let clientExtensionResults: [String: JSONValue]?
  /// Always `public-key`.
  let type: Kind

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct AuthenticatorAttachment: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let platform = AuthenticatorAttachment(rawValue: "platform")
    static let crossPlatform = AuthenticatorAttachment(rawValue: "cross-platform")

    let rawValue: String
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct Kind: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let publicKey = Kind(rawValue: "public-key")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case id
    case rawId
    case response
    case authenticatorAttachment
    case clientExtensionResults
    case type
  }
}

/// The OpenAPI schema `WebAuthnCredentialDescriptorDto`.
struct WebAuthnCredentialDescriptor: Codable, Equatable, Sendable {
  /// The credential's id, base64url without padding.
  let id: String
  /// Always `public-key`.
  let type: Kind
  /// How the authenticator holding the credential is reached, when known. Canopy names none today,
  /// so the field is absent.
  let transports: [Transport]?

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct Kind: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let publicKey = Kind(rawValue: "public-key")

    let rawValue: String
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct Transport: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let ble = Transport(rawValue: "ble")
    static let cable = Transport(rawValue: "cable")
    static let hybrid = Transport(rawValue: "hybrid")
    static let `internal` = Transport(rawValue: "internal")
    static let nfc = Transport(rawValue: "nfc")
    static let smartCard = Transport(rawValue: "smart-card")
    static let usb = Transport(rawValue: "usb")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case id
    case type
    case transports
  }
}

/// The OpenAPI schema `WebAuthnCreationOptionsDto`.
struct WebAuthnCreationOptions: Codable, Equatable, Sendable {
  /// The random challenge the authenticator signs, base64url without padding.
  let challenge: String
  /// The relying party the credential is created for.
  let rp: WebAuthnRelyingParty
  /// The person the credential is created for.
  let user: WebAuthnUserEntity
  /// The key types the relying party accepts, most preferred first.
  let pubKeyCredParams: [WebAuthnCredentialParameters]
  /// How long the ceremony may take, in milliseconds.
  let timeout: Int
  /// The attestation the relying party asks for: always `none`.
  let attestation: Attestation
  /// The person's credentials already bound to this relying party, which the authenticator must not
  /// register again.
  let excludeCredentials: [WebAuthnCredentialDescriptor]
  /// What the authenticator must be able to do.
  let authenticatorSelection: WebAuthnAuthenticatorSelection
  /// Extension inputs for the registration: Canopy asks for `credProps`, which reports whether the
  /// credential is discoverable.
  let extensions: WebAuthnRegistrationExtensions
  /// Which kind of authenticator the client should offer first. Canopy sends none on a request, so
  /// the field is absent there, and an empty list on a registration.
  let hints: [Hint]

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct Attestation: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let none = Attestation(rawValue: "none")

    let rawValue: String
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct Hint: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let hybrid = Hint(rawValue: "hybrid")
    static let securityKey = Hint(rawValue: "security-key")
    static let clientDevice = Hint(rawValue: "client-device")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case challenge
    case rp
    case user
    case pubKeyCredParams
    case timeout
    case attestation
    case excludeCredentials
    case authenticatorSelection
    case extensions
    case hints
  }
}

/// The OpenAPI schema `WebAuthnAttestationCredentialDto`.
struct WebAuthnAttestationCredential: Codable, Equatable, Sendable {
  /// The credential's id, base64url without padding.
  let id: String
  /// The credential's raw id, base64url without padding: the same text as `id`.
  let rawId: String
  /// The authenticator's attestation.
  let response: WebAuthnAttestationResponse
  /// Whether the authenticator is built into the device (`platform`) or separate from it
  /// (`cross-platform`), when the platform reports it.
  let authenticatorAttachment: AuthenticatorAttachment?
  /// The extension outputs the platform reported, as it reported them. Canopy reads none of them.
  let clientExtensionResults: [String: JSONValue]?
  /// Always `public-key`.
  let type: Kind

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct AuthenticatorAttachment: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let platform = AuthenticatorAttachment(rawValue: "platform")
    static let crossPlatform = AuthenticatorAttachment(rawValue: "cross-platform")

    let rawValue: String
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct Kind: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let publicKey = Kind(rawValue: "public-key")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case id
    case rawId
    case response
    case authenticatorAttachment
    case clientExtensionResults
    case type
  }
}

/// The OpenAPI schema `SignupFieldProblemDto`.
public struct SignupFieldProblem: Codable, Equatable, Sendable {
  /// The refused field: `first_name`, `last_name`, or the key of a field of the Environment's own.
  public let key: String
  /// What is wrong: `required` (left out or empty), `not_asked` (a field the person is not asked),
  /// `not_editable` (a field the person may not change), `not_text`, `not_a_number`,
  /// `not_a_boolean`, `not_a_choice`, `too_long` (with `max_length`), `too_low` (with `min`),
  /// `too_high` (with `max`), `not_one_line` or `pattern`.
  public let code: Code
  /// The longest answer the field takes, in characters. Present with `too_long` only.
  public let maxLength: Int?
  /// The lowest number the field takes. Present with `too_low` only.
  public let min: Double?
  /// The highest number the field takes. Present with `too_high` only.
  public let max: Double?
  /// Canopy's own English sentence for the problem, for a log rather than a person.
  public let message: String

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct Code: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `required`.
    public static let required = Code(rawValue: "required")
    /// `not_asked`.
    public static let notAsked = Code(rawValue: "not_asked")
    /// `not_editable`.
    public static let notEditable = Code(rawValue: "not_editable")
    /// `not_text`.
    public static let notText = Code(rawValue: "not_text")
    /// `not_a_number`.
    public static let notANumber = Code(rawValue: "not_a_number")
    /// `not_a_boolean`.
    public static let notABoolean = Code(rawValue: "not_a_boolean")
    /// `not_a_choice`.
    public static let notAChoice = Code(rawValue: "not_a_choice")
    /// `too_long`.
    public static let tooLong = Code(rawValue: "too_long")
    /// `too_low`.
    public static let tooLow = Code(rawValue: "too_low")
    /// `too_high`.
    public static let tooHigh = Code(rawValue: "too_high")
    /// `not_one_line`.
    public static let notOneLine = Code(rawValue: "not_one_line")
    /// `pattern`.
    public static let pattern = Code(rawValue: "pattern")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case key
    case code
    case maxLength = "max_length"
    case min
    case max
    case message
  }
}

/// The OpenAPI schema `SignupFieldChoiceResponseDto`.
public struct SignupFieldChoice: Codable, Equatable, Sendable {
  /// What is stored as a person's answer.
  public let value: String
  /// What the person reads.
  public let label: String

  enum CodingKeys: String, CodingKey {
    case value
    case label
  }
}

/// The OpenAPI schema `IdentityAuthThemeStatusesDto`.
public struct DirectAuthThemeStatuses: Codable, Equatable, Sendable {
  /// Errors and refusals.
  public let red: DirectAuthThemeStatus
  /// Success.
  public let green: DirectAuthThemeStatus
  /// Warnings.
  public let amber: DirectAuthThemeStatus

  enum CodingKeys: String, CodingKey {
    case red
    case green
    case amber
  }
}

/// The OpenAPI schema `IdentityAuthThemeShadowLayerDto`.
public struct DirectAuthThemeShadowLayer: Codable, Equatable, Sendable {
  /// Horizontal offset, in px.
  public let x: Double
  /// Vertical offset, in px.
  public let y: Double
  /// Blur, in px, as CSS draws it: about twice the radius SwiftUI and Compose take.
  public let blur: Double
  /// Spread, in px: how far the shadow grows (or, negative, shrinks) before it blurs.
  public let spread: Double
  /// Six-digit hex.
  public let color: String
  /// From 0 to 1.
  public let opacity: Double

  enum CodingKeys: String, CodingKey {
    case x
    case y
    case blur
    case spread
    case color
    case opacity
  }
}

/// The OpenAPI schema `IdentityAuthThemeFontDto`.
public struct DirectAuthThemeFont: Codable, Equatable, Sendable {
  /// The family's name, as people know it.
  public let family: String
  /// Which system font stands in where the app has no such family.
  public let kind: Kind

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct Kind: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `sans-serif`.
    public static let sansSerif = Kind(rawValue: "sans-serif")
    /// `serif`.
    public static let serif = Kind(rawValue: "serif")
    /// `monospace`.
    public static let monospace = Kind(rawValue: "monospace")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case family
    case kind
  }
}

/// The OpenAPI schema `IdentityAuthThemeLogoDto`.
public struct DirectAuthThemeLogo: Codable, Equatable, Sendable {
  /// `full`: a logo carrying the product name, drawn alone, at most `metrics.brand.logo_max_height`
  /// tall and `logo_max_width` wide. `icon`: a square mark drawn at `metrics.brand.icon_size` with
  /// the `icon` radius, the name beside it.
  public let kind: Kind
  /// The light look's logo, an https address.
  public let url: String
  /// The dark look's logo: its own where the Environment set one, the light look's otherwise.
  public let darkURL: String
  /// Its accessibility label: the product name, or empty where the name is drawn beside it.
  public let alt: String

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  public struct Kind: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    /// `full`.
    public static let full = Kind(rawValue: "full")
    /// `icon`.
    public static let icon = Kind(rawValue: "icon")

    /// The value as the API sends it.
    public let rawValue: String

    /// A value as the API sends it, whether or not a constant above names it.
    public init(rawValue: String) {
      self.rawValue = rawValue
    }
  }

  enum CodingKeys: String, CodingKey {
    case kind
    case url
    case darkURL = "dark_url"
    case alt
  }
}

/// The OpenAPI schema `IdentityAuthThemeTextMetricsDto`.
public struct DirectAuthThemeTextMetrics: Codable, Equatable, Sendable {
  /// Body text size.
  public let fontSize: Double
  /// Body line height, as a multiple of the size.
  public let lineHeight: Double

  enum CodingKeys: String, CodingKey {
    case fontSize = "font_size"
    case lineHeight = "line_height"
  }
}

/// The OpenAPI schema `IdentityAuthThemeCardMetricsDto`.
public struct DirectAuthThemeCardMetrics: Codable, Equatable, Sendable {
  /// Space inside the card above its content.
  public let paddingTop: Double
  /// Space inside the card at each side.
  public let paddingInline: Double
  /// Space inside the card below its content.
  public let paddingBottom: Double
  /// The widest the column, and so the card, is drawn.
  public let maxWidth: Double
  /// The widest a list screen's wider card is drawn.
  public let wideMaxWidth: Double
  /// Space between the card and what stands above and under it in its column.
  public let columnGap: Double
  /// Space above and below the column.
  public let pagePaddingBlock: Double
  /// Space at each side of the column.
  public let pagePaddingInline: Double

  enum CodingKeys: String, CodingKey {
    case paddingTop = "padding_top"
    case paddingInline = "padding_inline"
    case paddingBottom = "padding_bottom"
    case maxWidth = "max_width"
    case wideMaxWidth = "wide_max_width"
    case columnGap = "column_gap"
    case pagePaddingBlock = "page_padding_block"
    case pagePaddingInline = "page_padding_inline"
  }
}

/// The OpenAPI schema `IdentityAuthThemeBrandMetricsDto`.
public struct DirectAuthThemeBrandMetrics: Codable, Equatable, Sendable {
  /// Space under the mark.
  public let marginBottom: Double
  /// The tallest a full logo is drawn.
  public let logoMaxHeight: Double
  /// The widest a full logo is drawn.
  public let logoMaxWidth: Double
  /// The width and height of an icon logo.
  public let iconSize: Double
  /// Space between an icon logo and the name beside it.
  public let iconGap: Double
  /// The product name's size, set in the heading font.
  public let wordmarkFontSize: Double
  /// The product name's weight.
  public let wordmarkFontWeight: Int
  /// The product name's letter spacing, in em.
  public let wordmarkLetterSpacing: Double

  enum CodingKeys: String, CodingKey {
    case marginBottom = "margin_bottom"
    case logoMaxHeight = "logo_max_height"
    case logoMaxWidth = "logo_max_width"
    case iconSize = "icon_size"
    case iconGap = "icon_gap"
    case wordmarkFontSize = "wordmark_font_size"
    case wordmarkFontWeight = "wordmark_font_weight"
    case wordmarkLetterSpacing = "wordmark_letter_spacing"
  }
}

/// The OpenAPI schema `IdentityAuthThemeHeadingMetricsDto`.
public struct DirectAuthThemeHeadingMetrics: Codable, Equatable, Sendable {
  /// Heading size, set in the heading font.
  public let fontSize: Double
  /// Heading weight.
  public let fontWeight: Int
  /// Heading line height, as a multiple of the size.
  public let lineHeight: Double
  /// Heading letter spacing, in em.
  public let letterSpacing: Double
  /// Space between the heading and the muted line under it.
  public let subtitleGap: Double
  /// The width and height of the icon tile above an outcome's heading.
  public let markSize: Double
  /// The icon's size in that tile.
  public let markIconSize: Double
  /// Space under that tile.
  public let markGap: Double
  /// The size of the pill above a heading, such as an invitation's.
  public let contextFontSize: Double
  /// Space under that pill.
  public let contextGap: Double

  enum CodingKeys: String, CodingKey {
    case fontSize = "font_size"
    case fontWeight = "font_weight"
    case lineHeight = "line_height"
    case letterSpacing = "letter_spacing"
    case subtitleGap = "subtitle_gap"
    case markSize = "mark_size"
    case markIconSize = "mark_icon_size"
    case markGap = "mark_gap"
    case contextFontSize = "context_font_size"
    case contextGap = "context_gap"
  }
}

/// The OpenAPI schema `IdentityAuthThemeSpacingMetricsDto`.
public struct DirectAuthThemeSpacingMetrics: Codable, Equatable, Sendable {
  /// Space between the heading and the screen's form.
  public let bodyGap: Double
  /// Space between one field, button or block of the form and the next.
  public let fieldGap: Double
  /// Space between the heading and a message above the form.
  public let alertGap: Double
  /// Space between that message and the form.
  public let alertBodyGap: Double

  enum CodingKeys: String, CodingKey {
    case bodyGap = "body_gap"
    case fieldGap = "field_gap"
    case alertGap = "alert_gap"
    case alertBodyGap = "alert_body_gap"
  }
}

/// The OpenAPI schema `IdentityAuthThemeFieldsMetricsDto`.
public struct DirectAuthThemeFieldsMetrics: Codable, Equatable, Sendable {
  /// Label size.
  public let labelFontSize: Double
  /// Label weight.
  public let labelFontWeight: Int
  /// Space between the label and the box.
  public let labelGap: Double
  /// The box's height.
  public let height: Double
  /// The box's border width.
  public let borderWidth: Double
  /// Space above and below the text in the box.
  public let paddingBlock: Double
  /// Space at each side of the text in the box.
  public let paddingInline: Double
  /// The typed text's size.
  public let fontSize: Double
  /// Letter spacing of a code typed into a code field, in em, set in the system monospace font.
  public let codeLetterSpacing: Double
  /// The ring drawn in the focus color around a focused box, outside its border.
  public let focusRingWidth: Double
  /// The halo drawn in the stronger tint around that ring.
  public let focusHaloWidth: Double
  /// A hint's size, in the muted text color.
  public let hintFontSize: Double
  /// Space above a hint.
  public let hintGap: Double
  /// A field's refusal size, in the error color.
  public let errorFontSize: Double
  /// A field's refusal weight.
  public let errorFontWeight: Int
  /// Space above a field's refusal.
  public let errorGap: Double
  /// The icon beside a field's refusal.
  public let errorIconSize: Double
  /// Space between two fields drawn side by side, such as first and last name.
  public let pairGap: Double
  /// How many columns fields drawn side by side take.
  public let pairColumns: Int

  enum CodingKeys: String, CodingKey {
    case labelFontSize = "label_font_size"
    case labelFontWeight = "label_font_weight"
    case labelGap = "label_gap"
    case height
    case borderWidth = "border_width"
    case paddingBlock = "padding_block"
    case paddingInline = "padding_inline"
    case fontSize = "font_size"
    case codeLetterSpacing = "code_letter_spacing"
    case focusRingWidth = "focus_ring_width"
    case focusHaloWidth = "focus_halo_width"
    case hintFontSize = "hint_font_size"
    case hintGap = "hint_gap"
    case errorFontSize = "error_font_size"
    case errorFontWeight = "error_font_weight"
    case errorGap = "error_gap"
    case errorIconSize = "error_icon_size"
    case pairGap = "pair_gap"
    case pairColumns = "pair_columns"
  }
}

/// The OpenAPI schema `IdentityAuthThemeButtonsMetricsDto`.
public struct DirectAuthThemeButtonsMetrics: Codable, Equatable, Sendable {
  /// A button's height.
  public let height: Double
  /// Space above and below a button's label.
  public let paddingBlock: Double
  /// Space at each side of a button's label.
  public let paddingInline: Double
  /// A button's label size.
  public let fontSize: Double
  /// A button's label weight.
  public let fontWeight: Int
  /// Space between a button's icon and its label.
  public let gap: Double
  /// A button's icon.
  public let iconSize: Double
  /// A button's border width: the secondary button's border is drawn in the field border color.
  public let borderWidth: Double
  /// A small button's height.
  public let smallHeight: Double
  /// Space above and below a small button's label.
  public let smallPaddingBlock: Double
  /// Space at each side of a small button's label.
  public let smallPaddingInline: Double
  /// A small button's label size.
  public let smallFontSize: Double
  /// Space between one social sign-in button and the next.
  public let socialGap: Double
  /// A social sign-in button's mark.
  public let socialIconSize: Double
  /// Space between that mark and the label.
  public let socialIconGap: Double
  /// Space between buttons drawn side by side.
  public let actionsGap: Double

  enum CodingKeys: String, CodingKey {
    case height
    case paddingBlock = "padding_block"
    case paddingInline = "padding_inline"
    case fontSize = "font_size"
    case fontWeight = "font_weight"
    case gap
    case iconSize = "icon_size"
    case borderWidth = "border_width"
    case smallHeight = "small_height"
    case smallPaddingBlock = "small_padding_block"
    case smallPaddingInline = "small_padding_inline"
    case smallFontSize = "small_font_size"
    case socialGap = "social_gap"
    case socialIconSize = "social_icon_size"
    case socialIconGap = "social_icon_gap"
    case actionsGap = "actions_gap"
  }
}

/// The OpenAPI schema `IdentityAuthThemeLinksMetricsDto`.
public struct DirectAuthThemeLinksMetrics: Codable, Equatable, Sendable {
  /// The size of a screen's links under its form.
  public let fontSize: Double
  /// A link's weight.
  public let fontWeight: Int
  /// Space between one of those links and the next.
  public let gap: Double
  /// How far under the text a link's underline is drawn.
  public let underlineOffset: Double
  /// A link's underline thickness.
  public let underlineThickness: Double
  /// The size of the word in a divider such as "or".
  public let dividerFontSize: Double
  /// Space between that word and the lines at each side.
  public let dividerGap: Double

  enum CodingKeys: String, CodingKey {
    case fontSize = "font_size"
    case fontWeight = "font_weight"
    case gap
    case underlineOffset = "underline_offset"
    case underlineThickness = "underline_thickness"
    case dividerFontSize = "divider_font_size"
    case dividerGap = "divider_gap"
  }
}

/// The OpenAPI schema `IdentityAuthThemeAlertsMetricsDto`.
public struct DirectAuthThemeAlertsMetrics: Codable, Equatable, Sendable {
  /// Space above and below the message's text.
  public let paddingBlock: Double
  /// Space at each side of the message's text.
  public let paddingInline: Double
  /// The message's size.
  public let fontSize: Double
  /// The message's line height, as a multiple of the size.
  public let lineHeight: Double
  /// Space between the message's icon and its text.
  public let gap: Double
  /// The message's icon.
  public let iconSize: Double
  /// A titled message's title weight.
  public let titleFontWeight: Int

  enum CodingKeys: String, CodingKey {
    case paddingBlock = "padding_block"
    case paddingInline = "padding_inline"
    case fontSize = "font_size"
    case lineHeight = "line_height"
    case gap
    case iconSize = "icon_size"
    case titleFontWeight = "title_font_weight"
  }
}

/// The OpenAPI schema `IdentityAuthThemeCheckboxMetricsDto`.
public struct DirectAuthThemeCheckboxMetrics: Codable, Equatable, Sendable {
  /// The box's width and height, in the link color when checked.
  public let size: Double
  /// Space between the box and its label.
  public let gap: Double
  /// The label's size.
  public let fontSize: Double

  enum CodingKeys: String, CodingKey {
    case size
    case gap
    case fontSize = "font_size"
  }
}

/// The OpenAPI schema `IdentityAuthThemeMethodRowsMetricsDto`.
public struct DirectAuthThemeMethodRowsMetrics: Codable, Equatable, Sendable {
  /// Space between one row and the next.
  public let gap: Double
  /// A row's least height.
  public let minHeight: Double
  /// Space above and below a row's content.
  public let paddingBlock: Double
  /// Space at each side of a row's content.
  public let paddingInline: Double
  /// Space between a row's icon tile and its text.
  public let contentGap: Double
  /// The icon tile's width and height.
  public let iconSize: Double
  /// The icon's size in that tile.
  public let iconGlyphSize: Double
  /// A row's title size.
  public let titleFontSize: Double
  /// A row's title weight.
  public let titleFontWeight: Int
  /// A row's detail size, in the muted text color.
  public let detailFontSize: Double

  enum CodingKeys: String, CodingKey {
    case gap
    case minHeight = "min_height"
    case paddingBlock = "padding_block"
    case paddingInline = "padding_inline"
    case contentGap = "content_gap"
    case iconSize = "icon_size"
    case iconGlyphSize = "icon_glyph_size"
    case titleFontSize = "title_font_size"
    case titleFontWeight = "title_font_weight"
    case detailFontSize = "detail_font_size"
  }
}

/// The OpenAPI schema `IdentityAuthThemeCodesMetricsDto`.
public struct DirectAuthThemeCodesMetrics: Codable, Equatable, Sendable {
  /// How many columns the recovery codes are listed in.
  public let columns: Int
  /// A recovery code's size, set in the system monospace font.
  public let fontSize: Double
  /// Space between rows of codes.
  public let rowGap: Double
  /// Space between columns of codes.
  public let columnGap: Double
  /// Space above and below the codes in their panel.
  public let paddingBlock: Double
  /// Space at each side of the codes in their panel.
  public let paddingInline: Double
  /// The setup key's size, set in the system monospace font.
  public let keyFontSize: Double
  /// The setup key's letter spacing, in em.
  public let keyLetterSpacing: Double
  /// Space above and below the setup key in its box.
  public let keyPaddingBlock: Double
  /// Space at each side of the setup key in its box.
  public let keyPaddingInline: Double

  enum CodingKeys: String, CodingKey {
    case columns
    case fontSize = "font_size"
    case rowGap = "row_gap"
    case columnGap = "column_gap"
    case paddingBlock = "padding_block"
    case paddingInline = "padding_inline"
    case keyFontSize = "key_font_size"
    case keyLetterSpacing = "key_letter_spacing"
    case keyPaddingBlock = "key_padding_block"
    case keyPaddingInline = "key_padding_inline"
  }
}

/// The OpenAPI schema `IdentityAuthThemeQrMetricsDto`.
public struct DirectAuthThemeQrMetrics: Codable, Equatable, Sendable {
  /// The ground the code is drawn on, on any card, as six-digit hex: a scanner needs it light.
  public let background: String
  /// The code's width and height, drawn on a white ground on any card, with a border in the line
  /// color.
  public let size: Double
  /// Space between the code and what follows it.
  public let gap: Double

  enum CodingKeys: String, CodingKey {
    case background
    case size
    case gap
  }
}

/// The OpenAPI schema `IdentityAuthThemeTabsMetricsDto`.
public struct DirectAuthThemeTabsMetrics: Codable, Equatable, Sendable {
  /// Space between the heading and the tabs.
  public let marginTop: Double
  /// Space inside the tab bar, around its tabs; the bar is filled with the panel color.
  public let padding: Double
  /// Space between one tab and the next.
  public let gap: Double
  /// A tab's height.
  public let minHeight: Double
  /// A tab's label size.
  public let fontSize: Double
  /// A tab's label weight.
  public let fontWeight: Int

  enum CodingKeys: String, CodingKey {
    case marginTop = "margin_top"
    case padding
    case gap
    case minHeight = "min_height"
    case fontSize = "font_size"
    case fontWeight = "font_weight"
  }
}

/// The OpenAPI schema `IdentityAuthThemeFooterMetricsDto`.
public struct DirectAuthThemeFooterMetrics: Codable, Equatable, Sendable {
  /// The links' size, in the footer color.
  public let fontSize: Double
  /// Space between rows of links.
  public let rowGap: Double
  /// Space between one link and the next.
  public let columnGap: Double
  /// The attribution mark's size.
  public let attributionSize: Double

  enum CodingKeys: String, CodingKey {
    case fontSize = "font_size"
    case rowGap = "row_gap"
    case columnGap = "column_gap"
    case attributionSize = "attribution_size"
  }
}

/// The OpenAPI schema `IdentityAuthThemeCompactMetricsDto`.
public struct DirectAuthThemeCompactMetrics: Codable, Equatable, Sendable {
  /// The narrowest screen, in px, the card is drawn at its full size on. Below it, the values here
  /// replace the ones they name.
  public let breakpoint: Int
  /// The card's shadow: no layers.
  public let cardShadow: [DirectAuthThemeShadowLayer]
  /// Space under the column.
  public let pagePaddingBottom: Double
  /// Space between the card and what stands above and under it.
  public let columnGap: Double
  /// The card's corner radius.
  public let cardRadius: Double
  /// The card's border on its top and sides.
  public let cardBorderWidth: Double
  /// The card's border on its bottom edge, in the line color.
  public let cardBorderBottomWidth: Double
  /// Space inside the card above its content.
  public let cardPaddingTop: Double
  /// Space inside the card at each side.
  public let cardPaddingInline: Double
  /// Space inside the card below its content.
  public let cardPaddingBottom: Double
  /// Heading size.
  public let headingFontSize: Double
  /// How many columns fields drawn side by side take: one, so they stack.
  public let fieldPairColumns: Int
  /// How many columns the recovery codes are listed in.
  public let codesColumns: Int
  /// A recovery code's size.
  public let codesFontSize: Double
  /// A recovery code's letter spacing, in em.
  public let codesLetterSpacing: Double
  /// Space around the codes in their panel.
  public let codesPadding: Double

  enum CodingKeys: String, CodingKey {
    case breakpoint
    case cardShadow = "card_shadow"
    case pagePaddingBottom = "page_padding_bottom"
    case columnGap = "column_gap"
    case cardRadius = "card_radius"
    case cardBorderWidth = "card_border_width"
    case cardBorderBottomWidth = "card_border_bottom_width"
    case cardPaddingTop = "card_padding_top"
    case cardPaddingInline = "card_padding_inline"
    case cardPaddingBottom = "card_padding_bottom"
    case headingFontSize = "heading_font_size"
    case fieldPairColumns = "field_pair_columns"
    case codesColumns = "codes_columns"
    case codesFontSize = "codes_font_size"
    case codesLetterSpacing = "codes_letter_spacing"
    case codesPadding = "codes_padding"
  }
}

/// The OpenAPI schema `IdentityMfaEnrollmentTotpDto`.
public struct MfaEnrollmentTotp: Codable, Equatable, Sendable {
  /// otpauth:// URI for the authenticator app (render as a QR code).
  public let otpauthURI: String
  /// Base32 secret for manual authenticator entry.
  public let manualEntryKey: String

  enum CodingKeys: String, CodingKey {
    case otpauthURI = "otpauth_uri"
    case manualEntryKey = "manual_entry_key"
  }
}

/// The OpenAPI schema `WebAuthnAssertionResponseDto`.
struct WebAuthnAssertionResponse: Codable, Equatable, Sendable {
  /// The client data the authenticator signed over, base64url without padding.
  let clientDataJSON: String
  /// The authenticator data, base64url without padding.
  let authenticatorData: String
  /// The assertion signature, base64url without padding.
  let signature: String
  /// The user handle the credential was created with, base64url without padding. A discoverable
  /// credential (a passkey) returns it.
  let userHandle: String?

  enum CodingKeys: String, CodingKey {
    case clientDataJSON
    case authenticatorData
    case signature
    case userHandle
  }
}

/// The OpenAPI schema `WebAuthnRelyingPartyDto`.
struct WebAuthnRelyingParty: Codable, Equatable, Sendable {
  /// The relying party's name, for the prompt.
  let name: String
  /// The relying party id: the domain the credential is bound to.
  let id: String

  enum CodingKeys: String, CodingKey {
    case name
    case id
  }
}

/// The OpenAPI schema `WebAuthnUserEntityDto`.
struct WebAuthnUserEntity: Codable, Equatable, Sendable {
  /// The person's identity id as bytes, base64url without padding.
  let id: String
  /// The person's email address.
  let name: String
  /// The person's name, or their email address when they have none.
  let displayName: String

  enum CodingKeys: String, CodingKey {
    case id
    case name
    case displayName
  }
}

/// The OpenAPI schema `WebAuthnCredentialParametersDto`.
struct WebAuthnCredentialParameters: Codable, Equatable, Sendable {
  /// A COSE algorithm identifier (`-8` EdDSA, `-7` ES256, `-257` RS256).
  let alg: Int
  /// Always `public-key`.
  let type: Kind

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct Kind: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let publicKey = Kind(rawValue: "public-key")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case alg
    case type
  }
}

/// The OpenAPI schema `WebAuthnAuthenticatorSelectionDto`.
struct WebAuthnAuthenticatorSelection: Codable, Equatable, Sendable {
  /// Whether the authenticator must verify the person: `required` for a passkey added to sign in
  /// with, `preferred` for a second factor.
  let userVerification: UserVerification
  /// Whether the credential is a discoverable one (a passkey): `required` for a passkey added to
  /// sign in with, `preferred` for a second factor.
  let residentKey: ResidentKey
  /// `true` exactly when `residentKey` is `required`, for authenticators that read only the older
  /// member.
  let requireResidentKey: Bool

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct UserVerification: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let required = UserVerification(rawValue: "required")
    static let preferred = UserVerification(rawValue: "preferred")
    static let discouraged = UserVerification(rawValue: "discouraged")

    let rawValue: String
  }

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct ResidentKey: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let required = ResidentKey(rawValue: "required")
    static let preferred = ResidentKey(rawValue: "preferred")
    static let discouraged = ResidentKey(rawValue: "discouraged")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case userVerification
    case residentKey
    case requireResidentKey
  }
}

/// The OpenAPI schema `WebAuthnRegistrationExtensionsDto`.
struct WebAuthnRegistrationExtensions: Codable, Equatable, Sendable {
  /// Always `true`.
  let credProps: Bool

  enum CodingKeys: String, CodingKey {
    case credProps
  }
}

/// The OpenAPI schema `WebAuthnAttestationResponseDto`.
struct WebAuthnAttestationResponse: Codable, Equatable, Sendable {
  /// The client data the authenticator signed over, base64url without padding.
  let clientDataJSON: String
  /// The attestation object, base64url without padding.
  let attestationObject: String
  /// The authenticator data, base64url without padding.
  let authenticatorData: String?
  /// How the new credential's authenticator is reached, when the platform reports it.
  let transports: [Transport]?
  /// The COSE algorithm of the new credential's public key, when the platform reports it.
  let publicKeyAlgorithm: Int?
  /// The new credential's public key in SubjectPublicKeyInfo form, base64url without padding, when
  /// the platform reports it.
  let publicKey: String?

  /// An open set of values: those the document names are the constants below,
  /// and any other value the API sends still decodes, as itself.
  struct Transport: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    static let ble = Transport(rawValue: "ble")
    static let cable = Transport(rawValue: "cable")
    static let hybrid = Transport(rawValue: "hybrid")
    static let `internal` = Transport(rawValue: "internal")
    static let nfc = Transport(rawValue: "nfc")
    static let smartCard = Transport(rawValue: "smart-card")
    static let usb = Transport(rawValue: "usb")

    let rawValue: String
  }

  enum CodingKeys: String, CodingKey {
    case clientDataJSON
    case attestationObject
    case authenticatorData
    case transports
    case publicKeyAlgorithm
    case publicKey
  }
}

/// The OpenAPI schema `IdentityAuthThemeStatusDto`.
public struct DirectAuthThemeStatus: Codable, Equatable, Sendable {
  /// Its icons and text drawn on the card.
  public let accent: String
  /// The fill of a message in it.
  public let tint: String
  /// The border of that message.
  public let line: String
  /// The text of that message.
  public let ink: String

  enum CodingKeys: String, CodingKey {
    case accent
    case tint
    case line
    case ink
  }
}
