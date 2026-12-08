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
}
