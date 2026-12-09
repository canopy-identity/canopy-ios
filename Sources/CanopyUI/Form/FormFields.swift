import Foundation

/// What the person has typed. The address is kept while the form moves between screens; every
/// other value is kept only while its screen stays up.
struct FormFields: Equatable, Sendable {
  var email = ""
  /// The password the person holds now, which a change form asks for beside a new one.
  var currentPassword = ""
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
  /// "Sign out this device too" is ticked.
  var includeThisDevice = false

  /// The values that survive the screen being drawn again after an answer: what the web form
  /// keeps (`email`, the names), not the passwords or codes it reads from the fields once.
  mutating func forgetSecrets() {
    forgetPasswords()
    code = ""
  }

  /// The passwords alone: a refusal that is not about the code leaves the code typed.
  mutating func forgetPasswords() {
    currentPassword = ""
    password = ""
    confirmPassword = ""
  }

  /// Everything but the address, for a new screen.
  mutating func keepOnlyEmail() {
    self = FormFields(email: email)
  }
}
