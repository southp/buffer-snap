import Foundation

/// Where someone can put a `CaptureControl`, so one press captures, and the steps that put it there. The guide shows
/// them in this order. iOS has no API that adds a control for an app
/// (`docs/decisions/98-show-how-to-add-the-control.md`), so the guide shows the steps instead.
///
/// The Action button's steps are always offered, labeled with the iPhones that have one, rather than hidden on the
/// others: telling models apart would go out of date with every new iPhone.
///
/// The step texts match the support page's word for word (`site/support/index.html`). Change both together.
public enum ControlPlacement: CaseIterable, Hashable, Identifiable, Sendable {
    case controlCenter
    case lockScreen
    case actionButton
    case homeScreen

    public var id: Self {
        self
    }

    /// The placement's name, as the guide's picker shows it.
    public var title: LocalizedStringResource {
        switch self {
        case .controlCenter:
            "Control Center"
        case .lockScreen:
            "Lock Screen"
        case .actionButton:
            "Action Button"
        case .homeScreen:
            "Home Screen"
        }
    }

    /// Which iPhones have it, when not all of them do.
    public var requirement: LocalizedStringResource? {
        switch self {
        case .actionButton:
            "iPhone 15 Pro and later"
        case .controlCenter, .lockScreen, .homeScreen:
            nil
        }
    }

    /// What to do to put `control` here, in order. The guide numbers them from 1. Only ask for one of the control's own
    /// `placements`.
    public func steps(for control: CaptureControl) -> [GuideStep] {
        switch self {
        case .controlCenter:
            [
                GuideStep("Swipe down from the top-right corner.", sketch: .swipeDownFromTopRight),
                GuideStep("Tap + at the top left.", sketch: .tapPlusAtTopLeft),
                GuideStep("Tap Add a Control.", sketch: .tapAddAControl),
                GuideStep("Search for “\(control.name)” and tap it.", sketch: .searchForTheControl, control: control),
            ]
        case .lockScreen:
            lockScreenSteps(for: control)
        case .actionButton:
            [
                GuideStep("Open Settings and tap Action Button.", sketch: .openActionButtonSettings),
                GuideStep("Swipe to Controls.", sketch: .swipeToControls),
                GuideStep("Tap Choose a Control.", sketch: .tapChooseAControl),
                GuideStep("Search for “\(control.name)” and tap it.", sketch: .searchForTheControl, control: control),
            ]
        case .homeScreen:
            [
                GuideStep(
                    "Touch and hold an empty spot on the Home Screen.", sketch: .touchAndHoldHomeScreen),
                GuideStep("Tap Edit, then Add Widget.", sketch: .tapEditThenAddWidget),
                GuideStep("Search for BufSnap and tap it.", sketch: .chooseBufSnap),
                GuideStep("Tap Add Widget under \(control.name).", sketch: .addTheWidget, control: control),
            ]
        }
    }

    /// The bottom buttons, for both controls, then, for a control with a Lock Screen widget, the row under the clock
    /// instead.
    private func lockScreenSteps(for control: CaptureControl) -> [GuideStep] {
        var steps = [
            GuideStep("Touch and hold the Lock Screen.", sketch: .touchAndHoldLockScreen),
            GuideStep("Tap Customize, then Lock Screen if iOS asks.", sketch: .tapCustomize),
            GuideStep("Tap − on one of the bottom buttons.", sketch: .removeABottomButton),
            GuideStep(
                "Tap + in its place, choose \(control.name), then tap Done.", sketch: .addABottomButton,
                control: control),
        ]
        if control.hasLockScreenWidget {
            steps.append(
                GuideStep(
                    """
                    Or, after step 2, tap Add Widgets under the clock, choose BufSnap, tap \(control.name), \
                    then tap Done.
                    """,
                    sketch: .addAWidgetUnderTheClock, control: control))
        }
        return steps
    }
}
