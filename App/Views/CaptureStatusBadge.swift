import BufferSnapCore
import SwiftUI

/// A status as a pill: Sun while it waits, Mint once it's in Buffer, Tomato if it didn't get there.
struct CaptureStatusBadge: View {
    let status: Capture.Status

    var body: some View {
        Pill(text: Text(label), fill: fill)
    }

    private var label: String {
        switch status {
        case .pending:
            "Pending"
        case .submitted:
            "Submitted"
        case .failed:
            "Failed"
        }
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
