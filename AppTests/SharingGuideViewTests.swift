import BufferSnapCore
import SwiftUI
import Testing

@testable import BufferSnap

/// The guide's page about sharing, rendered to AppTests/__Snapshots__/SharingGuideViewTests/: light, dark, and at
/// xxxLarge. Its sketches are still, as in `ControlGuideViewTests`.
@MainActor
struct SharingGuideViewTests {
    @Test func sharing() {
        assertScreenSnapshot(of: page, named: "sharing")
        assertScreenSnapshot(of: page, named: "sharing-dark", appearance: .dark)
        assertScreenSnapshot(of: page.dynamicTypeSize(.xxxLarge), named: "sharing-xxxLarge")
    }

    /// The steps that don't fit under the first ones: from swiping to More to dragging BufSnap to the top.
    @Test func puttingBufSnapAtTheFront() {
        assertScreenSnapshot(of: lastSteps, named: "lastSteps")
        assertScreenSnapshot(of: lastSteps, named: "lastSteps-dark", appearance: .dark)
    }

    /// In Traditional Chinese.
    @Test func traditionalChinese() {
        assertScreenSnapshot(of: page, named: "sharing-zh-Hant", locale: .traditionalChinese)
        assertScreenSnapshot(of: lastSteps, named: "lastSteps-zh-Hant", locale: .traditionalChinese)
    }

    private var page: some View {
        NavigationStack {
            SharingGuideView(animatesSketches: false, onDone: {})
        }
        .tint(Theme.ink)
    }

    private var lastSteps: some View {
        List {
            GuideStepRows(steps: SharingGuide.putAtTheFront.steps, animatesSketches: false)
        }
        .paperInkScreen(title: "Share to BufSnap")
    }
}
