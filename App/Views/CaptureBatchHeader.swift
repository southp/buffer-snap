import BufferSnapCore
import SwiftUI

/// What's above a batch in the list: when it goes or what became of it, and what can be done about that.
struct CaptureBatchHeader: View {
    let batch: CaptureBatch
    /// The moment that decides whether the batch is still counting down. Passed in, so snapshots are stable.
    let now: Date
    /// Whether anyone is signed in. Without a session nothing goes, so there's nothing to offer or promise.
    var isSignedIn = true
    /// Called when the user asks to send the open batch without waiting.
    let onSendNow: () -> Void
    /// Called when the user asks to send a failed batch again.
    let onResend: () -> Void

    @ViewBuilder
    var body: some View {
        if isSignedIn {
            signedIn
        } else {
            signedOut
        }
    }

    @ViewBuilder
    private var signedIn: some View {
        switch batch.state {
        case .open(let sendsAt) where batch.isWaiting(at: now):
            row(sendsTitle(at: sendsAt), action: "Send now", onSendNow)
        case .open, .closed:
            row(hasSeveralCaptures ? Text("Waiting to send as one idea") : Text("Waiting to send"))
        case .failed:
            row(failureTitle, detail: failureDetail, action: "Resend", onResend)
        case .submitted where hasSeveralCaptures:
            row(Text("Sent as one idea"))
        case .submitted, .unsendable:
            // A single capture's own row already says it all.
            EmptyView()
        }
    }

    /// Whether what's under the header is several rows, which then needs saying that they're one idea:
    /// `docs/decisions/163-say-one-idea-before-its-sent.md`.
    private var hasSeveralCaptures: Bool {
        batch.captures.count > 1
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
            row(failureTitle)
        case .submitted where hasSeveralCaptures:
            row(Text("Sent as one idea"))
        case .submitted, .unsendable:
            EmptyView()
        }
    }

    /// Why it wasn't sent: `docs/decisions/46-say-why-a-batch-failed.md`.
    private var failureTitle: Text {
        switch batch.failure {
        case .refused:
            Text("Buffer refused this idea")
        case .serverTrouble:
            Text("Not sent: Buffer kept failing")
        case .heldAtSignIn:
            Text("Held at sign-in")
        // #163 says what would help.
        case .unreadableMedia, .locationNotRemoved, .mediaTooLarge, .videoTooLong, .refusedMedia, nil:
            Text("Not sent")
        }
    }

    /// What would help, when Resend alone might not.
    private var failureDetail: Text? {
        switch batch.failure {
        case .refused where batch.captures.count > 1:
            Text("Resend will likely fail again. Delete some of its captures, then resend the rest.")
        case .refused:
            Text("Resend will likely fail again.")
        case .heldAtSignIn:
            Text("Saved before this sign-in. Resend sends it to the account signed in now.")
        case .serverTrouble, .unreadableMedia, .locationNotRemoved, .mediaTooLarge, .videoTooLong, .refusedMedia,
            nil:
            nil
        }
    }

    private func row(
        _ title: Text,
        detail: Text? = nil,
        action: LocalizedStringKey? = nil,
        _ perform: @escaping () -> Void = {}
    ) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                title
                if let detail {
                    detail
                        .font(.inter(.footnote))
                }
            }
            .foregroundStyle(Theme.muted)
            Spacer(minLength: 8)
            if let action {
                // Borderless, or a tap anywhere in the header would count.
                Button(action, action: perform)
                    .buttonStyle(.borderless)
                    .font(.inter(.subheadline, weight: .bold))
                    .foregroundStyle(Theme.tomatoText)
            }
        }
        .font(.inter(.subheadline, weight: .medium))
        // Section headers can capitalize their text by default, and this one reads as a sentence.
        .textCase(nil)
    }
}
