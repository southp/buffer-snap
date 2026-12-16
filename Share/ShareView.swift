import BufferSnapInbox
import SwiftUI

/// Shows how `session` is going.
struct ShareScreen: View {
    let session: ShareSession
    let onClose: () -> Void

    var body: some View {
        ShareView(
            phase: session.phase,
            isTakingLong: session.isTakingLong,
            leavesSomethingOut: session.leavesSomethingOut,
            onCancel: session.cancel,
            onClose: onClose
        )
    }
}

/// How a share is going, in a few words and with one button at most.
struct ShareView: View {
    let phase: ShareSession.Phase
    var isTakingLong = false
    var leavesSomethingOut = false
    let onCancel: () -> Void
    let onClose: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            // At the largest text sizes.
            ScrollView {
                content
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.paper)
        .onChange(of: phase) { _, phase in
            if phase.isOver {
                announce([phase.title] + details)
            }
        }
        .onChange(of: isTakingLong) { _, isTakingLong in
            if isTakingLong {
                announce(details)
            }
        }
    }

    private var content: some View {
        VStack(spacing: 20) {
            Badge(fill: phase.badgeColor, diameter: 64) {
                Image(systemName: phase.symbolName)
                    .font(.inter(.title2, weight: .bold))
            }
            .accessibilityHidden(true)
            VStack(spacing: 8) {
                Text(phase.title)
                    .caveat(.largeTitle)
                    // Centered, what it draws past its frame moves the text to the right.
                    .multilineTextAlignment(.leading)
                    // Large enough by then, and so it stays on one line.
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                ForEach(details.indices, id: \.self) { index in
                    Text(details[index])
                        .font(.inter(.body))
                        .foregroundStyle(Theme.ink)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            button
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }

    private var details: [LocalizedStringResource] {
        switch phase {
        case .saving:
            isTakingLong ? ["Anything that's only in iCloud has to download first."] : []
        case .saved:
            leavesSomethingOut ? ["Only the pictures and videos. BufSnap doesn't take links or text."] : []
        case .savedSome(let saved, let total, let missing, let problem):
            ["\(saved) of \(total) are in BufSnap. Missing: \(numbers(missing)).", problem.advice]
        case .notSaved(_, let problem):
            [problem.advice]
        case .cancelled:
            []
        }
    }

    /// Such as "#3, #7 and #12–30".
    private func numbers(_ ranges: [ClosedRange<Int>]) -> String {
        ranges
            .map { range in
                range.count == 1 ? "#\(range.lowerBound)" : "#\(range.lowerBound)–\(range.upperBound)"
            }
            .formatted(.list(type: .and).locale(locale))
    }

    @ViewBuilder
    private var button: some View {
        switch phase {
        case .saving:
            Button("Cancel", action: onCancel)
                .buttonStyle(.paperInkSecondary)
        case .savedSome, .notSaved:
            Button("Close", action: onClose)
                .buttonStyle(.paperInkPrimary)
        case .saved, .cancelled:
            EmptyView()
        }
    }

    /// Over whatever VoiceOver is saying, as "Saved" is gone in a moment.
    private func announce(_ texts: [LocalizedStringResource]) {
        var announcement = AttributedString(texts.map { String(localized: $0) }.joined(separator: " "))
        announcement.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(announcement).post()
    }
}

extension ShareSession.Phase {
    fileprivate var title: LocalizedStringResource {
        switch self {
        case .saving(let number, let total):
            total > 1 ? "Saving \(number) of \(total)…" : "Saving…"
        case .saved:
            "Saved"
        case .savedSome:
            "Not all saved"
        case .notSaved:
            "Not saved"
        case .cancelled:
            "Cancelled"
        }
    }

    fileprivate var symbolName: String {
        switch self {
        case .saving:
            "tray.and.arrow.down.fill"
        case .saved:
            "checkmark"
        case .savedSome, .notSaved:
            "exclamationmark"
        case .cancelled:
            "xmark"
        }
    }

    fileprivate var badgeColor: Color {
        switch self {
        case .saving, .cancelled:
            Theme.sun
        case .saved:
            Theme.mint
        case .savedSome, .notSaved:
            Theme.tomato
        }
    }

    fileprivate var isOver: Bool {
        if case .saving = self {
            return false
        }
        return true
    }
}

extension ShareProblem {
    /// What went wrong, and what would help.
    fileprivate var advice: LocalizedStringResource {
        switch self {
        case .iPhoneFull:
            "Your iPhone is full. Free up some space, then share again."
        case .notAvailable:
            "Loading from this app failed. For anything in iCloud, check your connection, then share again."
        case .unreadable:
            "BufSnap can't read this kind of picture or video."
        case .other:
            "Something went wrong. Try sharing again."
        case .unclear:
            "Something went wrong at the end. Check what's in BufSnap before you share again."
        }
    }
}
