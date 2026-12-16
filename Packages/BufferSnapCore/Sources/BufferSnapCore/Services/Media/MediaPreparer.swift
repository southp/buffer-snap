import Foundation

/// Makes the copy of a picture or video that's safe to upload: without its location, and within Buffer's limits.
/// `docs/decisions/160-always-remove-location.md`.
///
/// What uploads takes a `PreparedMedia`, never a plain file, so nothing can skip this.
public protocol MediaPreparer: Sendable {
    /// Prepares a copy of the file at `file`, which stays as it is. What it is comes from its content, not its name.
    ///
    /// Throws a `MediaPreparationError`, or a `CancellationError` if its task is cancelled. Either way nothing is left
    /// behind, so trying again starts from scratch.
    func prepare(_ file: URL) async throws -> PreparedMedia
    /// Deletes a copy that's no longer needed. Skips one that's gone.
    func discard(_ media: PreparedMedia) async
    /// Deletes every copy, including what a crash left behind. Only for when nothing is being prepared or uploaded.
    func discardAll() async
}

/// Why a file couldn't be prepared. Never holds its name or path, so it's safe to log.
public enum MediaPreparationError: Error, Equatable, Sendable {
    /// The file can't be sent, and trying again won't change that: the capture fails with this reason.
    case failed(Capture.Failure)
    /// iOS stopped it, as it does with compressing in the background, or the iPhone is full. Nothing is wrong with the
    /// file, so the capture stays pending, and it starts again the next time the app runs.
    case interrupted
}

/// The most bytes each kind of file can have.
public struct MediaSizeLimits: Sendable, Equatable {
    /// What Buffer takes: `docs/decisions/160-hundred-megabytes-per-video.md`. Buffer counts 10 MB as 10,485,760 bytes.
    /// For a video it's what fits in one request, counted the smaller way, as the guide doesn't say which it means.
    public static let buffer = MediaSizeLimits(
        picture: 10 * 1024 * 1024,
        gif: 15 * 1024 * 1024,
        video: 100_000_000
    )

    public let picture: Int
    public let gif: Int
    public let video: Int

    public init(picture: Int, gif: Int, video: Int) {
        self.picture = picture
        self.gif = gif
        self.video = video
    }

    func limit(for kind: CaptureMedia.Kind) -> Int {
        switch kind {
        case .picture: picture
        case .gif: gif
        case .video: video
        }
    }
}
