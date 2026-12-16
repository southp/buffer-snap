import CoreGraphics
import Foundation
import Observation

/// The thumbnails the capture list is showing, read and decoded off the main thread as rows come on screen:
/// `docs/decisions/163-thumbnails-load-per-row.md`.
///
/// It keeps only the ones asked for last, so a list of 500 captures takes no more memory than a short one.
@Observable
@MainActor
public final class ThumbnailLoader {
    /// What there is to show for one picture or video.
    public enum Thumbnail: Sendable, Equatable {
        /// Not read yet, or let go of since.
        case loading
        case image(CGImage)
        /// There is none, or it can't be read.
        case missing
    }

    /// How many are kept: a few screens' worth. It has to be more than fit on one, or what's showing would go blank.
    public nonisolated static let defaultCapacity = 120

    private var thumbnails: [CaptureMedia.ID: Thumbnail] = [:]
    /// What was asked for, the latest last. Whatever isn't here any more isn't in `thumbnails` either.
    @ObservationIgnored private var recent: [CaptureMedia.ID] = []

    private let store: any MediaStore
    private let capacity: Int

    public init(store: any MediaStore, capacity: Int = ThumbnailLoader.defaultCapacity) {
        self.store = store
        self.capacity = capacity
    }

    /// What to draw for `media` right now.
    public func thumbnail(for media: CaptureMedia) -> Thumbnail {
        thumbnails[media.id] ?? .loading
    }

    /// Loads what isn't here yet of one row's `media`, for when the row comes on screen. They all appear at once. If
    /// the row is gone before that, and so the calling task is cancelled, the rest isn't read.
    ///
    /// One that was missing is looked for again.
    public func load(_ media: [CaptureMedia]) async {
        keep(media.map(\.id))
        var loaded: [CaptureMedia.ID: Thumbnail] = [:]
        for item in media where !hasImage(for: item) {
            guard !Task.isCancelled else {
                break
            }
            loaded[item.id] = await Self.read(item, from: store)
        }
        // Newer rows may have pushed some of these out meanwhile.
        loaded = loaded.filter { recent.contains($0.key) }
        if !loaded.isEmpty {
            thumbnails.merge(loaded) { _, new in new }
        }
    }

    /// Moves `ids` to the end of the line, and lets go of the oldest past `capacity`.
    private func keep(_ ids: [CaptureMedia.ID]) {
        recent.removeAll(where: ids.contains)
        recent.append(contentsOf: ids)
        let excess = recent.prefix(max(recent.count - capacity, 0))
        guard !excess.isEmpty else {
            return
        }
        recent.removeFirst(excess.count)
        for id in excess where thumbnails[id] != nil {
            thumbnails[id] = nil
        }
    }

    private func hasImage(for media: CaptureMedia) -> Bool {
        guard case .image = thumbnail(for: media) else {
            return false
        }
        return true
    }

    /// `nonisolated` and `async`, so decoding is off the main thread too.
    private nonisolated static func read(_ media: CaptureMedia, from store: any MediaStore) async -> Thumbnail {
        guard let data = await store.thumbnail(for: media), let image = MediaThumbnail.decoded(data) else {
            return .missing
        }
        return .image(image)
    }
}
