import BufferSnapCore
import SwiftUI
import Testing

@testable import BufferSnap

/// The How to Add guide, one place picked per test, rendered full-screen to
/// AppTests/__Snapshots__/ControlGuideViewTests/: light, dark, and at xxxLarge, where the steps grow and the
/// picker's names wrap.
///
/// Wrapped in a `NavigationStack`, as `ControlGuideScreen` shows it, so Done renders. The sketches are still, as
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

    private func guide(_ placement: ControlPlacement) -> some View {
        NavigationStack {
            ControlGuideView(
                control: .dictateAnIdea, placement: placement, animatesSketches: false, onChoose: { _ in }, onDone: {})
        }
        .tint(Theme.ink)
    }
}
