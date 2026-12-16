import BufferSnapCore
import SwiftUI
import Testing

@testable import BufferSnap

/// The guide's first page, rendered to AppTests/__Snapshots__/CaptureGuideViewTests/. It has no moving sketches.
@MainActor
struct CaptureGuideViewTests {
    /// The three ways, under what makes them one idea.
    @Test func threeWays() {
        assertScreenSnapshot(of: guide(), named: "threeWays")
        assertScreenSnapshot(of: guide(), named: "threeWays-dark", appearance: .dark)
        assertScreenSnapshot(of: guide().dynamicTypeSize(.xxxLarge), named: "threeWays-xxxLarge")
        assertScreenSnapshot(of: guide().dynamicTypeSize(.accessibility5), named: "threeWays-accessibility5")
    }

    /// With batching off, it doesn't promise one idea, and has no drawing of it.
    @Test func batchingOff() {
        assertScreenSnapshot(of: guide(batchWindow: BatchWindow.off), named: "batchingOff")
    }

    private func guide(batchWindow: TimeInterval = BatchWindow.standard) -> some View {
        NavigationStack {
            CaptureGuideView(batchWindow: batchWindow, onChoose: { _ in }, onDone: {})
        }
        .tint(Theme.ink)
    }
}
