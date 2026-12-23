import BufferSnapCore
import SwiftUI

/// A status as a pill: Sun while it waits, Mint once it's in Buffer, Tomato if it didn't get there. A single capture's
/// row shows its own, and the header of a batch of several shows the idea's:
/// `docs/decisions/189-one-status-per-idea.md`.
struct CaptureStatusBadge: View {
    let status: Capture.Status

    var body: some View {
        Pill(text: Text(status.displayName), fill: fill)
    }

    private var fill: Color {
        switch status {
        case .pending:
            Theme.sun
        case .submitted:
            Theme.mint
        case .failed:
            Theme.tomato
        }
    }
}

extension Capture.Status {
    /// What its pill says, and what VoiceOver reads where the pill is part of something else.
    var displayName: LocalizedStringResource {
        switch self {
        case .pending:
            "Pending"
        case .submitted:
            "Submitted"
        case .failed:
            "Failed"
        }
    }
}
