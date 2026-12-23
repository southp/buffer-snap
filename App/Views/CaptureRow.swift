import BufferSnapCore
import SwiftUI

/// One capture in the list: its kind's symbol, its text (or what it holds), how long ago it was made, its status unless
/// its batch's header shows it, and its pictures and videos.
struct CaptureRow: View {
    let capture: Capture
    /// The moment "5 minutes ago" counts from. Passed in rather than read from the clock, so snapshots are stable.
    let now: Date
    /// What to draw for each picture or video right now.
    let thumbnail: (CaptureMedia) -> ThumbnailLoader.Thumbnail
    /// Called with the capture's media when the row comes on screen.
    let onShowMedia: ([CaptureMedia]) async -> Void
    /// Whether it shows its own status. Not in a batch of several, whose header shows the idea's:
    /// `docs/decisions/189-one-status-per-idea.md`.
    var showsStatus = true

    @Environment(\.locale) private var locale
    @Environment(\.calendar) private var calendar
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            // Beside the symbol and the status, the largest text would have room for a few letters a line.
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        symbol
                        description
                    }
                    strip
                    statusBadge
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    symbol
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            description
                            Spacer(minLength: 8)
                            statusBadge
                        }
                        strip
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var symbol: some View {
        Image(systemName: symbolName)
            // The Latin "Aa" everywhere: in Chinese, iOS swaps it for characters that say "format".
            .environment(\.locale, Locale(identifier: "en"))
            .font(.inter(.subheadline, weight: .semibold))
            .foregroundStyle(Theme.muted)
            .accessibilityLabel(contents)
            // Without text, the title already says what's in it; don't read it twice.
            .accessibilityHidden(title == contents)
    }

    private var description: some View {
        VStack(alignment: .leading, spacing: 4) {
            // In full: it's the only place to check what was heard before it reaches Buffer.
            Text(title)
                .font(.inter(.body))
                .foregroundStyle(Theme.ink)
            Text(relativeTimestamp)
                .font(.inter(.footnote))
                .foregroundStyle(Theme.muted)
        }
    }

    @ViewBuilder
    private var statusBadge: some View {
        if showsStatus {
            CaptureStatusBadge(status: capture.status)
        }
    }

    @ViewBuilder
    private var strip: some View {
        if let media = capture.media, !media.isEmpty {
            CaptureMediaStrip(media: media, thumbnail: thumbnail, onAppear: onShowMedia)
        }
    }

    private var title: String {
        guard let text = capture.text, !text.isEmpty else {
            return contents
        }
        return text
    }

    private var counts: MediaCounts {
        MediaCounts(of: capture.media ?? [])
    }

    /// What's in the capture besides its text: "3 pictures, 1 video", or its kind's name.
    private var contents: String {
        counts.isEmpty ? capture.kind.displayName.text(in: locale) : counts.text(locale: locale)
    }

    private var symbolName: String {
        counts.isOnlyVideos ? "video" : capture.kind.symbolName
    }

    private var relativeTimestamp: String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.dateTimeStyle = .named
        // A capture made after `now` (the clock moved on since it was read) reads "now", never "in 10 seconds".
        return formatter.localizedString(for: capture.createdAt, relativeTo: max(now, capture.createdAt))
    }
}

extension Capture.Kind {
    /// The SF Symbol shown for this kind.
    fileprivate var symbolName: String {
        switch self {
        case .text:
            "textformat"
        case .photo:
            "photo"
        }
    }

    /// The name shown when a capture has no text.
    fileprivate var displayName: LocalizedStringResource {
        switch self {
        case .text:
            "Text"
        case .photo:
            "Photo"
        }
    }
}
