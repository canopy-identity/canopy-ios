import Canopy
import Foundation

extension Screens {
  /// Signed in, from the last step until the app moves on: a success mark and who is signed
  /// in, so a screen closing over the form does not read as a sign-in that failed.
  func signedIn(_ identity: DirectIdentity) -> ScreenContent {
    ScreenContent(
      heading: t(.profileSignedInAs, ["email": .init(identity.email)]),
      mark: ScreenMark(icon: .success, tone: .success)
    )
  }
}
