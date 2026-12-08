import Canopy
import SwiftUI

/// What the form shows before it has a screen: a spinner while it loads, or, when the first load
/// failed, the sentence that says so and the button that loads it again, with Cancel when the app
/// asked for one. With the Environment's look already read (a load tried again), both are drawn
/// in it, the failure as a screen of the form; before that, in the platform's own plain style.
struct FormStatusView: View {
  enum Status: Equatable {
    case loading
    case failed(LoadFailure, showsCancel: Bool)
  }

  let status: Status
  let theme: DirectAuthTheme?
  var appearance = CanopySignInAppearance()
  let perform: (FormAction) -> Void

  @Environment(\.colorScheme) private var systemScheme

  var body: some View {
    if let theme {
      themed(theme)
        .modifier(
          FixedScheme(
            scheme: FixedScheme.scheme(theme: theme, appearance: appearance, system: systemScheme))
        )
    } else {
      plain
    }
  }

  @ViewBuilder private func themed(_ theme: DirectAuthTheme) -> some View {
    switch status {
    case .loading:
      GeometryReader { proxy in
        let resolved = ResolvedTheme(
          theme: theme, environmentScheme: systemScheme, width: proxy.size.width,
          appearance: appearance)

        ZStack {
          resolved.colors.background.color
            .ignoresSafeArea()
          ProgressView()
            .modifier(FormTint(theme: resolved))
        }
      }
    case .failed(let failure, let showsCancel):
      ScreenView(
        content: failure.content(showsCancel: showsCancel), theme: theme, appearance: appearance,
        fields: .constant(SignInFields()), perform: perform)
    }
  }

  @ViewBuilder private var plain: some View {
    switch status {
    case .loading:
      ProgressView()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    case .failed(let failure, let showsCancel):
      VStack {
        Text(failure.message)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)

        Button(failure.retry) {
          perform(.retryLoad)
        }
        .buttonStyle(.bordered)

        if showsCancel {
          Button(failure.cancel) {
            perform(.cancel)
          }
        }
      }
      .padding()
      .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }
}
