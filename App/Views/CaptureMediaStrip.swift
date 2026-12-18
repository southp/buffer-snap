import BufferSnapCore
import SwiftUI

/// A capture's pictures and videos as small square tiles, up to two rows for as many as one idea holds. They show what
/// was captured and don't open: the list isn't a photo viewer.
///
/// The tiles' size comes from the width alone, so a thumbnail that arrives moves nothing. VoiceOver skips the tiles, as
/// the row says how many there are of what.
struct CaptureMediaStrip: View {
    let media: [CaptureMedia]
    /// What to draw for each one right now.
    let thumbnail: (CaptureMedia) -> ThumbnailLoader.Thumbnail
    /// Called when the strip comes on screen. Its task is cancelled when the strip leaves.
    let onAppear: ([CaptureMedia]) async -> Void

    var body: some View {
        ThumbnailGrid(columns: media.count > 4 ? 5 : 4) {
            ForEach(media) { item in
                CaptureMediaTile(media: item, thumbnail: thumbnail(item))
            }
        }
        .accessibilityHidden(true)
        .task(id: media) {
            await onAppear(media)
        }
    }
}

/// One picture or video: its thumbnail in an ink outline, with a play symbol and the length on a video, and "GIF" on a
/// GIF.
private struct CaptureMediaTile: View {
    let media: CaptureMedia
    let thumbnail: ThumbnailLoader.Thumbnail

    @Environment(\.locale) private var locale

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.thumbnailCornerRadius, style: .continuous)
    }

    var body: some View {
        // The divider color takes the tile's size, whatever the picture's is, and shows until there's a picture.
        Theme.divider
            .overlay {
                picture
            }
            .overlay {
                mark
                    .padding(2)
                    // It has to fit the tile, which doesn't grow with the text. The row's own text says what it is.
                    .dynamicTypeSize(.large)
            }
            // Just inside the outline, or the picture shows past it where a tile's edge falls between pixels.
            .clipShape(shape.inset(by: 0.5))
            .overlay {
                shape.strokeBorder(Theme.ink, lineWidth: Theme.pillBorderWidth)
            }
    }

    @ViewBuilder
    private var picture: some View {
        switch thumbnail {
        case .loading:
            EmptyView()
        case .image(let image):
            Image(decorative: image, scale: 1)
                .resizable()
                .scaledToFill()
        case .missing where media.kind == .picture:
            Image(systemName: "photo")
                .font(.inter(.body))
                .foregroundStyle(Theme.muted)
                .dynamicTypeSize(.large)
        case .missing:
            // Its mark already says what it is.
            EmptyView()
        }
    }

    @ViewBuilder
    private var mark: some View {
        switch media.kind {
        case .picture:
            EmptyView()
        case .gif:
            ThumbnailLabel(text: Text("GIF"))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .padding(.bottom, 2)
        case .video:
            VStack(spacing: 2) {
                Badge(diameter: 20) {
                    Image(systemName: "play.fill")
                        .font(.inter(.caption2))
                }
                if let duration = media.duration {
                    ThumbnailLabel(text: Text(verbatim: VideoLength.text(duration, locale: locale)))
                }
            }
        }
    }
}

/// A few letters on top of a picture, on a surface of their own so they can be read on any. The camera's strip uses it
/// too, for a clip's length.
struct ThumbnailLabel: View {
    let text: Text

    var body: some View {
        text
            .font(.inter(.caption2, weight: .bold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background {
                OutlinedShape(shape: Capsule(style: .circular), lineWidth: 1)
            }
    }
}

/// How long a video is, as a player shows it: "0:42", or "1:02:33" past an hour.
enum VideoLength {
    static func text(_ seconds: TimeInterval, locale: Locale) -> String {
        // A clip of half a second isn't "0:00".
        let duration = Duration.seconds(max(seconds.rounded(), 1))
        let pattern: Duration.TimeFormatStyle.Pattern = duration < .seconds(3600) ? .minuteSecond : .hourMinuteSecond
        return duration.formatted(.time(pattern: pattern).locale(locale))
    }
}

/// Squares in rows of `columns`, as wide as the space allows, from the leading edge. Every size follows from the width,
/// so a row in the list has its final height at once.
private struct ThumbnailGrid: Layout {
    let columns: Int
    var spacing: CGFloat = 5

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let rows = CGFloat((subviews.count + columns - 1) / columns)
        return CGSize(width: width, height: rows * side(in: width) + max(rows - 1, 0) * spacing)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let side = side(in: bounds.width)
        for (index, subview) in subviews.enumerated() {
            let origin = CGPoint(
                x: bounds.minX + CGFloat(index % columns) * (side + spacing),
                y: bounds.minY + CGFloat(index / columns) * (side + spacing)
            )
            subview.place(at: origin, proposal: ProposedViewSize(width: side, height: side))
        }
    }

    private func side(in width: CGFloat) -> CGFloat {
        max((width - CGFloat(columns - 1) * spacing) / CGFloat(columns), 0)
    }
}
