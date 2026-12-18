import BufferSnapCore
import SwiftUI

/// What's above a batch in the list: when it goes or what became of it, and what can be done about that.
struct CaptureBatchHeader: View {
    let batch: CaptureBatch
    /// The moment that decides whether the batch is still counting down. Passed in, so snapshots are stable.
    let now: Date
    /// Whether anyone is signed in. Without a session nothing goes, so there's nothing to offer or promise.
    var isSignedIn = true
    /// Whether its pictures or videos can't go before someone signs in again, so there's no time to promise.
    var needsSignInAgain = false
    /// How far its files are, while they're being uploaded, or `nil` if nothing is.
    var uploadProgress: UploadProgress?
    /// Called when the user asks to send the open batch without waiting.
    let onSendNow: () -> Void
    /// Called when the user asks to send a failed batch again.
    let onResend: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @ViewBuilder
    var body: some View {
        if needsSignInAgain {
            row(Text("Waiting for you to sign in again"))
        } else if isSignedIn {
            signedIn
        } else {
            signedOut
        }
    }

    @ViewBuilder
    private var signedIn: some View {
        switch batch.state {
        case .open, .closed:
            waiting
        case .failed:
            let message = BatchFailureMessage(batch)
            row(Text(message.title), detail: message.detail.map { Text($0) }, action: "Resend", onResend)
        case .submitted where hasSeveralCaptures:
            row(Text("Sent as one idea"))
        case .submitted, .unsendable:
            // A single capture's own row already says it all.
            EmptyView()
        }
    }

    /// On its way, counting down, or held up by something that passes.
    @ViewBuilder
    private var waiting: some View {
        if let uploadProgress {
            row(Text(uploadProgress.title))
        } else if case .open(let sendsAt) = batch.state, batch.isWaiting(at: now) {
            row(sendsTitle(at: sendsAt), action: "Send now", onSendNow)
        } else {
            row(hasSeveralCaptures ? Text("Waiting to send as one idea") : Text("Waiting to send"))
        }
    }

    /// Whether what's under the header is several rows, which then needs saying that they're one idea:
    /// `docs/decisions/163-say-one-idea-before-its-sent.md`.
    private var hasSeveralCaptures: Bool {
        batch.captures.count > 1
    }

    /// The idea's one status, shown here for several captures, whose rows then show none. A single capture's row shows
    /// its own: `docs/decisions/189-one-status-per-idea.md`.
    private var status: Capture.Status? {
        hasSeveralCaptures ? batch.status : nil
    }

    private func sendsTitle(at sendsAt: Date) -> Text {
        hasSeveralCaptures
            ? Text("Sends as one idea at \(sendsAt, format: .dateTime.hour().minute())")
            : Text("Sends at \(sendsAt, format: .dateTime.hour().minute())")
    }

    /// Nothing goes while signed out: it's safe here, and a sign-in decides the rest.
    @ViewBuilder
    private var signedOut: some View {
        switch batch.state {
        case .open, .closed:
            row(Text("Stored on this iPhone"))
        case .failed where batch.failure == .heldAtSignIn:
            row(Text("Stored on this iPhone"))
        case .failed:
            row(Text(BatchFailureMessage(batch).title))
        case .submitted where hasSeveralCaptures:
            row(Text("Sent as one idea"))
        case .submitted, .unsendable:
            EmptyView()
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if let status {
            CaptureStatusBadge(status: status)
                .accessibilityHidden(true)
        }
    }

    private func row(
        _ title: Text,
        detail: Text? = nil,
        action: LocalizedStringKey? = nil,
        _ perform: @escaping () -> Void = {}
    ) -> some View {
        // Beside the action, the largest text would have room for a few letters a line.
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout =
            isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                title
                if let detail {
                    detail
                        .font(.inter(.footnote))
                }
            }
            .foregroundStyle(Theme.muted)
            // Read once, with what the header says, and not again for each capture.
            .accessibilityElement(children: .combine)
            .modifier(IdeaStatusValue(status: status))
            if isStacked {
                statusBadge
            } else {
                Spacer(minLength: 8)
            }
            if let action {
                // Borderless, or a tap anywhere in the header would count.
                Button(action, action: perform)
                    .buttonStyle(.borderless)
                    .font(.inter(.subheadline, weight: .bold))
                    .foregroundStyle(Theme.tomatoText)
            }
            if !isStacked {
                statusBadge
            }
        }
        .font(.inter(.subheadline, weight: .medium))
        // Section headers can capitalize their text by default, and this one reads as a sentence.
        .textCase(nil)
    }
}

/// The idea's status as VoiceOver's value for the header's text, so it's read once, with what the header says. A single
/// capture's header has none: its row reads its own.
private struct IdeaStatusValue: ViewModifier {
    let status: Capture.Status?

    func body(content: Content) -> some View {
        if let status {
            content.accessibilityValue(Text(status.displayName))
        } else {
            content
        }
    }
}
