import Canopy
import SwiftUI

/// One screen of the form, drawn from its `ScreenContent` in the Environment's look, as the
/// hosted pages lay out a page: the brand, the step indicator, the head (mark, context line,
/// heading, subtitle), the alert slot, then the screen's parts, in the card.
///
/// It fills the space it is given and draws its own background; it scrolls, keeps the focused
/// field (and, on a form's last field, its main button) above the keyboard, and moves focus to
/// the screen's focus target each time `focusRequest` changes. Below the theme's breakpoint, from
/// the width it is given, the card runs from edge to edge (the compact card); above it, the card
/// stands centred with its border, corners and shadow.
struct ScreenView: View {
  let content: ScreenContent
  let theme: DirectAuthTheme
  var appearance = CanopyFormAppearance()
  @Binding var fields: FormFields
  /// Changes each time the person did something the screen answered: focus moves then.
  var focusRequest = 0
  let perform: (FormAction) -> Void

  @Environment(\.colorScheme) private var systemScheme

  var body: some View {
    GeometryReader { proxy in
      let resolved = ResolvedTheme(
        theme: theme, environmentScheme: systemScheme, width: proxy.size.width,
        appearance: appearance)

      ScreenBody(
        content: content, theme: resolved, fields: $fields, focusRequest: focusRequest,
        size: proxy.size, topInset: proxy.safeAreaInsets.top, perform: perform
      )
      .modifier(FormTint(theme: resolved))
    }
    .modifier(
      FixedScheme(
        scheme: FixedScheme.scheme(theme: theme, appearance: appearance, system: systemScheme)))
  }
}

/// The system's own tint inside the form (the text cursor, selection, menus, switches and
/// spinners) in the link color, as the stylesheet tints the controls the browser draws
/// (`accent-color:var(--hp-link-color,var(--_hp-link))`).
struct FormTint: ViewModifier {
  let theme: ResolvedTheme

  func body(content: Content) -> some View {
    content
      .tint(theme.colors.link.color)
      .accentColor(theme.colors.link.color)
  }
}

/// Sets the look on the form's views only when the theme or the app fixes it.
struct FixedScheme: ViewModifier {
  let scheme: ColorScheme?

  /// The look the theme or the app fixes, or `nil` where the form follows the device.
  static func scheme(
    theme: DirectAuthTheme, appearance: CanopyFormAppearance, system: ColorScheme
  ) -> ColorScheme? {
    if let scheme = appearance.colorScheme {
      return scheme
    }

    return theme.colorScheme == .system ? nil : ResolvedTheme.scheme(theme.colorScheme, system)
  }

  func body(content: Content) -> some View {
    if let scheme {
      content.environment(\.colorScheme, scheme)
    } else {
      content
    }
  }
}

/// A request to move focus and the target it moves to, read together from one drawing of the
/// screen, so the move always goes to the target of the screen that asked for it.
struct FocusArrival: Equatable {
  /// Changes each time the person did something the screen answered.
  let request: Int
  /// The screen's focus target.
  let target: FocusTarget?

  init(content: ScreenContent, request: Int) {
    self.request = request
    target = content.focus
  }
}

/// Moving focus to a field the same update has only just inserted: SwiftUI may not take it yet
/// and puts focus back to none, so it is set again, a short step apart, until it holds, the
/// reader picks another field, the next request cancels the move, or the attempts run out.
enum FocusRetry {
  /// How many times focus is set again after the first, and the step between: five steps of
  /// 50 ms, a quarter of a second in all.
  static let attempts = 5
  static let step: UInt64 = 50_000_000

  /// What to do once a step has passed.
  enum Decision: Equatable {
    case setAgain
    case held
    case readerChose
    case cancelled
    case outOfAttempts
  }

  /// Given the focus seen after a step: set it again only while nothing has focus, the move is
  /// not cancelled and attempts remain.
  static func decide(
    observed: FieldKey?, target: FieldKey, attemptsLeft: Int, cancelled: Bool
  ) -> Decision {
    if cancelled {
      return .cancelled
    }

    if observed == target {
      return .held
    }

    if observed != nil {
      return .readerChose
    }

    return attemptsLeft > 0 ? .setAgain : .outOfAttempts
  }

  /// Set focus on `target` and keep setting it, as `decide` says, waiting `wait` between looks.
  /// Answers why it stopped.
  @MainActor
  static func move(
    to target: FieldKey,
    observe: () -> FieldKey?,
    set: (FieldKey) -> Void,
    wait: () async -> Void,
    cancelled: () -> Bool
  ) async -> Decision {
    set(target)

    var left = attempts

    while true {
      await wait()

      let decision = decide(
        observed: observe(), target: target, attemptsLeft: left, cancelled: cancelled())

      guard decision == .setAgain else {
        return decision
      }

      left -= 1
      set(target)
    }
  }
}

/// What a screen reader is moved to after an action, when it is not a field.
enum SpokenTarget: Hashable {
  case heading
  case errorSummary
  case button(FormAction)
}

/// The screen for a theme already resolved for its width.
private struct ScreenBody: View {
  let content: ScreenContent
  let theme: ResolvedTheme
  @Binding var fields: FormFields
  let focusRequest: Int
  let size: CGSize
  let topInset: CGFloat
  let perform: (FormAction) -> Void

  @FocusState private var focused: FieldKey?
  /// Whether the email field held focus, read when focus moves on.
  @State private var onEmail = false
  @AccessibilityFocusState private var spoken: SpokenTarget?
  /// Where the column's fields, buttons and banner stand, kept out of the drawing: reading them
  /// never redraws the screen.
  @State private var frames = RevealFrameStore()
  /// Where the scroll view stands on the screen, and the keyboard's top while it is up.
  @State private var window: CGRect = .zero
  @State private var keyboardTop: CGFloat?
  /// Counts the keyboard's arrivals, each time it rises from off the screen.
  @State private var keyboardArrivals = 0
  /// The stretch the focused field's reveal scrolls to.
  @State private var reveal: FieldReveal.Plan?
  /// Where the save bar's place stands, kept out of the drawing, and the bar as the screen draws
  /// it, redrawn only when that changes.
  @State private var saveBarPlace = SaveBarPlaceStore()
  @State private var saveBar: SaveBarPin.State?
  @Environment(\.dynamicTypeSize) private var typeSize

  var body: some View {
    let returns = ScreenFields.returns(content.blocks)
    let arrival = FocusArrival(content: content, request: focusRequest)
    let context = BlockContext(
      theme: theme, fields: $fields, focus: $focused, spoken: $spoken, returns: returns,
      perform: handle)

    ScrollViewReader { scroller in
      ZStack(alignment: .top) {
        theme.colors.background.color
          .ignoresSafeArea()

        ScrollView {
          page(context)
            .frame(
              maxWidth: .infinity, minHeight: size.height,
              alignment: theme.isCompact ? .top : .center
            )
            .background(RevealTarget(plan: reveal))
            .coordinateSpace(name: FieldReveal.space)
            .onPreferenceChange(RevealFrames.self) { frames.rects = $0 }
            .onPreferenceChange(SaveBarPlaceKey.self) {
              saveBarPlace.place = $0
              pinSaveBar()
            }
            .environment(\.saveBarPinned, saveBar?.pinned == true)
        }
        .background(
          GeometryReader { proxy in
            Color.clear.preference(key: RevealWindow.self, value: proxy.frame(in: .global))
          }
        )
        .onPreferenceChange(RevealWindow.self) { window = $0 }
        .modifier(KeyboardTop(top: $keyboardTop, arrivals: $keyboardArrivals))
        .modifier(DismissesKeyboardOnScroll())
        .onChange(of: room) { _ in pinSaveBar() }

        if let saveBar, saveBar.pinned {
          pinnedSaveBar(saveBar.place)
        }

        // The compact card stands at the top of the screen: the strip under the status bar wears
        // the card's ground.
        if theme.isCompact && topInset > .zero {
          VStack(spacing: .zero) {
            theme.colors.surface.color
              .frame(height: topInset)
            Spacer(minLength: .zero)
          }
          .ignoresSafeArea(edges: .top)
          .allowsHitTesting(false)
          .accessibilityHidden(true)
        }
      }
      // Again whenever the room changes (a turn of the device), the keyboard rises, the text
      // size changes, or the screen answers with the same field focused. The keyboard rises
      // again after a turn, often into the room the screen already shows, and the scroll view
      // then brings the field into view itself: the reveal waits for that to end.
      .task(
        id: RevealTrigger(
          focused: focused, room: room, keyboard: keyboardArrivals, kept: saveBar?.kept ?? .zero,
          typeSize: typeSize, request: focusRequest)
      ) {
        await keepAboveKeyboard(scroller, returns: returns)
      }
      // The new focus from the closure's argument: the closure holds the view from before the
      // change. Leaving the email field asks for its address to be looked up, as the field's
      // `change` does on the web.
      .onChange(of: focused) { now in
        if onEmail && now != .email {
          perform(.leftEmail)
        }

        onEmail = now == .email
      }
      // On appearing and on each request, once the update that drew the screen is done: a field
      // it has only just inserted, or only just enabled again after a request, does not take
      // focus within that update. The closure is this drawing's, so `arrival` is the new
      // screen's; keyed on the request alone, so typing never moves focus.
      .task(id: arrival.request) {
        await moveFocus(to: arrival.target, scroller)
      }
    }
  }

  private func page(_ context: BlockContext) -> some View {
    let card = theme.card

    // The column: the card, then the links and the mark under it (`.hp-col{gap:20px}`).
    return VStack(spacing: card.columnGap) {
      cardView(context)

      if let footer = content.footer {
        FormFooterView(theme: theme, footer: footer)
      }
    }
    .frame(
      maxWidth: theme.isCompact ? .infinity : content.wide ? card.wideMaxWidth : card.maxWidth
    )
    .padding(.top, card.pagePaddingTop)
    .padding(.bottom, card.pagePaddingBottom)
    .padding(.horizontal, card.pagePaddingInline)
  }

  private func cardView(_ context: BlockContext) -> some View {
    CardView(theme: theme) {
      VStack(alignment: .leading, spacing: .zero) {
        if BrandMark.shows(theme) {
          BrandMark(theme: theme)
            .frame(maxWidth: .infinity)
            .padding(.bottom, CGFloat(theme.metrics.brand.marginBottom))
        }

        if let progress = content.progress {
          StepIndicatorBlockView(theme: theme, progress: progress)
            .padding(.top, ResolvedTheme.Progress.lift)
            .padding(.bottom, ResolvedTheme.Progress.marginBottom)
        }

        if let back = content.back {
          BackLinkView(theme: theme, link: back, perform: context.perform)
            .padding(.bottom, ResolvedTheme.Back.marginBottom)
        }

        ScreenHead(theme: theme, content: content, spoken: $spoken)

        if let tabs = content.tabs {
          TabsBlockView(theme: theme, block: tabs, perform: context.perform)
            .padding(.top, hasHead ? CGFloat(theme.metrics.tabs.marginTop) : .zero)
        }

        if let alert = content.alert {
          AlertBlockView(theme: theme, message: alert)
            .revealFrame(alert.tone == .error ? .banner : nil)
            .padding(.top, alertGap)
        }

        if !sections.isEmpty {
          SectionColumn(sections: sections, context: context, onCard: content.sectionsOnCard)
            .padding(.top, bodyGap)
        }
      }
    }
  }

  private var hasHead: Bool {
    content.heading != nil || content.subtitle != nil || content.mark != nil
      || content.context != nil || content.progress != nil || content.back != nil
      || BrandMark.shows(theme)
  }

  /// The space above the alert: under the tabs (`.hp-tabs+.hp-slot{margin-top:24px}`), or under
  /// the head (`.hp-slot{margin-top:22px}`), or none on a screen with neither.
  private var alertGap: CGFloat {
    if content.tabs != nil {
      return ResolvedTheme.Tabs.alertGap
    }

    return hasHead ? CGFloat(theme.metrics.spacing.alertGap) : .zero
  }

  /// The space above the first part: a section standing on the card keeps its own margin
  /// (`.hp-section{margin-top:24px}`); a form stands under the alert
  /// (`.hp-slot+.hp-body{margin-top:18px}`), or under the head or the tabs
  /// (`.hp-body{margin-top:24px}`), or at the top of a screen with neither.
  private var bodyGap: CGFloat {
    let spacing = theme.metrics.spacing

    if content.sectionsOnCard {
      return ResolvedTheme.Section.marginTop
    }

    if content.alert != nil {
      return CGFloat(spacing.alertBodyGap)
    }

    return hasHead || content.tabs != nil ? CGFloat(spacing.bodyGap) : .zero
  }

  /// The height the column shows, above the keyboard while it is up.
  private var room: CGFloat {
    KeyboardEdge.room(window: window, keyboardTop: keyboardTop)
  }

  /// The foot of what the column shows on the screen, above the keyboard while it is up.
  private var foot: CGFloat {
    window.minY + room
  }

  /// Decides again whether the save bar is pinned, from its place and the room.
  private func pinSaveBar() {
    let next = SaveBarPin.state(saveBarPlace.place, room: room, foot: foot)

    if next != saveBar {
      saveBar = next
    }
  }

  /// The save bar at the foot of the room, where its place in the form stood. It is placed from
  /// the scroll view's frame the screen already holds, not read from a geometry reader of its
  /// own: a bar whose place came from its own layout, appearing as the device turns with a field
  /// focused, has SwiftUI read the screen's layout while laying it out.
  private func pinnedSaveBar(_ place: SaveBarPlace) -> some View {
    SaveBarBlockView(theme: theme, block: place.block, pinned: true, perform: handle)
      .frame(width: place.frame.width, height: place.frame.height)
      .offset(
        x: place.frame.minX - window.minX,
        y: foot - SaveBarPin.gap - place.frame.height - window.minY
      )
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }

  private var sections: [[Block]] {
    content.drawnSections
  }

  /// Answer a control: a move to a field and a copy stay on the screen; everything else is the
  /// form's.
  private func handle(_ action: FormAction) {
    switch action {
    case .focus(let key):
      focused = key
    case .copy(let value):
      FormPasteboard.copy(value)
    default:
      perform(action)
    }
  }

  /// Put the reader on a screen's focus target: its field, its button, the list of refused
  /// fields, or the heading.
  private func moveFocus(to target: FocusTarget?, _ scroller: ScrollViewProxy) async {
    switch target {
    case .field(let key):
      _ = await FocusRetry.move(
        to: key,
        observe: { focused },
        set: { focused = $0 },
        wait: { try? await Task.sleep(nanoseconds: FocusRetry.step) },
        cancelled: { Task.isCancelled })
    case .button(let action):
      focused = nil
      spoken = .button(action)
      scroller.scrollTo(ScreenAnchor.button(action))
    case .errorSummary:
      focused = nil
      spoken = .errorSummary
      scroller.scrollTo(ScreenAnchor.errorSummary)
    case nil:
      focused = nil
      spoken = .heading
    }
  }

  /// Once the keyboard has risen, scroll the focused field into view with what `FieldReveal`
  /// says fits beside it: its error, the error banner, the button its Return presses.
  private func keepAboveKeyboard(_ scroller: ScrollViewProxy, returns: [FieldKey: FieldReturn])
    async
  {
    guard let focused else {
      return
    }

    try? await Task.sleep(nanoseconds: ResolvedTheme.keyboardSettle)

    guard !Task.isCancelled else {
      return
    }

    var submit = returns[focused]?.submit ?? ScreenFields.mainAction(content.blocks)
    // The save bar kept at the foot of the room: the field shows above it, and its Save is in
    // reach there.
    let kept = saveBar?.kept ?? .zero

    if kept > .zero, submit == saveBar?.place.block.save?.action {
      submit = nil
    }

    guard
      var plan = FieldReveal.plan(
        focused: focused, frames: frames.rects, submit: submit, room: room - kept)
    else {
      withAnimation {
        scroller.scrollTo(ScreenAnchor.field(focused))
      }

      return
    }

    if !plan.fromTop {
      plan.rect.size.height += kept
    }

    reveal = plan
    // The target is drawn where the plan says before the screen scrolls to it.
    try? await Task.sleep(nanoseconds: FieldReveal.drawStep)

    guard !Task.isCancelled else {
      return
    }

    withAnimation {
      scroller.scrollTo(ScreenAnchor.reveal, anchor: plan.fromTop ? .top : nil)
    }
  }
}

/// Keeps `top` at the keyboard's top while it is up, `nil` while it is down, and counts in
/// `arrivals` each time it comes up.
private struct KeyboardTop: ViewModifier {
  @Binding var top: CGFloat?
  @Binding var arrivals: Int

  func body(content: Content) -> some View {
    #if canImport(UIKit)
      content
        .onReceive(KeyboardEdge.changes) { note in
          let next = KeyboardEdge.top(note)

          if top == nil && next != nil {
            arrivals += 1
          }

          top = next
        }
        .onReceive(KeyboardEdge.hides) { _ in top = nil }
    #else
      content
    #endif
  }
}

/// What a reveal runs again on.
private struct RevealTrigger: Equatable {
  let focused: FieldKey?
  let room: CGFloat
  let keyboard: Int
  let kept: CGFloat
  let typeSize: DynamicTypeSize
  let request: Int
}

/// Where the column's parts stand, held by reference so that reading them never redraws.
private final class RevealFrameStore {
  var rects: [RevealPart: CGRect] = [:]
}

/// The head of a screen, as `.hp-head` draws it centred: the outcome's mark, the context line,
/// the heading and the subtitle.
private struct ScreenHead: View {
  let theme: ResolvedTheme
  let content: ScreenContent
  let spoken: AccessibilityFocusState<SpokenTarget?>.Binding

  private var scale = FormScale()

  init(
    theme: ResolvedTheme, content: ScreenContent,
    spoken: AccessibilityFocusState<SpokenTarget?>.Binding
  ) {
    self.theme = theme
    self.content = content
    self.spoken = spoken
  }

  /// A wide screen's head stands at the start, but an outcome's, with its mark, stays centred
  /// (`.hp-col--wide .hp-head{align-items:flex-start}`, `.hp-col--wide .hp-head--outcome`).
  private var leading: Bool {
    content.wide && content.mark == nil
  }

  var body: some View {
    let heading = theme.metrics.heading
    let alignment: TextAlignment = leading ? .leading : .center

    VStack(alignment: leading ? .leading : .center, spacing: .zero) {
      if let mark = content.mark {
        ScreenMarkView(theme: theme, mark: mark)
          .padding(.bottom, CGFloat(heading.markGap))
      }

      if let context = content.context {
        ContextLine(theme: theme, text: context)
          .padding(.bottom, CGFloat(heading.contextGap))
      }

      if let title = content.heading {
        let size = scale(theme.headingFontSize)

        Text(title)
          .font(theme.heading(size, heading.fontWeight))
          .tracking(size * CGFloat(heading.letterSpacing))
          .wholeWords(title)
          .lineSpacing(ResolvedTheme.lineSpacing(size: size, lineHeight: heading.lineHeight))
          .foregroundStyle(theme.colors.text.color)
          .multilineTextAlignment(alignment)
          .fixedSize(horizontal: false, vertical: true)
          .accessibilityAddTraits(.isHeader)
          .accessibilityFocused(spoken, equals: .heading)
      }

      if let subtitle = content.subtitle {
        let size = scale(theme.metrics.text.fontSize)

        Text(subtitle)
          .formText(
            theme.body(size), size: size, color: theme.colors.textMuted,
            lineHeight: theme.metrics.text.lineHeight
          )
          .multilineTextAlignment(alignment)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, content.heading == nil ? .zero : CGFloat(heading.subtitleGap))
      }
    }
    .frame(maxWidth: .infinity, alignment: leading ? .leading : .center)
  }
}

/// The tile above an outcome's heading (`.hp-mark`): the icon in the link color on the tint, in
/// green for a success and quiet for a neutral one.
struct ScreenMarkView: View {
  let theme: ResolvedTheme
  let mark: ScreenMark

  private var scale = FormScale()

  init(theme: ResolvedTheme, mark: ScreenMark) {
    self.theme = theme
    self.mark = mark
  }

  var body: some View {
    let heading = theme.metrics.heading
    let colors = theme.colors
    let (fill, ink, edge): (ThemeColor, ThemeColor, ThemeColor) =
      switch mark.tone {
      case .success?:
        (colors.green.tint, colors.green.accent, colors.green.line)
      case .quiet?:
        (colors.surface2, colors.textSecondary, colors.line)
      case nil:
        (colors.tint, colors.link, colors.tintStrong)
      }

    FormSymbol.image(mark.icon, size: scale(heading.markIconSize))
      .foregroundStyle(ink.color)
      .frame(width: scale(heading.markSize), height: scale(heading.markSize))
      .formPanel(fill: fill, line: edge, radius: theme.radius.mark)
  }
}

/// The line above the heading, such as what an invitation is to (`.hp-context`).
struct ContextLine: View {
  let theme: ResolvedTheme
  let text: String

  private var scale = FormScale()

  init(theme: ResolvedTheme, text: String) {
    self.theme = theme
    self.text = text
  }

  var body: some View {
    Text(text)
      .font(theme.body(scale(theme.metrics.heading.contextFontSize)))
      .foregroundStyle(theme.colors.textSecondary.color)
      .multilineTextAlignment(.center)
      .padding(.vertical, ResolvedTheme.Context.paddingBlock)
      .padding(.horizontal, ResolvedTheme.Context.paddingInline)
      .background(Capsule().fill(theme.colors.surface2.color))
      .overlay(Capsule().strokeBorder(theme.colors.line.color, lineWidth: ResolvedTheme.hairline))
  }
}

/// The card a screen stands in (`.hp-card`): the surface, its border (on the compact card, only
/// the line under it), its corners and its shadow's layers, and its padding.
struct CardView<Content: View>: View {
  let theme: ResolvedTheme
  @ViewBuilder let content: () -> Content

  var body: some View {
    let card = theme.card
    let shape = RoundedRectangle(cornerRadius: theme.radius.card, style: .continuous)
    let edge = card.bordered ? theme.colors.line.color : Color.clear

    content()
      .padding(.top, card.paddingTop)
      .padding(.horizontal, card.paddingInline)
      .padding(.bottom, card.paddingBottom)
      .frame(maxWidth: .infinity)
      .background {
        ZStack {
          ForEach(Array(card.shadow.enumerated()), id: \.offset) { _, layer in
            shape
              .fill(theme.colors.surface.color)
              .padding(-layer.spread)
              .shadow(color: layer.color.color, radius: layer.radius, x: layer.x, y: layer.y)
          }

          shape.fill(theme.colors.surface.color)
        }
      }
      .overlay {
        if card.borderWidth > .zero {
          shape.strokeBorder(edge, lineWidth: card.borderWidth)
        }
      }
      .overlay(alignment: .bottom) {
        if card.borderBottomWidth != card.borderWidth {
          Rectangle()
            .fill(edge)
            .frame(height: card.borderBottomWidth)
        }
      }
  }
}
