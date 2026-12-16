import Foundation

/// Where the files behind a capture's pictures and videos are kept, each with a small thumbnail:
/// `docs/decisions/159-media-files.md`.
///
/// A capture names its files, and `MediaCleaningCaptureStore` deletes what no capture needs. A file that was just added
/// has no capture yet, so it's out of the clean-up's reach until `claim(_:)` says that its capture is saved.
public protocol MediaStore: Sendable {
    /// Copies the file at `url` in, and makes its thumbnail. The original stays where it is: whoever made it deletes it
    /// once the capture is saved, so a crash in between loses nothing. Throws a `MediaStoreError` if it's neither a
    /// picture nor a video.
    func add(copying url: URL) async throws -> CaptureMedia
    /// The capture that names `media` is saved, so from now on the files stay only as long as it needs them.
    func claim(_ media: [CaptureMedia]) async
    /// The full-size file, or `nil` if it's gone.
    func fileURL(for media: CaptureMedia) async -> URL?
    /// The thumbnail's image data, or `nil` if there is none. It outlives the full-size file.
    func thumbnail(for media: CaptureMedia) async -> Data?
    /// The names of every file and thumbnail the clean-up may delete, which leaves out what isn't claimed yet.
    func claimedFileNames() async throws -> Set<String>
    /// Deletes the files named `fileNames`. Skips any that are gone.
    func remove(_ fileNames: Set<String>) async throws
}

/// Why a file couldn't be added. Never holds its name or path, so it's safe to log.
public enum MediaStoreError: Error, Equatable, Sendable {
    /// Neither a picture nor a video, going by the file's extension.
    case unsupportedType
}

/// A `MediaStore` that copies nothing, for tests, previews and the mocked app: a "file" is the original it was given,
/// and its thumbnail is a few made-up bytes.
public actor InMemoryMediaStore: MediaStore {
    private var files: [String: URL] = [:]
    private var thumbnails: [String: Data] = [:]
    private var unclaimed: Set<String> = []

    public init() {}

    public func add(copying url: URL) throws -> CaptureMedia {
        guard let kind = CaptureMedia.Kind(fileExtension: url.pathExtension) else {
            throw MediaStoreError.unsupportedType
        }
        let media = CaptureMedia(fileName: "\(UUID().uuidString).\(url.pathExtension)", kind: kind, byteCount: 1)
        files[media.fileName] = url
        thumbnails[media.thumbnailFileName] = Data("thumbnail".utf8)
        unclaimed.formUnion(media.fileNames)
        return media
    }

    public func claim(_ media: [CaptureMedia]) {
        unclaimed.subtract(media.flatMap(\.fileNames))
    }

    public func fileURL(for media: CaptureMedia) -> URL? {
        files[media.fileName]
    }

    public func thumbnail(for media: CaptureMedia) -> Data? {
        thumbnails[media.thumbnailFileName]
    }

    public func claimedFileNames() -> Set<String> {
        Set(files.keys).union(thumbnails.keys).subtracting(unclaimed)
    }

    public func remove(_ fileNames: Set<String>) {
        for name in fileNames {
            files[name] = nil
            thumbnails[name] = nil
        }
    }
}

extension CaptureMedia {
    /// Both names it has in the store: the file's and the thumbnail's.
    var fileNames: [String] {
        [fileName, thumbnailFileName]
    }
}
