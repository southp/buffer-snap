import AVFoundation
import Foundation
import ImageIO
import OSLog
import UniformTypeIdentifiers

/// The `MediaPreparer` for real files. `docs/decisions/160-always-remove-location.md` says why each format goes the way
/// it does.
///
/// Each copy gets a folder of its own in the app's Application Support: iOS may empty Caches while the app isn't
/// running, and an upload may still be reading a copy then (`docs/decisions/161-uploads-apart-from-the-queue.md`). They
/// stay out of backups, as they can always be made again. Files are read from disk as the copy is written. Only a
/// picture that's encoded again has its pixels in memory.
public struct FileMediaPreparer: MediaPreparer {
    /// The folder the copies are in. Nothing else goes in it, as `discardAll()` deletes it.
    public let directory: URL
    private let limits: MediaSizeLimits
    private let videoExporter: any VideoExporter

    public init(
        directory: URL = .applicationSupportDirectory.appending(path: "PreparedMedia", directoryHint: .isDirectory),
        limits: MediaSizeLimits = .buffer,
        videoExporter: any VideoExporter = AVVideoExporter()
    ) {
        self.directory = directory
        self.limits = limits
        self.videoExporter = videoExporter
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
            var parent = directory
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try parent.setResourceValues(values)
            let media = try await prepare(file, in: folder)
            // Whatever wrote it: iOS reads it by itself, for as long as the upload takes, on a locked phone too.
            try FileManager.default.setAttributes(
                [.protectionKey: FileMediaStore.protection],
                ofItemAtPath: media.url.path(percentEncoded: false)
            )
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
            return try await prepareVideo(file, byteCount: byteCount, in: folder)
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

// MARK: - Videos

extension FileMediaPreparer {
    /// A way to compress a video, and the bits per second it needs to still look good.
    private struct Compression {
        let preset: String
        let minimumBitRate: Double
    }

    /// From the best. The first barely goes below its own rate, and the others take any.
    private static let compressions = [
        Compression(preset: AVAssetExportPresetHEVC1920x1080, minimumBitRate: 9_000_000),
        Compression(preset: AVAssetExportPreset1280x720, minimumBitRate: 2_000_000),
        Compression(preset: AVAssetExportPreset960x540, minimumBitRate: 1_000_000),
    ]

    private func prepareVideo(_ file: URL, byteCount: Int, in folder: URL) async throws -> PreparedMedia {
        let asset = AVURLAsset(url: file)
        guard
            let tracks = try? await asset.loadTracks(withMediaType: .video), !tracks.isEmpty,
            let duration = try? await asset.load(.duration).seconds, duration.isFinite, duration > 0
        else {
            throw MediaPreparationError.failed(.unreadableMedia)
        }
        let isMP4 = ["mp4", "m4v"].contains(file.pathExtension.lowercased())
        let url = { Self.file(in: folder, withExtension: isMP4 ? "mp4" : "mov") }
        let exports = byteCount <= limits.video ? [.passthrough] : compressions(forSeconds: duration)
        guard !exports.isEmpty else {
            throw MediaPreparationError.failed(.videoTooLong)
        }
        return try await firstSafe(of: exports) { export in
            let url = url()
            do {
                try await videoExporter.export(file, to: url, as: export)
            } catch {
                throw Self.reported(error)
            }
            // Aiming for a size must never cut the end off.
            let length = try? await AVURLAsset(url: url).load(.duration).seconds
            guard let length, length > duration - 1 else {
                throw MediaPreparationError.failed(export == .passthrough ? .unreadableMedia : .videoTooLong)
            }
            return try await PreparedMedia.checked(url, kind: .video, limits: limits)
        }
    }

    private func compressions(forSeconds duration: Double) -> [VideoExport] {
        // Room for the exporter to go a little over.
        let target = Double(limits.video) * 0.95
        return Self.compressions
            .filter { target * 8 / duration >= $0.minimumBitRate }
            .map { VideoExport(preset: $0.preset, targetByteCount: Int(target)) }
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
