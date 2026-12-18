import Foundation

/// The three ways to capture, all from outside the app, as the guide's first page and the empty list name them: say it,
/// snap it or share it.
public enum CaptureMethod: CaseIterable, Hashable, Identifiable, Sendable {
    case say
    case snap
    case share

    public var id: Self {
        self
    }

    public var title: LocalizedStringResource {
        switch self {
        case .say:
            "Say It"
        case .snap:
            "Snap It"
        case .share:
            "Share It"
        }
    }

    /// What it does, in one sentence. The support page says the same (`site/support/index.html`).
    public var summary: LocalizedStringResource {
        switch self {
        case .say:
            "Dictate an Idea listens without opening BufSnap."
        case .snap:
            "Snap an Idea opens BufSnap on its camera. Tap for a picture, hold for a clip."
        case .share:
            "Send pictures and videos from Photos or another app."
        }
    }

    /// The control that has to be put somewhere first, or `nil` for sharing, which needs none.
    public var control: CaptureControl? {
        switch self {
        case .say:
            .dictateAnIdea
        case .snap:
            .snapAnIdea
        case .share:
            nil
        }
    }
}
