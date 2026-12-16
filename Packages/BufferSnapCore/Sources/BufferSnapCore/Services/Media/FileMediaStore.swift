import AVFoundation
import Foundation
import OSLog

/// A `MediaStore` in one folder of the app's own Application Support, never the App Group, as only the app reads it:
/// `docs/decisions/159-media-files.md`.
///
/// The files are readable after the first unlock, so a background refresh can send them on a locked phone. The folder
/// stays in backups, unlike the account's picture: the captures file is backed up, and an unsent picture exists nowhere
/// else.
public actor FileMediaStore: MediaStore {
    /// What every file here can be read with: after the first unlock, until the iPhone restarts.
    public static let protection = FileProtectionType.completeUntilFirstUserAuthentication

    /// The folder the files are in. Nothing else goes in it, as the clean-up deletes whatever no capture names.
    public nonisolated let directory: URL

    /// Added by this process, with no saved capture yet. After a relaunch nothing is, so the clean-up then takes the
    /// files of a capture that never got saved.
    private var unclaimed: Set<String> = []

    public init(
        directory: URL = .applicationSupportDirectory.appending(path: "CaptureMedia", directoryHint: .isDirectory)
    ) {
        self.directory = directory
    }

    public func add(copying url: URL) async throws -> CaptureMedia {
        let fileExtension = url.pathExtension.lowercased()
        guard let kind = CaptureMedia.Kind(fileExtension: fileExtension) else {
            throw MediaStoreError.unsupportedType
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let fileName = "\(UUID().uuidString).\(fileExtension)"
        let file = path(of: fileName)
        // Before the copy, so a clean-up that runs meanwhile leaves both files alone.
        let names = CaptureMedia(fileName: fileName, kind: kind, byteCount: 0).fileNames
        unclaimed.formUnion(names)
        do {
            // On the same volume this is a clone, so it takes no time and no space, even for a long video.
            try FileManager.default.copyItem(at: url, to: file)
            try FileManager.default.setAttributes(
                [.protectionKey: Self.protection],
                ofItemAtPath: file.path(percentEncoded: false)
            )
            let byteCount = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            let media = CaptureMedia(
                fileName: fileName,
                kind: kind,
                byteCount: byteCount,
                duration: kind == .video ? await Self.duration(ofVideoAt: file) : nil
            )
            await saveThumbnail(for: media, at: file)
            return media
        } catch {
            unclaimed.subtract(names)
            try? FileManager.default.removeItem(at: file)
            throw error
        }
    }

    public func claim(_ media: [CaptureMedia]) {
        unclaimed.subtract(media.flatMap(\.fileNames))
    }

    public func fileURL(for media: CaptureMedia) -> URL? {
        let file = path(of: media.fileName)
        return FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) ? file : nil
    }

    public func thumbnail(for media: CaptureMedia) -> Data? {
        try? Data(contentsOf: path(of: media.thumbnailFileName))
    }

    public func claimedFileNames() throws -> Set<String> {
        do {
            let names = try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))
            return Set(names).subtracting(unclaimed)
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
    }

    public func remove(_ fileNames: Set<String>) throws {
        for name in fileNames {
            do {
                try FileManager.default.removeItem(at: path(of: name))
            } catch CocoaError.fileNoSuchFile {
                continue
            }
        }
    }

    private func path(of fileName: String) -> URL {
        directory.appending(path: fileName, directoryHint: .notDirectory)
    }

    /// Without a thumbnail there's only less to show, so failing to make one isn't a reason to turn the file down.
    private func saveThumbnail(for media: CaptureMedia, at file: URL) async {
        guard let thumbnail = await MediaThumbnail.data(for: file, kind: media.kind) else {
            Logger.media.notice("No thumbnail for a \(media.kind.rawValue, privacy: .public)")
            return
        }
        do {
            try thumbnail.write(
                to: path(of: media.thumbnailFileName),
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } catch {
            Logger.media.error("Can't save a thumbnail: \(String(describing: type(of: error)), privacy: .public)")
        }
    }

    private static func duration(ofVideoAt url: URL) async -> TimeInterval? {
        guard let seconds = try? await AVURLAsset(url: url).load(.duration).seconds, seconds.isFinite else {
            return nil
        }
        return seconds
    }
}
