import Foundation
import UniformTypeIdentifiers

/// What a file is. Buffer takes a GIF as a type of its own, so it isn't a picture here either.
public enum MediaKind: String, Codable, Sendable, CaseIterable {
    case picture
    case gif
    case video

    /// What a file with `fileExtension` is, or `nil` if it's none of these.
    public init?(fileExtension: String) {
        guard let type = UTType(filenameExtension: fileExtension) else {
            return nil
        }
        self.init(type)
    }

    /// What a file of `type` is, or `nil` if it's none of these.
    public init?(_ type: UTType) {
        if type.conforms(to: .gif) {
            self = .gif
        } else if type.conforms(to: .image) {
            self = .picture
        } else if type.conforms(to: .movie) {
            self = .video
        } else {
            return nil
        }
    }
}

/// Why a file couldn't be added. Never holds its name or path, so it's safe to log.
public enum MediaStoreError: Error, Equatable, Sendable {
    /// Neither a picture nor a video, going by the file's extension.
    case unsupportedType
}

public enum MediaFiles {
    /// What every picture and video can be read with, wherever it's kept: after the first unlock, until the iPhone
    /// restarts. A background refresh sends them on a locked phone.
    public static let protection = FileProtectionType.completeUntilFirstUserAuthentication
}
