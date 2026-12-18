import BufferSnapCore
import SwiftUI
import UIKit

/// The pictures and clips taken so far, the newest in view, a clip with its length as the list shows it. Only one
/// that's saved shows itself. Tapping it asks whether to remove it, as a slip of the thumb next to the shutter mustn't
/// lose a picture.
struct SnapShotStrip: View {
    let shots: [SnapIdeaSession.Shot]
    let isEnabled: Bool
    /// Called once the user has confirmed.
    let onRemove: (SnapIdeaSession.Shot.ID) -> Void

    /// The picture being asked about, the only state here.
    @State private var removing: SnapIdeaSession.Shot.ID?
    @ScaledMetric(relativeTo: .body) private var scaledSide: CGFloat = 60
    @Environment(\.locale) private var locale

    /// Grows with the text, up to what leaves room for the viewfinder.
    private var side: CGFloat {
        min(scaledSide, 88)
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(shots.enumerated()), id: \.element.id) { index, shot in
                    tile(shot, number: index + 1)
                }
            }
            .padding(.horizontal, Theme.cardMargin)
            .frame(height: side)
        }
        .defaultScrollAnchor(.trailing)
        .defaultScrollAnchor(shots.count > 4 ? .trailing : .center, for: .alignment)
        .frame(height: side)
        // To the edges of the screen, so it doesn't look cut off inside its margins.
        .padding(.horizontal, -Theme.cardMargin)
    }

    @ViewBuilder
    private func tile(_ shot: SnapIdeaSession.Shot, number: Int) -> some View {
        switch shot.state {
        case .saving:
            framed {
                ProgressView()
                    .tint(Theme.ink)
            }
            .accessibilityElement()
            .accessibilityLabel(Text("\(name(of: shot, number: number)), saving"))
        case .saved(let thumbnail):
            Button {
                removing = shot.id
            } label: {
                framed {
                    picture(thumbnail)
                        .overlay {
                            mark(shot.kind)
                        }
                }
            }
            .buttonStyle(.plain)
            .disabled(!isEnabled)
            .accessibilityLabel(name(of: shot, number: number))
            .accessibilityHint("Asks whether to remove it")
            // On the picture rather than the strip, so it points at the one it's about.
            .confirmationDialog(
                shot.kind == .picture ? "Remove this picture?" : "Remove this clip?",
                isPresented: isConfirming(shot.id),
                titleVisibility: .visible
            ) {
                Button("Remove", role: .destructive) {
                    onRemove(shot.id)
                }
                Button("Keep", role: .cancel) {}
            } message: {
                Text("It's deleted from this iPhone, and won't be in your idea.")
            }
        }
    }

    /// "Picture 2 of 3", or "Clip 2 of 3, 12 seconds".
    private func name(of shot: SnapIdeaSession.Shot, number: Int) -> Text {
        switch shot.kind {
        case .picture:
            Text("Picture \(number) of \(shots.count)")
        case .clip(let duration):
            Text("Clip \(number) of \(shots.count), \(Self.spoken(duration))")
        }
    }

    /// "12 seconds", for VoiceOver, where "0:12" would be read out as a time of day.
    private static func spoken(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds.rounded()).formatted(.units(width: .wide))
    }

    /// A clip's play symbol and length, as on a video in the list.
    @ViewBuilder
    private func mark(_ kind: SnapIdeaSession.ShotKind) -> some View {
        if case .clip(let duration) = kind {
            VStack(spacing: 2) {
                Badge(diameter: 20) {
                    Image(systemName: "play.fill")
                        .font(.inter(.caption2))
                }
                ThumbnailLabel(text: Text(verbatim: VideoLength.text(duration, locale: locale)))
            }
        }
    }

    private func isConfirming(_ id: SnapIdeaSession.Shot.ID) -> Binding<Bool> {
        Binding(
            get: { removing == id },
            set: { isPresented in
                if !isPresented && removing == id {
                    removing = nil
                }
            }
        )
    }

    @ViewBuilder
    private func picture(_ thumbnail: Data?) -> some View {
        if let image = thumbnail.flatMap(UIImage.init(data:)) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            Image(systemName: "photo")
                .font(.inter(.body))
                .foregroundStyle(Theme.ink)
        }
    }

    private func framed(@ViewBuilder _ content: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Theme.surface
            .frame(width: side, height: side)
            .overlay {
                content()
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(Theme.ink, lineWidth: Theme.borderWidth)
            }
            .contentShape(shape)
    }
}
