import Foundation

/// A file that's safe to upload: read back, it has no location, and it's within the limits.
///
/// Only `checked(_:kind:limits:)` and the mock can make one, so having one is the proof.
public struct PreparedMedia: Sendable, Equatable {
    /// The file. Its extension is the one of its real format, as Buffer goes by that, and its name says nothing else.
    public let url: URL
    /// What it turned out to be, whatever its name said.
    public let kind: CaptureMedia.Kind
    public let byteCount: Int

    /// Keep this private: anything else that could call it could skip the checks.
    private init(url: URL, kind: CaptureMedia.Kind, byteCount: Int) {
        self.url = url
        self.kind = kind
        self.byteCount = byteCount
    }

    /// Reads the file at `url` back, and throws a `MediaPreparationError` unless it's safe to upload.
    static func checked(
        _ url: URL,
        kind: CaptureMedia.Kind,
        limits: MediaSizeLimits
    ) async throws -> PreparedMedia {
        guard let byteCount = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, byteCount > 0 else {
            throw MediaPreparationError.failed(.unreadableMedia)
        }
        guard byteCount <= limits.limit(for: kind) else {
            throw MediaPreparationError.failed(kind == .video ? .videoTooLong : .mediaTooLarge)
        }
        let hasNoLocation =
            switch kind {
            case .picture, .gif:
                LocationCheck.passes(pictureAt: url)
            case .video:
                await LocationCheck.passes(videoAt: url)
            }
        guard hasNoLocation else {
            throw MediaPreparationError.failed(.locationNotRemoved)
        }
        return PreparedMedia(url: url, kind: kind, byteCount: byteCount)
    }
}

/// A `MediaPreparer` that touches no files, for tests, previews and the mocked app: it hands back the file it was
/// given, unchecked, or throws `error`. Never upload for real what it returns.
public actor MockMediaPreparer: MediaPreparer {
    /// What's prepared and not discarded yet.
    public private(set) var prepared: [URL] = []
    private var error: MediaPreparationError?

    public init(error: MediaPreparationError? = nil) {
        self.error = error
    }

    /// From now on, every file throws `error`, or none does if it's `nil`.
    public func fail(with error: MediaPreparationError?) {
        self.error = error
    }

    public func prepare(_ file: URL) throws -> PreparedMedia {
        if let error {
            throw error
        }
        guard let kind = CaptureMedia.Kind(fileExtension: file.pathExtension) else {
            throw MediaPreparationError.failed(.unreadableMedia)
        }
        prepared.append(file)
        return PreparedMedia(mockAt: file, kind: kind)
    }

    public func discard(_ media: PreparedMedia) {
        prepared.removeAll { $0 == media.url }
    }

    public func discardAll() {
        prepared = []
    }
}

extension PreparedMedia {
    fileprivate init(mockAt url: URL, kind: CaptureMedia.Kind) {
        self.init(url: url, kind: kind, byteCount: 1)
    }
}
