import SwiftUI

/// A one-time or recovery code, as the web form's `codeField` draws it: a text field set in
/// monospace with the code's letter spacing, reading left to right in any language, its keyboard
/// and suggestions from its role (a six-digit code offers the one from Messages or Mail).
struct CodeFieldBlockView: View {
  let theme: ResolvedTheme
  let block: FieldBlock
  @Binding var text: String
  let focus: FocusState<FieldKey?>.Binding
  let onReturn: FieldReturn
  let perform: (FormAction) -> Void

  var body: some View {
    TextFieldBlockView(
      theme: theme, block: block, text: $text, focus: focus, onReturn: onReturn,
      perform: perform, mono: true)
  }
}
