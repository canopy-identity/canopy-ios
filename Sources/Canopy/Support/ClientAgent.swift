import Foundation

#if canImport(Darwin)
  import Darwin
#endif

/// The `User-Agent` every request the SDK makes carries:
/// `<app name>/<app version> (<device>; <system> <system version>) Canopy-iOS/<SDK version>`, such
/// as `FieldNotes/2.4 (iPhone; iOS 18.2) Canopy-iOS/0.3.0`. The API records it on the sessions
/// and devices the app signs in, and the account form names them from it, as the hosted page
/// does: "iOS" on a phone's icon rather than an unknown device.
///
/// A request that already names a `User-Agent` keeps its own.
enum ClientAgent {
  /// Built once, from the app's bundle and the device.
  static let value = describe(
    app: Bundle.main.infoDictionary ?? [:], device: device, system: system,
    version: ProcessInfo.processInfo.operatingSystemVersion)

  /// The agent for `app`'s Info.plist values on `device` running `system` at `version`.
  static func describe(
    app info: [String: Any], device: String, system: String, version: OperatingSystemVersion
  ) -> String {
    let name =
      [info["CFBundleDisplayName"], info["CFBundleName"], info["CFBundleIdentifier"]]
      .compactMap { ($0 as? String).map(token) }
      .first { !$0.isEmpty } ?? "App"
    let appVersion = (info["CFBundleShortVersionString"] as? String).map(token) ?? ""
    let product = appVersion.isEmpty ? name : "\(name)/\(appVersion)"
    var systemVersion = "\(version.majorVersion).\(version.minorVersion)"

    if version.patchVersion > 0 {
      systemVersion += ".\(version.patchVersion)"
    }

    return "\(product) (\(device); \(system) \(systemVersion)) Canopy-iOS/\(CanopySDK.version)"
  }

  /// `request` with the SDK's agent, unless it names one of its own.
  static func applied(to request: HTTPRequest) -> HTTPRequest {
    guard
      !request.headers.keys.contains(where: {
        $0.caseInsensitiveCompare("User-Agent") == .orderedSame
      })
    else {
      return request
    }

    var named = request

    named.headers["User-Agent"] = value

    return named
  }

  /// `text` as an HTTP token (RFC 9110): the characters a product name may hold, with spaces
  /// and anything else left out, so the header is plain ASCII.
  static func token(_ text: String) -> String {
    let allowed = Set(
      "!#$%&'*+-.^_`|~0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz")

    return String(text.filter { allowed.contains($0) })
  }

  /// The kind of device: iPhone, iPad, iPod touch or Mac, read from its model identifier
  /// (`iPhone16,1`), the simulated one's in the Simulator.
  static var device: String {
    #if os(macOS) || targetEnvironment(macCatalyst)
      return "Mac"
    #else
      if ProcessInfo.processInfo.isiOSAppOnMac {
        return "Mac"
      }

      return kind(
        ofModel: ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? machine)
    #endif
  }

  /// The device kind a model identifier names: an iPad's or an iPod touch's, else an iPhone,
  /// the only other device iOS runs on.
  static func kind(ofModel model: String) -> String {
    if model.hasPrefix("iPad") {
      return "iPad"
    }

    if model.hasPrefix("iPod") {
      return "iPod touch"
    }

    return "iPhone"
  }

  /// The operating system's name, as the device's own settings say it.
  static var system: String {
    #if os(macOS) || targetEnvironment(macCatalyst)
      return "macOS"
    #else
      if ProcessInfo.processInfo.isiOSAppOnMac {
        return "macOS"
      }

      return device == "iPad" ? "iPadOS" : "iOS"
    #endif
  }

  /// The hardware model identifier, such as `iPhone16,1`.
  private static var machine: String {
    var info = utsname()

    uname(&info)

    return withUnsafeBytes(of: &info.machine) { raw in
      String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
    }
  }
}
