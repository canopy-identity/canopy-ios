import Foundation

extension LoadFailure {
  /// The screen a failed first load shows, as `#failed`: one sentence and the button that loads
  /// the form again, in the words held for the language or the built-in English, and the Cancel
  /// control when the app asked for one. The footer is drawn under it as on every screen, when
  /// the configuration and the words were read before the load failed.
  func content(showsCancel: Bool) -> ScreenContent {
    ScreenContent(
      heading: nil,
      // The sentence is a paragraph of its own above the part that holds the button, as
      // `#failed` draws them.
      sections: [
        [.paragraph(message)],
        [
          .button(
            ButtonBlock(
              label: retry, action: .retryLoad, style: .secondary, isMain: true,
              accessibilityLabel: retry))
        ],
      ],
      cancel: showsCancel
        ? LinkBlock(label: cancel, action: .cancel, accessibilityLabel: cancel) : nil,
      footer: footer
    )
  }
}
