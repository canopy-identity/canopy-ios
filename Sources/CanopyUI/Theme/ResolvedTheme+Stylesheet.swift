import CoreGraphics
import Foundation

/// The measures the hosted pages' stylesheet fixes and the theme does not send, copied from the
/// rule each mirrors, so the form's views hold no number of their own. Everything the theme sends
/// (`DirectAuthThemeMetrics`) is read from it instead.
extension ResolvedTheme {
  /// A size as drawn at the reader's default text size, which Dynamic Type scales from.
  static let unscaled: CGFloat = 1
  /// Drawn in full, not faded.
  static let opaque: Double = 1
  /// How long the keyboard takes to rise before the focused field is scrolled above it, in
  /// nanoseconds: the system's keyboard animation, which the stylesheet has no part in.
  static let keyboardSettle: UInt64 = 350_000_000

  /// The CSS weights the stylesheet sets text in.
  enum Weight {
    /// `.hp-optional{font-weight:400}`
    static let regular = 400
    /// `.hp-field-error{font-weight:500}`, `.hp-muted{font-weight:500}`
    static let medium = 500
    /// `.hp-show`, `.hp-copy button`, `.hp-sum dd`, `.hp-progress__count{font-weight:600}`
    static let semibold = 600
    /// `.hp-step`, `.hp-method__title`, `h2{font-weight:650}`
    static let strong = 650
    /// `.hp-step i{font-weight:700}`
    static let bold = 700
  }

  /// The one-pixel edges: `border:1px solid` on alerts, panels, the mark, the context line, the
  /// copy box and the codes, the divider's rules (`.hp-divider::before{height:1px}`) and the
  /// footnote's rule (`.hp-sep{border-top:1px}`).
  static let hairline: CGFloat = 1
  /// A glyph turned around: `.hp-mirror:dir(rtl){transform:scaleX(-1)}`.
  static let mirrored: CGFloat = -1
  /// The line height the system draws a font at with no spacing added, as a multiple of its size:
  /// what CSS's `line-height` is measured against when the form adds the rest as line spacing.
  /// The stylesheet has no rule for it; it is the platform fonts' own (`UIFont.lineHeight` over
  /// `pointSize` for the system font).
  static let naturalLineHeight: Double = 1.2

  /// The line above the heading. `.hp-context{padding:3px 12px}`
  enum Context {
    static let paddingBlock: CGFloat = 3
    static let paddingInline: CGFloat = 12
  }

  /// The step indicator above the heading. `.hp-progress`, `.hp-progress__*`
  enum Progress {
    /// `.hp-progress{gap:9px}`
    static let gap: CGFloat = 9
    /// `.hp-progress{margin:-6px 0 24px}`: drawn into the card's top padding.
    static let lift: CGFloat = -6
    /// `.hp-progress{margin:-6px 0 24px}`
    static let marginBottom: CGFloat = 24
    /// `.hp-progress__top{min-height:22px;font-size:13.5px}`
    static let topMinHeight: CGFloat = 22
    static let countFontSize: CGFloat = 13.5
    /// `.hp-progress__bar{gap:4px}`
    static let segmentGap: CGFloat = 4
    /// `.hp-progress__segment{height:4px;border-radius:2px}`
    static let segmentHeight: CGFloat = 4
    static let segmentRadius: CGFloat = 2
    /// `.hp-progress__segment--done{opacity:.45}`
    static let doneOpacity: Double = 0.45
    /// `.hp-progress__labels{gap:8px;font-size:12.5px}`
    static let labelGap: CGFloat = 8
    static let labelFontSize: CGFloat = 12.5
    /// `.hp-progress__label{gap:4px}`, `.hp-progress__label svg{width:13px}`
    static let labelIconGap: CGFloat = 4
    static let labelIconSize: CGFloat = 13
  }

  /// A field's parts the theme does not size.
  enum Field {
    /// `.hp-show{font-size:14px;padding:0 14px}`
    static let revealFontSize: CGFloat = 14
    static let revealPaddingInline: CGFloat = 14
    /// `.hp-under{margin-top:8px;font-size:14px}`
    static let underGap: CGFloat = 8
    static let underFontSize: CGFloat = 14
    /// `.hp-field-error{gap:6px}`, `.hp-field-error svg{margin-top:2px}`
    static let errorIconGap: CGFloat = 6
    static let errorIconLift: CGFloat = 2
    /// `.hp-count{font-size:12.5px}`, `.hp-count-row{margin-top:5px}`
    static let countFontSize: CGFloat = 12.5
    static let countGap: CGFloat = 5
    /// `.hp-input textarea{min-height:100px;line-height:1.5}`
    static let longTextMinHeight: CGFloat = 100
    static let longTextLineHeight: Double = 1.5
    /// `.hp-input__chevron{width:18px}`
    static let chevronSize: CGFloat = 18
    /// `.hp-input select` shows the chosen option on one line.
    static let choiceLines = 1
    /// The share of the most characters past which an input's count shows while it is not
    /// focused: the web form's counter (`length > max * 0.8`).
    static let countShownFrom: Double = 0.8
  }

  /// A button's parts the theme does not size.
  enum Button {
    /// `.hp-spinner{width:16px;border:2px solid;animation:hp-spin .8s}`
    static let spinnerSize: CGFloat = 16
    static let spinnerLineWidth: CGFloat = 2
    static let spinnerTurn: Double = 0.8
    /// `@media (prefers-reduced-motion:reduce){.hp-spinner{animation-duration:2.4s}}`
    static let spinnerTurnReduced: Double = 2.4
    /// One turn, in degrees (`@keyframes hp-spin{to{transform:rotate(360deg)}}`).
    static let fullTurn: Double = 360
    /// The part of the spinner's ring drawn: all but its end side
    /// (`border-inline-end-color:transparent`).
    static let spinnerArc: CGFloat = 0.75
    /// `.hp-button[disabled]{opacity:.5}`: every button while a request is out.
    static let disabledOpacity: Double = 0.5
    /// `.hp-button--social{line-height:1.3}`
    static let socialLineHeight: Double = 1.3
    /// How far a button's, a link's or a method row's words shrink so that none of its words is
    /// broken across lines at the largest text sizes, as far as a code shrinks to stay on its
    /// line; the stylesheet has no rule for it.
    static let leastScale: CGFloat = 0.5
  }

  /// Links and the lines between the parts of a screen.
  enum Link {
    /// `.hp-link svg{width:16px}`, `.hp-link{gap:6px}`
    static let iconSize: CGFloat = 16
    static let iconGap: CGFloat = 6
    /// `.hp-sep{padding-top:20px;font-size:14.5px}`
    static let footnotePaddingTop: CGFloat = 20
    static let footnoteFontSize: CGFloat = 14.5
  }

  /// A message's parts the theme does not size.
  enum Alert {
    /// `.hp-alert svg{margin-top:1px}`
    static let iconLift: CGFloat = 1
    /// `.hp-errors ul{margin:6px 0 0;padding-inline-start:18px}`, `.hp-errors li{margin-top:2px}`
    static let listGap: CGFloat = 6
    static let listIndent: CGFloat = 18
    static let itemGap: CGFloat = 2
  }

  /// A checkbox's parts the theme does not size.
  enum Checkbox {
    /// `.hp-check input{margin-top:2px}`
    static let lift: CGFloat = 2
    /// `.hp-check__hint{margin-top:2px}`
    static let hintGap: CGFloat = 2
    /// `.hp-check-wrap--error{padding:12px}`
    static let errorPadding: CGFloat = 12
  }

  /// One way to answer a challenge, among several. `.hp-method`
  enum Method {
    /// `.hp-method__detail{margin-top:1px}`
    static let detailGap: CGFloat = 1
    /// The chosen row's inner ring: `.hp-method[aria-selected="true"]{box-shadow:inset 0 0 0 1px}`
    static let selectedRing: CGFloat = 1
  }

  /// What an invitation offers. `.hp-sum`
  enum Summary {
    /// `.hp-sum{padding:4px 14px}`
    static let paddingBlock: CGFloat = 4
    static let paddingInline: CGFloat = 14
    /// `.hp-sum>div{grid-template-columns:104px minmax(0,1fr);gap:12px;padding:9px 0;font-size:14.5px}`
    static let termWidth: CGFloat = 104
    static let columnGap: CGFloat = 12
    static let rowPadding: CGFloat = 9
    static let fontSize: CGFloat = 14.5
    /// `.hp-sum dt{font-size:13.5px;padding-top:1px}`
    static let termFontSize: CGFloat = 13.5
    static let termLift: CGFloat = 1
    /// `@media(max-width:420px){.hp-sum>div{grid-template-columns:1fr;gap:1px}}`
    static let stackBelow: CGFloat = 421
    static let stackedGap: CGFloat = 1
  }

  /// A statement agreed to by acting. `.hp-consent`
  enum Consent {
    /// `.hp-consent{font-size:14px;line-height:1.55;padding-inline-start:12px;border-inline-start:2px}`
    static let fontSize: CGFloat = 14
    static let lineHeight: Double = 1.55
    static let indent: CGFloat = 12
    static let ruleWidth: CGFloat = 2
  }

  /// Who is signed in. `.hp-who`
  enum Who {
    /// `.hp-who{gap:10px;padding:11px 13px;font-size:14.5px;line-height:1.5}`
    static let gap: CGFloat = 10
    static let paddingBlock: CGFloat = 11
    static let paddingInline: CGFloat = 13
    static let fontSize: CGFloat = 14.5
    static let lineHeight: Double = 1.5
    /// `.hp-who svg{width:18px;margin-top:2px}`
    static let iconSize: CGFloat = 18
    static let iconLift: CGFloat = 2
  }

  /// A numbered step's heading. `.hp-step`
  enum Step {
    /// `.hp-step{gap:9px;font-size:14.5px}`
    static let gap: CGFloat = 9
    static let fontSize: CGFloat = 14.5
    /// `.hp-step i{width:24px;font-size:12.5px}`
    static let badgeSize: CGFloat = 24
    static let badgeFontSize: CGFloat = 12.5
  }

  /// Blocks that belong together inside a form, such as one numbered step. `.hp-group`
  enum Group {
    /// `.hp-group{gap:14px}`
    static let gap: CGFloat = 14
    /// `.hp-group+.hp-group{padding-top:18px;border-top:1px solid}`
    static let ruleGap: CGFloat = 18
  }

  /// A value with a Copy control. `.hp-copy`
  enum Copy {
    /// `.hp-copy{margin-top:6px}`
    static let lead: CGFloat = 6
    /// `.hp-copy button{font-size:14px;padding:0 14px;gap:6px}`, `.hp-copy button svg{width:16px}`
    static let buttonFontSize: CGFloat = 14
    static let buttonPaddingInline: CGFloat = 14
    static let buttonGap: CGFloat = 6
    static let iconSize: CGFloat = 16
    /// How long the button says the value was copied, in nanoseconds: the web form's
    /// `setTimeout(…, 2000)`.
    static let copiedFor: UInt64 = 2_000_000_000
  }

  /// Buttons of equal weight side by side. `.hp-actions`
  enum Actions {
    /// `.hp-actions{gap:8px}`
    static let gap: CGFloat = 8
  }

  /// Codes in a grid. `.hp-codes`
  enum Codes {
    /// `.hp-codes li{white-space:nowrap}`: a code stays on one line.
    static let lines = 1
    /// `grid-template-columns:repeat(n,…)` lays out one column at least.
    static let leastColumns = 1
    /// How far a code shrinks to stay on its line at the largest text sizes, where the web
    /// form's would run past its column; the stylesheet has no rule for it.
    static let leastScale: CGFloat = 0.5
  }

  /// Fields side by side. `.hp-pair`
  enum Pair {
    /// `.hp-pair{grid-template-columns:minmax(0,1fr) minmax(0,1fr)}`: the columns of a pair drawn side by side.
    static let columns = 2
  }

  /// A part that opens and closes. `.hp-other-factor`
  enum Disclosure {
    /// `.hp-other-factor{padding-top:12px}`, `.hp-other-factor[open] summary{margin-bottom:4px}`
    static let paddingTop: CGFloat = 12
    static let openGap: CGFloat = 4
  }

  /// The attribution mark, as the web form's `canopy` icon draws it:
  /// `<svg viewBox="0 0 28 28">`, circles at `r="2.6"` and `r="2.2" opacity=".85"`, and the
  /// branches `stroke-width="1.4" stroke-linecap="round" stroke-linejoin="round" opacity=".7"`.
  enum Attribution {
    static let viewBox: CGFloat = 28
    static let leafOpacity: Double = 0.85
    static let branchWidth: CGFloat = 1.4
    static let branchOpacity: Double = 0.7
  }

  /// The way back above a change screen's heading. `.hp-back`
  enum Back {
    /// `.hp-back{gap:6px;margin-bottom:18px;font-size:14px;font-weight:600}`
    static let gap: CGFloat = 6
    static let marginBottom: CGFloat = 18
    static let fontSize: CGFloat = 14
    /// `.hp-back svg{width:16px}`
    static let iconSize: CGFloat = 16
  }

  /// The tabs between sibling screens, beyond what the theme's `tabs` sizes. `.hp-tabs`, `.hp-tab`
  enum Tabs {
    /// `.hp-tabs+.hp-slot{margin-top:24px}`: the alert under the tabs.
    static let alertGap: CGFloat = 24
    /// `.hp-tab{gap:8px;padding:6px 12px}`
    static let iconGap: CGFloat = 8
    static let paddingBlock: CGFloat = 6
    static let paddingInline: CGFloat = 12
    /// `.hp-tab svg{width:16px}`
    static let iconSize: CGFloat = 16
    /// `.hp-tab[aria-current="page"]{box-shadow:0 1px 2px rgba(0,0,0,.08)}`: the blur is half of
    /// CSS's, as SwiftUI takes it.
    static let shadowY: CGFloat = 1
    static let shadowRadius: CGFloat = 1
    static let shadowOpacity: Double = 0.08
    /// How far a tab's label shrinks to stay whole on its one line: as far as it must, with no
    /// floor a label reaches. SwiftUI takes a factor of zero as no shrinking at all, so this is
    /// the least factor it shrinks to instead; the stylesheet has no rule for it.
    static let leastScale: CGFloat = 0.01
  }

  /// A titled section of a settings screen. `.hp-section`
  enum Section {
    /// `.hp-section{margin-top:24px;gap:8px}`
    static let marginTop: CGFloat = 24
    static let gap: CGFloat = 8
    /// `.hp-section__head h2{gap:8px;font-size:13px;font-weight:700}`
    static let titleGap: CGFloat = 8
    static let titleFontSize: CGFloat = 13
    /// `.hp-section__head h2 svg{width:15px}`
    static let iconSize: CGFloat = 15
    /// `.hp-section__detail{font-size:12px;line-height:1.5;margin-top:4px}`
    static let detailFontSize: CGFloat = 12
    static let detailLineHeight: Double = 1.5
    static let detailGap: CGFloat = 4
    /// `.hp-section__detail--inset{padding-inline-start:23px}`: in line with the title past its
    /// icon.
    static let detailInset: CGFloat = 23
  }

  /// A pill beside a title. `.hp-badge`
  enum Badge {
    /// `.hp-badge{font-size:12px;font-weight:600;padding:1px 8px}`
    static let fontSize: CGFloat = 12
    static let paddingBlock: CGFloat = 1
    static let paddingInline: CGFloat = 8
    /// One line of the badge's text, as a share of its font size: the system font's own spacing.
    static let lineHeight: CGFloat = 1.2
  }

  /// Rows in one bordered list. `.hp-rows`, `.hp-row`, `.hp-rows__foot`
  enum Rows {
    /// `.hp-row{gap:8px 13px;padding:12px 14px 12px 16px}`
    static let rowGap: CGFloat = 8
    static let columnGap: CGFloat = 13
    static let paddingBlock: CGFloat = 12
    static let paddingTrailing: CGFloat = 14
    static let paddingLeading: CGFloat = 16
    /// `.hp-row__icon{width:34px;height:34px}`, `.hp-row__icon svg{width:17px}`
    static let iconSize: CGFloat = 34
    static let iconGlyph: CGFloat = 17
    /// `.hp-row__title{gap:8px;font-size:13.5px;font-weight:600}`
    static let titleGap: CGFloat = 8
    static let titleFontSize: CGFloat = 13.5
    /// `.hp-row__detail{margin-top:3px;font-size:11.5px;line-height:1.45}`
    static let detailGap: CGFloat = 3
    static let detailFontSize: CGFloat = 11.5
    static let detailLineHeight: Double = 1.45
    /// `.hp-row__link{padding:6px 8px;font-size:13.5px;font-weight:600}`
    static let linkPaddingBlock: CGFloat = 6
    static let linkPaddingInline: CGFloat = 8
    static let linkFontSize: CGFloat = 13.5
    /// `.hp-menu__toggle{width:32px;height:32px}`, `.hp-menu__toggle svg{width:18px}`
    static let menuSize: CGFloat = 32
    static let menuGlyph: CGFloat = 18
    /// `.hp-rows__foot{gap:8px 12px;min-height:52px;padding:9px 12px 9px 16px}`
    static let footRowGap: CGFloat = 8
    static let footColumnGap: CGFloat = 12
    static let footMinHeight: CGFloat = 52
    static let footPaddingBlock: CGFloat = 9
    static let footPaddingTrailing: CGFloat = 12
    static let footPaddingLeading: CGFloat = 16
    /// `@media (max-width:479px){.hp-rows__foot{padding:10px 12px}}`
    static let narrowFootPaddingBlock: CGFloat = 10
    static let narrowFootPaddingInline: CGFloat = 12
    /// `.hp-rows__foot{background:color-mix(in srgb,var(--_hp-surface-2) 55%,var(--_hp-surface))}`
    static let footPanelShare: Double = 0.55
    /// `.hp-rows__note{font-size:12px;line-height:1.5}`
    static let noteFontSize: CGFloat = 12
    static let noteLineHeight: Double = 1.5
    /// `.hp-rows__actions{gap:8px}`
    static let actionsGap: CGFloat = 8
    /// `@media (max-width:479px)`: under it the note hides and the actions run the full width.
    static let narrowBelow: CGFloat = 480
  }

  /// A small button: a row's, a section's, the save bar's. `.hp-button--small`
  enum SmallButton {
    /// `.hp-button--small{min-height:36px;padding:6px 13px;font-size:14px}`
    static let minHeight: CGFloat = 36
    static let paddingBlock: CGFloat = 6
    static let paddingInline: CGFloat = 13
    static let fontSize: CGFloat = 14
  }

  /// An empty list's placeholder. `.hp-empty`
  enum EmptyState {
    /// `.hp-empty{gap:6px;padding:28px 16px}`
    static let gap: CGFloat = 6
    static let paddingBlock: CGFloat = 28
    static let paddingInline: CGFloat = 16
    /// `.hp-empty__icon{width:40px;height:40px;margin-bottom:4px}`, `svg{width:18px}`
    static let iconSize: CGFloat = 40
    static let iconGlyph: CGFloat = 18
    static let iconGap: CGFloat = 4
    /// `.hp-empty__title{font-size:13.5px;font-weight:600}`
    static let titleFontSize: CGFloat = 13.5
    /// `.hp-empty__detail{max-width:24rem;font-size:12px;line-height:1.5}`
    static let detailMaxWidth: CGFloat = 384
    static let detailFontSize: CGFloat = 12
    static let detailLineHeight: Double = 1.5
    /// `.hp-empty__actions{gap:8px;margin-top:8px}`
    static let actionsGap: CGFloat = 8
  }

  /// The foot of a form that saves several fields at once. `.hp-save-bar`
  enum SaveBar {
    /// `.hp-save-bar{gap:8px 12px;margin-top:24px;min-height:54px;padding:9px 12px 9px 16px;font-size:14px}`
    static let rowGap: CGFloat = 8
    static let columnGap: CGFloat = 12
    static let marginTop: CGFloat = 24
    static let minHeight: CGFloat = 54
    static let paddingBlock: CGFloat = 9
    static let paddingTrailing: CGFloat = 12
    static let paddingLeading: CGFloat = 16
    static let fontSize: CGFloat = 14
    /// `.hp-save-bar__note{gap:8px}`, `.hp-save-bar__note svg{width:17px}`
    static let noteGap: CGFloat = 8
    static let iconSize: CGFloat = 17
    /// `.hp-save-bar--unsaved .hp-save-bar__note::before{width:8px;height:8px}`
    static let dotSize: CGFloat = 8
    /// `.hp-save-bar__actions{gap:8px}`
    static let actionsGap: CGFloat = 8
    /// `@media(max-width:420px){.hp-save-bar__actions{width:100%}}`
    static let fullWidthBelow: CGFloat = 421
  }

  /// Controls under a legend, in a bordered panel. `.hp-fieldset`
  enum Fieldset {
    /// `.hp-fieldset{padding:16px;gap:14px}`
    static let padding: CGFloat = 16
    static let gap: CGFloat = 14
    /// `.hp-fieldset legend{font-weight:650;font-size:14.5px;padding:0 6px;margin-inline-start:-6px}`:
    /// the legend stands in the top border, which breaks for it.
    static let legendFontSize: CGFloat = 14.5
    static let legendPadding: CGFloat = 6
  }

  /// Several choices under one name. `.hp-choices`, `.hp-check`
  enum Radios {
    /// `.hp-choices{gap:10px}`
    static let gap: CGFloat = 10
    /// `.hp-check{gap:10px;font-size:14.5px}`
    static let itemGap: CGFloat = 10
    static let fontSize: CGFloat = 14.5
    /// `.hp-check input{width:18px;height:18px;margin-top:2px}`
    static let size: CGFloat = 18
    static let lift: CGFloat = 2
  }

  /// A large choice that leads onward. `.hp-choice`
  enum Choice {
    /// `.hp-choice{gap:14px;padding:16px}`
    static let gap: CGFloat = 14
    static let padding: CGFloat = 16
    /// `.hp-choice__icon{width:38px;height:38px}`, `.hp-choice__icon svg{width:19px}`
    static let iconSize: CGFloat = 38
    static let iconGlyph: CGFloat = 19
    /// `.hp-choice__detail{font-size:14px;margin-top:2px}`
    static let detailFontSize: CGFloat = 14
    static let detailGap: CGFloat = 2
    /// `.hp-choice__chevron{width:18px;height:18px;margin-top:10px}`
    static let chevronSize: CGFloat = 18
    static let chevronLift: CGFloat = 10
  }

  /// The line under a field the person may not change. `.hp-locked`
  enum Locked {
    /// `.hp-locked{gap:6px}`, `.hp-locked svg{width:15px;margin-top:2px}`
    static let gap: CGFloat = 6
    static let iconSize: CGFloat = 15
    static let iconLift: CGFloat = 2
    /// `.hp-check-wrap .hp-locked{padding-inline-start:28px}`
    static let checkboxInset: CGFloat = 28
  }
}
