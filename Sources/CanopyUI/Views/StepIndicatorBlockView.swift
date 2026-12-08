import SwiftUI

/// Where the reader is in a run of steps, as the web form's `stepIndicator` draws it: the count
/// on the end side, a bar of one segment per step (done, current, to come), and the names under
/// it with the done ones ticked; the names are left out on the compact card
/// (`.hp-progress__labels{display:none}`). A screen reader hears the indicator's name, each
/// step's name as it stands, and the count.
struct StepIndicatorBlockView: View {
  let theme: ResolvedTheme
  let progress: StepProgress

  private var scale = FormScale()

  init(theme: ResolvedTheme, progress: StepProgress) {
    self.theme = theme
    self.progress = progress
  }

  private typealias Sheet = ResolvedTheme.Progress

  var body: some View {
    VStack(alignment: .leading, spacing: Sheet.gap) {
      HStack {
        Spacer(minLength: .zero)
        Text(progress.count)
          .font(theme.body(scale(Sheet.countFontSize), ResolvedTheme.Weight.semibold))
          .monospacedDigit()
          .foregroundStyle(theme.colors.textMuted.color)
      }
      .frame(minHeight: scale(Sheet.topMinHeight))

      HStack(spacing: Sheet.segmentGap) {
        ForEach(Array(progress.steps.enumerated()), id: \.offset) { _, step in
          RoundedRectangle(cornerRadius: Sheet.segmentRadius, style: .continuous)
            .fill(segmentColor(step.status).color)
            .opacity(step.status == .done ? Sheet.doneOpacity : ResolvedTheme.opaque)
            .frame(height: Sheet.segmentHeight)
            .frame(maxWidth: .infinity)
        }
      }

      if !theme.isCompact {
        HStack(alignment: .top, spacing: Sheet.labelGap) {
          ForEach(Array(progress.steps.enumerated()), id: \.offset) { index, step in
            label(step)
              .frame(maxWidth: .infinity, alignment: alignment(index))
          }
        }
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(progress.accessibilityLabel)
    .accessibilityValue(
      (progress.steps.map(\.accessibilityLabel) + [progress.count]).joined(separator: ", "))
  }

  private func segmentColor(_ status: StepProgress.Step.Status) -> ThemeColor {
    status == .upcoming ? theme.colors.line : theme.colors.link
  }

  /// The first name stands on the start side, the last on the end side, any between in the
  /// middle; a lone one on the start side (`.hp-progress__label:nth-child`).
  private func alignment(_ index: Int) -> Alignment {
    let last = progress.steps.count - 1

    if index == .zero || last == .zero {
      return .leading
    }

    return index == last ? .trailing : .center
  }

  private func label(_ step: StepProgress.Step) -> some View {
    let current = step.status == .current

    return HStack(spacing: Sheet.labelIconGap) {
      if step.status == .done {
        FormSymbol.image(FormSymbol.tick, size: scale(Sheet.labelIconSize))
          .foregroundStyle(theme.colors.link.color)
      }

      Text(step.title)
        .font(
          theme.body(
            scale(Sheet.labelFontSize),
            current ? ResolvedTheme.Weight.semibold : ResolvedTheme.Weight.regular)
        )
        .foregroundStyle((current ? theme.colors.text : theme.colors.textMuted).color)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
