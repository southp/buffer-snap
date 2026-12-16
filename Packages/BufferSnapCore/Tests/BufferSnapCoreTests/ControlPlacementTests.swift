import BufferSnapCore
import Foundation
import Testing

/// The guide's placements and their steps. The step texts are also the support page's, word for word
/// (`site/support/index.html`), so a change here goes there too.
struct ControlPlacementTests {
    /// All four, always, in the guide's order: none is hidden on iPhones without it.
    @Test func everyPlacementShowsInOrder() {
        #expect(ControlPlacement.allCases == [.controlCenter, .lockScreen, .actionButton, .homeScreen])
        #expect(
            ControlPlacement.allCases.map { String(localized: $0.title) } == [
                "Control Center", "Lock Screen", "Action Button", "Home Screen",
            ])
    }

    /// Only the Action button says which iPhones have it, and it says so without asking which iPhone this is.
    @Test func onlyTheActionButtonNamesTheIPhonesThatHaveIt() {
        let requirements = ControlPlacement.allCases.map { $0.requirement.map { String(localized: $0) } }

        #expect(requirements == [nil, nil, "iPhone 15 Pro and later", nil])
    }

    @Test func controlCenterSteps() {
        #expect(
            texts(of: .controlCenter) == [
                "Swipe down from the top-right corner.",
                "Tap + at the top left.",
                "Tap Add a Control.",
                "Search for “Dictate an Idea” and tap it.",
            ])
        #expect(
            sketches(of: .controlCenter) == [
                .swipeDownFromTopRight, .tapPlusAtTopLeft, .tapAddAControl, .searchForTheControl,
            ])
    }

    @Test func lockScreenSteps() {
        #expect(
            texts(of: .lockScreen) == [
                "Touch and hold the Lock Screen.",
                "Tap Customize, then Lock Screen.",
                "Tap − on one of the bottom buttons.",
                "Tap + in its place and choose Dictate an Idea.",
            ])
        #expect(
            sketches(of: .lockScreen) == [
                .touchAndHoldLockScreen, .tapCustomizeThenLockScreen, .removeABottomButton, .addABottomButton,
            ])
    }

    @Test func actionButtonSteps() {
        #expect(
            texts(of: .actionButton) == [
                "Open Settings and tap Action Button.",
                "Swipe to Controls.",
                "Tap Choose a Control.",
                "Search for “Dictate an Idea” and tap it.",
            ])
        #expect(
            sketches(of: .actionButton) == [
                .openActionButtonSettings, .swipeToControls, .tapChooseAControl, .searchForTheControl,
            ])
    }

    @Test func homeScreenSteps() {
        #expect(
            texts(of: .homeScreen) == [
                "Touch and hold an empty spot on the Home Screen.",
                "Tap Edit, then Add Widget.",
                "Search for BufSnap and tap it.",
                "Tap Add Widget under Dictate an Idea.",
            ])
        #expect(
            sketches(of: .homeScreen) == [
                .touchAndHoldHomeScreen, .tapEditThenAddWidget, .chooseBufSnap, .addTheWidget,
            ])
    }

    /// Dictate an Idea goes everywhere. Snap an Idea has no widget, so not on the Home Screen.
    @Test func onlyDictateAnIdeaGoesOnTheHomeScreen() {
        #expect(CaptureControl.dictateAnIdea.placements == [.controlCenter, .lockScreen, .actionButton, .homeScreen])
        #expect(CaptureControl.snapAnIdea.placements == [.controlCenter, .lockScreen, .actionButton])
    }

    /// Both controls have the same steps and sketches, and each step names its own control and no other.
    @Test(arguments: CaptureControl.snapAnIdea.placements)
    func bothControlsShareTheSteps(placement: ControlPlacement) {
        let dictate = texts(of: placement, for: .dictateAnIdea)
        let snap = texts(of: placement, for: .snapAnIdea)

        #expect(snap == dictate.map { $0.replacingOccurrences(of: "Dictate an Idea", with: "Snap an Idea") })
        #expect(snap != dictate)
        #expect(sketches(of: placement, for: .snapAnIdea) == sketches(of: placement, for: .dictateAnIdea))
    }

    /// A sketch shows the control of the step it's drawn for: its symbol is all that tells the two apart.
    @Test(arguments: CaptureControl.allCases)
    func theSketchesShowTheirOwnControl(control: CaptureControl) {
        let steps = control.placements.flatMap { $0.steps(for: control) }

        for step in steps where [.searchForTheControl, .addABottomButton].contains(step.sketch) {
            #expect(step.control == control)
        }
    }

    /// Every sketch is drawn for some step, so none is left behind when a step changes.
    @Test func everySketchIsUsed() {
        let used = Set(ControlPlacement.allCases.flatMap { sketches(of: $0) })

        #expect(used == Set(GuideStep.Sketch.allCases))
    }

    /// Each sketch acts out the gesture its step names: the two swipes, the two touch and holds, and a tap for the
    /// rest.
    @Test func everySketchActsOutItsStepsGesture() {
        let gestures = Dictionary(
            uniqueKeysWithValues: GuideStep.Sketch.allCases.map { ($0, $0.gesture) })

        #expect(
            gestures == [
                .swipeDownFromTopRight: .swipeDown,
                .tapPlusAtTopLeft: .tap,
                .tapAddAControl: .tap,
                .searchForTheControl: .tap,
                .touchAndHoldLockScreen: .touchAndHold,
                .tapCustomizeThenLockScreen: .tap,
                .removeABottomButton: .tap,
                .addABottomButton: .tap,
                .openActionButtonSettings: .tap,
                .swipeToControls: .swipeLeft,
                .tapChooseAControl: .tap,
                .touchAndHoldHomeScreen: .touchAndHold,
                .tapEditThenAddWidget: .tap,
                .chooseBufSnap: .tap,
                .addTheWidget: .tap,
            ])
    }

    /// Every gesture is acted out by some sketch, so none is drawn for nothing.
    @Test func everyGestureIsActedOut() {
        let used = Set(GuideStep.Sketch.allCases.map(\.gesture))

        #expect(used == Set(GuideStep.Gesture.allCases))
    }

    private func texts(of placement: ControlPlacement, for control: CaptureControl = .dictateAnIdea) -> [String] {
        placement.steps(for: control).map { String(localized: $0.text) }
    }

    private func sketches(
        of placement: ControlPlacement, for control: CaptureControl = .dictateAnIdea
    ) -> [GuideStep.Sketch] {
        placement.steps(for: control).map(\.sketch)
    }
}
