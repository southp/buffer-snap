import BufferSnapCore
import Foundation
import Testing

/// The guide's steps for sharing. Their texts are also the support page's, word for word (`site/support/index.html`),
/// so a change here goes there too.
struct SharingGuideTests {
    /// Sharing comes first, as it works without the rest. Only moving BufSnap says what it's for.
    @Test func sharingComesBeforeMovingBufSnap() {
        #expect(SharingGuide.allCases == [.share, .putAtTheFront])
        #expect(
            SharingGuide.allCases.map { $0.reason.map { String(localized: $0) } } == [
                nil, "If you don't see BufSnap there, or to find it faster, put it at the front:",
            ])
    }

    @Test func shareSteps() {
        #expect(
            texts(of: .share) == [
                "In Photos, select pictures or videos and tap the Share button.",
                "Tap BufSnap. It says “Saved” and closes.",
            ])
        #expect(SharingGuide.share.steps.map(\.sketch) == [.tapShare, .shareToBufSnap])
    }

    @Test func putAtTheFrontSteps() {
        #expect(
            texts(of: .putAtTheFront) == [
                "Swipe the row of apps to the left and tap More.",
                "Tap Edit.",
                "Tap + next to BufSnap.",
                "Drag BufSnap to the top, then tap ✓.",
            ])
        #expect(
            SharingGuide.putAtTheFront.steps.map(\.sketch) == [
                .swipeToMore, .editTheApps, .addBufSnapToTheFavorites, .dragBufSnapToTheTop,
            ])
    }

    private func texts(of part: SharingGuide) -> [String] {
        part.steps.map { String(localized: $0.text) }
    }
}
