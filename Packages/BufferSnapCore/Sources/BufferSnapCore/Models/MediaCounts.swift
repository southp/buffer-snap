/// How many of each kind a capture's media holds, for the list to say: "3 pictures, 1 video".
public struct MediaCounts: Sendable, Equatable {
    public let pictures: Int
    public let gifs: Int
    public let videos: Int

    public init(of media: [CaptureMedia]) {
        pictures = media.count { $0.kind == .picture }
        gifs = media.count { $0.kind == .gif }
        videos = media.count { $0.kind == .video }
    }

    public var isEmpty: Bool {
        pictures + gifs + videos == 0
    }

    /// Whether there's nothing but video, which the list marks differently from pictures.
    public var isOnlyVideos: Bool {
        videos > 0 && pictures + gifs == 0
    }
}
