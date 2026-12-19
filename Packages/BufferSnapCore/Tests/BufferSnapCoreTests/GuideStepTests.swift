import BufferSnapCore
import Testing

/// The sketches of the guide's steps, over every control, place and part of sharing.
struct GuideStepTests {
    /// Every sketch is drawn for some step, so none is left behind when a step changes.
    @Test func everySketchIsUsed() {
        let controls = CaptureControl.allCases.flatMap { control in
            control.placements.flatMap { $0.steps(for: control) }
        }
        let sharing = SharingGuide.allCases.flatMap(\.steps)
        let used = Set((controls + sharing).map(\.sketch))

        #expect(used == Set(GuideStep.Sketch.allCases))
    }

    /// Each sketch acts out the gesture its step names: the swipes, the touch and holds, the drag, and a
    /// tap for the rest.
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
                .tapCustomize: .tap,
                .removeABottomButton: .tap,
                .addABottomButton: .tap,
                .addAWidgetUnderTheClock: .tap,
                .openActionButtonSettings: .tap,
                .swipeToControls: .swipeLeft,
                .tapChooseAControl: .tap,
                .touchAndHoldHomeScreen: .touchAndHold,
                .tapEditThenAddWidget: .tap,
                .chooseBufSnap: .tap,
                .addTheWidget: .tap,
                .tapShare: .tap,
                .shareToBufSnap: .tap,
                .swipeToMore: .swipeLeft,
                .editTheApps: .tap,
                .addBufSnapToTheFavorites: .tap,
                .dragBufSnapToTheTop: .dragUp,
            ])
    }

    /// Every gesture is acted out by some sketch, so none is drawn for nothing.
    @Test func everyGestureIsActedOut() {
        let used = Set(GuideStep.Sketch.allCases.map(\.gesture))

        #expect(used == Set(GuideStep.Gesture.allCases))
    }
}
