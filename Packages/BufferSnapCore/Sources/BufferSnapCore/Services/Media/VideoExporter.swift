import AVFoundation
import Foundation

/// One way to write a video again.
public struct VideoExport: Sendable, Equatable {
    /// The same frames and sound, not encoded again.
    public static let passthrough = VideoExport(preset: AVAssetExportPresetPassthrough)

    /// An `AVAssetExportSession` preset.
    public let preset: String
    /// The size in bytes to aim for by encoding at a lower quality. It's close, not exact.
    public let targetByteCount: Int?

    public init(preset: String, targetByteCount: Int? = nil) {
        self.preset = preset
        self.targetByteCount = targetByteCount
    }
}

/// Writes videos again. A protocol, so a test can stand in for iOS stopping it, or for an export that keeps the
/// location.
public protocol VideoExporter: Sendable {
    /// Writes the frames and sound of the video at `source` to `destination`, and nothing else of it.
    func export(_ source: URL, to destination: URL, as export: VideoExport) async throws
}

/// A `VideoExporter` on `AVAssetExportSession`.
public struct AVVideoExporter: VideoExporter {
    public init() {}

    public func export(_ source: URL, to destination: URL, as export: VideoExport) async throws {
        let footage = try await Self.footage(of: AVURLAsset(url: source))
        guard let session = AVAssetExportSession(asset: footage, presetName: export.preset) else {
            throw AVError(.exportFailed)
        }
        session.metadata = []
        session.metadataItemFilter = .forSharing()
        session.shouldOptimizeForNetworkUse = true
        if let targetByteCount = export.targetByteCount {
            session.fileLengthLimit = Int64(targetByteCount)
        }
        let type: AVFileType = destination.pathExtension == "mp4" ? .mp4 : .mov
        try await session.export(to: destination, as: type)
    }

    /// Only the tracks to see and hear. `.forSharing()` would filter the video's own metadata, but an iPhone also
    /// writes tracks of timed metadata, and other cameras put a location in subtitles.
    private static func footage(of asset: AVURLAsset) async throws -> AVComposition {
        let footage = AVMutableComposition()
        for track in try await asset.load(.tracks) where track.mediaType == .video || track.mediaType == .audio {
            guard
                let copy = footage.addMutableTrack(
                    withMediaType: track.mediaType, preferredTrackID: kCMPersistentTrackID_Invalid)
            else {
                throw AVError(.exportFailed)
            }
            let (timeRange, transform, isEnabled) = try await track.load(
                .timeRange, .preferredTransform, .isEnabled)
            try copy.insertTimeRange(timeRange, of: track, at: timeRange.start)
            copy.preferredTransform = transform
            // An iPhone records spatial sound as a second track that's off. With both on, they'd play over each other.
            copy.isEnabled = isEnabled
        }
        return footage
    }
}
