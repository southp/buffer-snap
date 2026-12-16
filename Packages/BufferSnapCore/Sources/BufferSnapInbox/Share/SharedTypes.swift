import UniformTypeIdentifiers

/// What one shared item is, and the order to ask for it in. An app can offer the same picture in several formats, and a
/// Live Photo comes with its video.
struct SharedTypes: Equatable {
    let isVideo: Bool
    /// The best first.
    let types: [UTType]

    /// `nil` if it's neither a picture nor a video. `identifiers` is in the order the app offers them, which is the
    /// most faithful first.
    init?(_ identifiers: [String]) {
        let offered = identifiers.compactMap { UTType($0) }
        let pictures = offered.filter { $0.conforms(to: .image) }
        let videos = offered.filter { $0.conforms(to: .movie) }
        // A Live Photo is a picture to whoever shares it, however it's offered.
        let isLivePhoto = identifiers.contains { $0.hasPrefix(UTType.livePhoto.identifier) }
        guard let first = offered.first(where: { MediaKind($0) != nil }) else {
            return nil
        }
        isVideo = first.conforms(to: .movie) && !(isLivePhoto && !pictures.isEmpty)
        let candidates = isVideo ? videos : pictures
        types = candidates.enumerated()
            .sorted { (Self.rank($0.element), $0.offset) < (Self.rank($1.element), $1.offset) }
            .map(\.element)
    }

    private static func rank(_ type: UTType) -> Int {
        if type.conforms(to: .gif) {
            // Any other format would only have its first frame.
            return 0
        }
        if type.conforms(to: .rawImage) {
            // Buffer doesn't take it, so it would become a JPEG anyway, and the camera's own is better.
            return 2
        }
        // Types that only say "a picture" tell the least about what comes.
        return type == .image || type == .movie ? 3 : 1
    }
}
