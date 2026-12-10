import Foundation

extension FormFields {
  /// What a ticked sign-up checkbox holds.
  static let ticked = "true"

  /// The text a control edits, by the key its block names. A key that holds a box to tick reads
  /// as empty and takes nothing.
  subscript(text key: FieldKey) -> String {
    get {
      switch key {
      case .email:
        return email
      case .currentPassword:
        return currentPassword
      case .password:
        return password
      case .confirmPassword:
        return confirmPassword
      case .code:
        return code
      case .firstName:
        return firstName
      case .lastName:
        return lastName
      case .factorLabel:
        return factorLabel
      case .profile(let name):
        return profile[name] ?? ""
      case .acknowledgement, .rememberDevice, .includeThisDevice:
        return ""
      }
    }
    set {
      switch key {
      case .email:
        email = newValue
      case .currentPassword:
        currentPassword = newValue
      case .password:
        password = newValue
      case .confirmPassword:
        confirmPassword = newValue
      case .code:
        code = newValue
      case .firstName:
        firstName = newValue
      case .lastName:
        lastName = newValue
      case .factorLabel:
        factorLabel = newValue
      case .profile(let name):
        profile[name] = newValue
      case .acknowledgement, .rememberDevice, .includeThisDevice:
        break
      }
    }
  }

  /// Whether the box a key names is ticked: the acknowledgement, "Remember this device", or a
  /// sign-up checkbox (held as `"true"`).
  subscript(check key: FieldKey) -> Bool {
    get {
      switch key {
      case .acknowledgement:
        return acknowledged
      case .rememberDevice:
        return rememberDevice
      case .includeThisDevice:
        return includeThisDevice
      case .profile(let name):
        return profile[name] == Self.ticked
      default:
        return false
      }
    }
    set {
      switch key {
      case .acknowledgement:
        acknowledged = newValue
      case .rememberDevice:
        rememberDevice = newValue
      case .includeThisDevice:
        includeThisDevice = newValue
      case .profile(let name):
        profile[name] = newValue ? Self.ticked : ""
      default:
        break
      }
    }
  }
}
