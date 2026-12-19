import Foundation

/// One step of the guide: what to do, and which sketch shows it.
public struct GuideStep: Sendable {
    /// What to do, as one sentence. VoiceOver reads this; the sketch is decoration.
    public let text: LocalizedStringResource
    /// The drawing beside it.
    public let sketch: Sketch
    /// The control the sketch shows, if it shows one.
    public let control: CaptureControl?

    init(_ text: LocalizedStringResource, sketch: Sketch, control: CaptureControl? = nil) {
        self.text = text
        self.sketch = sketch
        self.control = control
    }

    /// A Paper & Ink drawing of a step, which the app draws in SwiftUI rather than showing a screenshot: a
    /// screenshot would show iOS's own UI in one language and one version. Named after what it shows. It acts out its
    /// `gesture`, or stays still with Reduce Motion on.
    public enum Sketch: CaseIterable, Hashable, Sendable {
        case swipeDownFromTopRight
        case tapPlusAtTopLeft
        case tapAddAControl
        /// Control Center and the Action button end the same way.
        case searchForTheControl
        case touchAndHoldLockScreen
        case tapCustomize
        case removeABottomButton
        case addABottomButton
        /// Snap an Idea's widget, added to the row under the clock.
        case addAWidgetUnderTheClock
        case openActionButtonSettings
        case swipeToControls
        case tapChooseAControl
        case touchAndHoldHomeScreen
        case tapEditThenAddWidget
        case chooseBufSnap
        case addTheWidget
        case tapShare
        case shareToBufSnap
        case swipeToMore
        case editTheApps
        case addBufSnapToTheFavorites
        case dragBufSnapToTheTop

        /// What the finger does in this step, which the sketch acts out unless Reduce Motion is on.
        public var gesture: Gesture {
            switch self {
            case .swipeDownFromTopRight:
                .swipeDown
            case .swipeToControls, .swipeToMore:
                .swipeLeft
            case .touchAndHoldLockScreen, .touchAndHoldHomeScreen:
                .touchAndHold
            case .dragBufSnapToTheTop:
                .dragUp
            case .tapPlusAtTopLeft, .tapAddAControl, .searchForTheControl, .tapCustomize,
                .removeABottomButton, .addABottomButton, .addAWidgetUnderTheClock, .openActionButtonSettings,
                .tapChooseAControl,
                .tapEditThenAddWidget, .chooseBufSnap, .addTheWidget, .tapShare, .shareToBufSnap, .editTheApps,
                .addBufSnapToTheFavorites:
                .tap
            }
        }
    }

    /// A finger's gesture on the screen.
    public enum Gesture: CaseIterable, Hashable, Sendable {
        case tap
        case touchAndHold
        case swipeDown
        case swipeLeft
        /// Like a swipe, but pressed down all along, and slower.
        case dragUp
    }
}
