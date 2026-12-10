import Canopy
import Foundation

extension Screens {
  /// "Finish your profile", as `#finishProfile`: every factor has cleared and the person owes
  /// answers to required sign-up fields. It asks only those, drawn as sign-up draws them, with
  /// one way on (Continue) and one way out (Sign out), which leaves the held sign-in to lapse.
  func finishProfile(_ page: FinishProfilePage, alert: FormMessage?) -> ScreenContent {
    let hold = page.hold
    let asked = askFields(
      hold.fields,
      problems: page.problems,
      nameLabels: (t(.registerFirstNameLabel), t(.registerLastNameLabel)),
      email: nil,
      password: nil)
    let focus: FocusTarget? =
      asked.summary != nil
      ? .errorSummary
      : (asked.refused.first ?? asked.opening).map { .field($0) }
    var answers: [Block] = asked.summary.map { [.errorSummary($0)] } ?? []

    answers += asked.blocks
    answers.append(.button(button(t(.acceptInviteContinue), .completeProfile)))

    // Who is signed in, with the way out, stands apart from the answers, as its own part.
    let who = Block.whoLine(
      WhoLineBlock(
        text: t(.profileSignedInAs, ["email": .init(hold.identity.email)]), icon: .user,
        ok: false, link: link(t(.acceptInviteSignOut), .signOutOfProfile)))

    return ScreenContent(
      heading: t(.profileTitle),
      subtitle: t(
        hold.fields.count == 1 ? .profileSubtitleOne : .profileSubtitleMany,
        ["app": .init(config.productDisplayName)]),
      alert: asked.stray ? FormMessage(tone: .error, text: t(.commonGenericError)) : alert,
      progress: profileProgress(verify: page.verify),
      focus: focus,
      sections: [answers, [who]]
    )
  }

  /// The steps this sign-in showed, as `#profileProgress` names them: signing in, a second
  /// factor where one was asked, and this screen, the last.
  func profileProgress(verify: Bool) -> StepProgress {
    let titles =
      [t(.commonSignIn)] + (verify ? [t(.mfaEnrollVerifyStep)] : []) + [t(.profileStepLabel)]

    return StepProgress(
      steps: titles.enumerated().map { index, title in
        let done = index < titles.count - 1

        return StepProgress.Step(
          title: title, status: done ? .done : .current,
          accessibilityLabel: done ? t(.stepsDone, ["step": .init(title)]) : title)
      },
      count: t(.stepsCount, ["n": .init(titles.count), "total": .init(titles.count)]),
      accessibilityLabel: t(.stepsProgress))
  }
}
