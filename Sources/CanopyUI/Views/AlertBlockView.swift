import SwiftUI

/// A message: an error, a success or a warning, as `.hp-alert` draws it in its status color's
/// tint, edge and ink, with the tone's mark and an optional bold title. A screen reader hears it
/// each time it appears or changes.
struct AlertBlockView: View {
  let theme: ResolvedTheme
  let message: FormMessage

  private var scale = FormScale()

  init(theme: ResolvedTheme, message: FormMessage) {
    self.theme = theme
    self.message = message
  }

  var body: some View {
    let alerts = theme.metrics.alerts
    let size = scale(alerts.fontSize)

    AlertPanel(theme: theme, tone: message.tone) {
      VStack(
        alignment: .leading,
        spacing: ResolvedTheme.lineSpacing(between: size, and: size, lineHeight: alerts.lineHeight)
      ) {
        if let title = message.title {
          AlertWords(theme: theme, text: title, weight: alerts.titleFontWeight)
        }

        AlertWords(theme: theme, text: message.text, weight: ResolvedTheme.Weight.regular)
      }
    }
    .accessibilityElement(children: .combine)
    .onAppear {
      announce(message)
    }
    // The new message from the closure's argument: the closure holds the view from before the
    // change.
    .onChange(of: message) { changed in
      announce(changed)
    }
  }

  private func announce(_ message: FormMessage) {
    let spoken = [message.title, message.text].compactMap { $0 }.joined(separator: ". ")

    FormAnnouncer.announce(spoken)
  }
}

/// The panel a message stands in: its status color's tint and edge, the tone's mark on the start
/// side, and the words beside it in the status ink. The list of refused fields wears it too.
struct AlertPanel<Words: View>: View {
  let theme: ResolvedTheme
  let tone: FormMessage.Tone
  @ViewBuilder let words: () -> Words

  private var scale = FormScale()

  init(theme: ResolvedTheme, tone: FormMessage.Tone, @ViewBuilder words: @escaping () -> Words) {
    self.theme = theme
    self.tone = tone
    self.words = words
  }

  private var status: ResolvedStatus {
    switch tone {
    case .error:
      return theme.colors.red
    case .success:
      return theme.colors.green
    case .warning:
      return theme.colors.amber
    }
  }

  /// The mark's color: the app's or theme's error and success colors where the stylesheet lets
  /// them through (`.hp-alert--error svg`), the amber accent for a warning.
  private var markColor: ThemeColor {
    switch tone {
    case .error:
      return theme.colors.error
    case .success:
      return theme.colors.green.accent
    case .warning:
      return theme.colors.amber.accent
    }
  }

  var body: some View {
    let alerts = theme.metrics.alerts

    HStack(alignment: .top, spacing: CGFloat(alerts.gap)) {
      FormSymbol.image(FormSymbol.name(tone), size: scale(alerts.iconSize))
        .foregroundStyle(markColor.color)
        .padding(.top, ResolvedTheme.Alert.iconLift)

      words()
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    .foregroundStyle(status.ink.color)
    .padding(.vertical, CGFloat(alerts.paddingBlock))
    .padding(.horizontal, CGFloat(alerts.paddingInline))
    .formPanel(fill: status.tint, line: status.line, radius: theme.radius.control)
  }
}

/// A line of a message's words, in the message's size and line height.
struct AlertWords: View {
  let theme: ResolvedTheme
  let text: String
  let weight: Int
  /// Whether the words wrap only between words, as a title's do.
  let wholeWords: Bool

  private var scale = FormScale()

  init(theme: ResolvedTheme, text: String, weight: Int, wholeWords: Bool = false) {
    self.theme = theme
    self.text = text
    self.weight = weight
    self.wholeWords = wholeWords
  }

  var body: some View {
    let alerts = theme.metrics.alerts
    let size = scale(alerts.fontSize)
    let words = Text(text).font(theme.body(size, weight))

    Group {
      if wholeWords {
        words.wholeWords(text)
      } else {
        words
      }
    }
    .lineSpacing(ResolvedTheme.lineSpacing(size: size, lineHeight: alerts.lineHeight))
    .multilineTextAlignment(.leading)
    .fixedSize(horizontal: false, vertical: true)
  }
}
