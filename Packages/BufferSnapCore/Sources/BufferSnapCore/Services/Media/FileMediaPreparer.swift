import AVFoundation
import Foundation
import ImageIO
import OSLog
import UniformTypeIdentifiers

/// The `MediaPreparer` for real files, so far without videos.
///
/// `docs/decisions/160-always-remove-location.md` says why each format goes the way
/// it does.
///
/// Each copy gets a folder of its own in Caches, as it can always be made again. Files are read from disk as the copy
/// is written. Only a picture that's encoded again has its pixels in memory.
public struct FileMediaPreparer: MediaPreparer {
    private let directory: URL
    private let limits: MediaSizeLimits

    public init(
        directory: URL = .cachesDirectory.appending(path: "PreparedMedia", directoryHint: .isDirectory),
        limits: MediaSizeLimits = .buffer
    ) {
        self.directory = directory
        self.limits = limits
    }

    public func prepare(_ file: URL) async throws -> PreparedMedia {
        let folder = directory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        do {
            // Readable after the first unlock, like the originals, so a background refresh can send on a locked phone.
            try FileManager.default.createDirectory(
                at: folder,
                withIntermediateDirectories: true,
                attributes: [.protectionKey: FileMediaStore.protection]
            )
            let media = try await prepare(file, in: folder)
            try Task.checkCancellation()
            return media
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw Self.reported(error)
        }
    }

    public func discard(_ media: PreparedMedia) {
        try? FileManager.default.removeItem(at: media.url.deletingLastPathComponent())
    }

    public func discardAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    private func prepare(_ file: URL, in folder: URL) async throws -> PreparedMedia {
        guard let byteCount = try? file.resourceValues(forKeys: [.fileSizeKey]).fileSize else {
            throw MediaPreparationError.failed(.unreadableMedia)
        }
        guard let picture = PictureWriter(file) else {
            throw MediaPreparationError.failed(.unreadableMedia)
        }
        if picture.type.conforms(to: .gif) {
            return try await prepareGIF(file, in: folder)
        }
        let copies = picture.copies(fits: byteCount <= limits.picture)
        return try await firstSafe(of: copies) { copy in
            let url = Self.file(in: folder, withExtension: picture.fileExtension(of: copy))
            guard try picture.write(copy, from: file, to: url) else {
                throw MediaPreparationError.failed(.unreadableMedia)
            }
            return try await PreparedMedia.checked(url, kind: .picture, limits: limits)
        }
    }

    private func prepareGIF(_ file: URL, in folder: URL) async throws -> PreparedMedia {
        let url = Self.file(in: folder, withExtension: "gif")
        guard try GIFMetadata.remove(from: file, to: url) else {
            throw MediaPreparationError.failed(.unreadableMedia)
        }
        return try await PreparedMedia.checked(url, kind: .gif, limits: limits)
    }

    /// The first copy that passes every check. If none does, throws what was wrong with the last one.
    private func firstSafe<Copy>(
        of copies: [Copy],
        prepare: (Copy) async throws -> PreparedMedia
    ) async throws -> PreparedMedia {
        var failure = MediaPreparationError.failed(.unreadableMedia)
        for copy in copies {
            try Task.checkCancellation()
            do {
                return try await prepare(copy)
            } catch let error as MediaPreparationError where error != .interrupted {
                failure = error
            }
        }
        throw failure
    }

    private static func file(in folder: URL, withExtension fileExtension: String?) -> URL {
        let url = folder.appending(path: "media.\(fileExtension ?? "")", directoryHint: .notDirectory)
        // What an earlier try left.
        try? FileManager.default.removeItem(at: url)
        return url
    }
}

// MARK: - Errors

extension FileMediaPreparer {
    /// What iOS does to an export when the app leaves the screen, or when something else needs the encoder.
    private static let interruptions: Set<Int> = [
        // `operationInterrupted` and `mediaServicesWereReset`, which only iOS has names for.
        -11847, -11819,
        AVError.encoderTemporarilyUnavailable.rawValue, AVError.decoderTemporarilyUnavailable.rawValue,
        AVError.operationCancelled.rawValue, AVError.outOfMemory.rawValue, AVError.diskFull.rawValue,
    ]

    /// `error` as `prepare(_:)` throws it.
    private static func reported(_ error: any Error) -> any Error {
        if Task.isCancelled || error is CancellationError {
            return CancellationError()
        }
        if let error = error as? MediaPreparationError {
            return error
        }
        let causes = [error as NSError] + (error as NSError).underlyingErrors.map { $0 as NSError }
        let isInterruption = causes.contains { cause in
            cause.domain == AVFoundationErrorDomain && interruptions.contains(cause.code)
                || cause.domain == NSCocoaErrorDomain && cause.code == CocoaError.fileWriteOutOfSpace.rawValue
        }
        Logger.media.error(
            "Can't prepare a file: \(causes[0].domain, privacy: .public) \(causes[0].code, privacy: .public)")
        return isInterruption ? MediaPreparationError.interrupted : .failed(.unreadableMedia)
    }
}
