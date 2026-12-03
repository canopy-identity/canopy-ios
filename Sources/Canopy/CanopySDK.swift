/// Facts about the Canopy SDK itself.
public enum CanopySDK {
  /// The version of this SDK: a plain `MAJOR.MINOR.PATCH`, the same string as
  /// the tag it is released under.
  ///
  /// The release workflow refuses a tag that differs from this value, so it is
  /// changed only as part of preparing a release (see `CONTRIBUTING.md`).
  public static let version = "0.2.0"
}
