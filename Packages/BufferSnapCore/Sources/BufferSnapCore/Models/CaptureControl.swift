import Foundation

/// A control that captures an idea with one press. Both go to the same places with the same steps
/// (`ControlPlacement`), and only the name and the symbol differ.
public enum CaptureControl: CaseIterable, Hashable, Sendable {
    case dictateAnIdea
    case snapAnIdea

    /// The control's name, as iOS lists it (`Widget/`).
    public var name: LocalizedStringResource {
        switch self {
        case .dictateAnIdea:
            "Dictate an Idea"
        case .snapAnIdea:
            "Snap an Idea"
        }
    }

    /// What it's for, and why it has to be put somewhere first.
    public var introduction: LocalizedStringResource {
        switch self {
        case .dictateAnIdea:
            "Press it and speak. First, put it where it's easy to press."
        case .snapAnIdea:
            "Press it, take pictures and tap Done. First, put it where it's easy to press."
        }
    }

    /// Whether its widget also goes in the Lock Screen's row under the clock. Only Snap an Idea's does: a tap there may
    /// only open the app, which is pointless for a dictation (`docs/decisions/191-snap-lock-screen-widget.md`).
    public var hasLockScreenWidget: Bool {
        self == .snapAnIdea
    }

    /// Where it can go, in the guide's order: everywhere, as each one has a Home Screen widget too
    /// (`docs/decisions/187-snap-home-screen-widget.md`).
    public var placements: [ControlPlacement] {
        ControlPlacement.allCases
    }
}
