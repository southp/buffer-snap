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

    /// Where it can go, in the guide's order. Only Dictate an Idea has a Home Screen widget.
    public var placements: [ControlPlacement] {
        switch self {
        case .dictateAnIdea:
            ControlPlacement.allCases
        case .snapAnIdea:
            ControlPlacement.allCases.filter { $0 != .homeScreen }
        }
    }
}
