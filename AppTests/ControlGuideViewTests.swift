import BufferSnapCore
import SwiftUI
import Testing

@testable import BufferSnap

/// The guide's page about a control, one place picked per test, rendered full-screen to
/// AppTests/__Snapshots__/ControlGuideViewTests/: light, dark, and at xxxLarge, where the steps grow and the
/// picker's names wrap.
///
/// Wrapped in a `NavigationStack`, as `CaptureGuideScreen` shows it, so Done renders. The sketches are still, as
/// with Reduce Motion on: a moving sketch would make each PNG depend on when it was taken
/// (`docs/decisions/109-snapshots-draw-the-still.md`).
@MainActor
struct ControlGuideViewTests {
    @Test func controlCenter() {
        assertGuide(showing: .controlCenter, named: "controlCenter")
    }

    @Test func lockScreen() {
        assertGuide(showing: .lockScreen, named: "lockScreen")
    }

    /// The only place that names the iPhones that have it.
    @Test func actionButton() {
        assertGuide(showing: .actionButton, named: "actionButton")
    }

    @Test func homeScreen() {
        assertGuide(showing: .homeScreen, named: "homeScreen")
    }

    /// Snap an Idea has the same steps with its own name and symbol.
    @Test func snapAnIdea() {
        let page = guide(.lockScreen, for: .snapAnIdea)
        assertScreenSnapshot(of: page, named: "snapAnIdea")
        assertScreenSnapshot(of: page, named: "snapAnIdea-dark", appearance: .dark)
        assertScreenSnapshot(of: guide(.controlCenter, for: .snapAnIdea), named: "snapAnIdea-controlCenter")
    }

    /// Snap an Idea's Home Screen page: the same four places to pick, and its own widget in the last step's sketch.
    @Test func snapAnIdeaHomeScreen() {
        assertScreenSnapshot(of: guide(.homeScreen, for: .snapAnIdea), named: "snapAnIdea-homeScreen")
    }

    /// Snap an Idea's Lock Screen steps, all five: after the bottom buttons, its widget under the clock, whose sketch
    /// shows it added to the row there.
    @Test func snapAnIdeaLockScreenSteps() {
        let steps = List {
            GuideStepRows(steps: ControlPlacement.lockScreen.steps(for: .snapAnIdea), animatesSketches: false)
        }
        .paperInkScreen(title: "Snap an Idea")
        assertScreenSnapshot(of: steps, named: "snapAnIdea-lockScreenSteps")
        assertScreenSnapshot(of: steps, named: "snapAnIdea-lockScreenSteps-dark", appearance: .dark)
    }

    /// At the largest text size, a step's number stays small enough to see its sketch.
    @Test func stepsLargestText() {
        let steps = List {
            GuideStepRows(steps: ControlPlacement.controlCenter.steps(for: .snapAnIdea), animatesSketches: false)
        }
        .paperInkScreen(title: "Snap an Idea")
        assertScreenSnapshot(of: steps.dynamicTypeSize(.accessibility5), named: "steps-accessibility5")
    }

    /// In Traditional Chinese, with the names iOS uses for its own buttons.
    @Test func traditionalChinese() {
        assertScreenSnapshot(of: guide(.controlCenter), named: "controlCenter-zh-Hant", locale: .traditionalChinese)
        assertScreenSnapshot(
            of: guide(.lockScreen, for: .snapAnIdea), named: "snapAnIdea-lockScreen-zh-Hant",
            locale: .traditionalChinese)
        assertScreenSnapshot(
            of: guide(.homeScreen, for: .snapAnIdea), named: "snapAnIdea-homeScreen-zh-Hant",
            locale: .traditionalChinese)
    }

    private func assertGuide(
        showing placement: ControlPlacement,
        named name: String,
        filePath: StaticString = #filePath,
        testName: String = #function,
        line: UInt = #line
    ) {
        assertScreenSnapshot(of: guide(placement), named: name, filePath: filePath, testName: testName, line: line)
        assertScreenSnapshot(
            of: guide(placement), named: "\(name)-dark", appearance: .dark, filePath: filePath, testName: testName,
            line: line)
        assertScreenSnapshot(
            of: guide(placement).dynamicTypeSize(.xxxLarge), named: "\(name)-xxxLarge", filePath: filePath,
            testName: testName, line: line)
    }

    private func guide(_ placement: ControlPlacement, for control: CaptureControl = .dictateAnIdea) -> some View {
        NavigationStack {
            ControlGuideView(
                control: control, placement: placement, animatesSketches: false, onChoose: { _ in }, onDone: {})
        }
        .tint(Theme.ink)
    }
}
