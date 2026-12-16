import Foundation

/// What the guide shows about sharing to BufSnap: how to share, then how to put BufSnap at the front of the share
/// sheet's apps, where iOS would otherwise decide. No app can move itself there.
///
/// The texts match the support page's word for word (`site/support/index.html`). Change both together.
public enum SharingGuide: CaseIterable, Hashable, Identifiable, Sendable {
    case share
    case putAtTheFront

    public var id: Self {
        self
    }

    /// Why to do it, when the steps don't say so themselves.
    public var reason: LocalizedStringResource? {
        switch self {
        case .share:
            nil
        case .putAtTheFront:
            "If you don't see BufSnap there, or to find it faster, put it at the front:"
        }
    }

    /// What to do, in order. The guide numbers them from 1.
    public var steps: [GuideStep] {
        switch self {
        case .share:
            [
                GuideStep("In Photos, select pictures or videos and tap the Share button.", sketch: .tapShare),
                GuideStep("Tap BufSnap. It says “Saved” and closes.", sketch: .shareToBufSnap),
            ]
        case .putAtTheFront:
            [
                GuideStep("Swipe the row of apps to the left and tap More.", sketch: .swipeToMore),
                GuideStep("Tap Edit.", sketch: .editTheApps),
                GuideStep("Tap + next to BufSnap.", sketch: .addBufSnapToTheFavorites),
                GuideStep("Drag BufSnap to the top, then tap ✓.", sketch: .dragBufSnapToTheTop),
            ]
        }
    }
}
