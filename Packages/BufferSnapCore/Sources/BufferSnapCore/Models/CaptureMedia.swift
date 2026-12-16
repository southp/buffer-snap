import Foundation
import UniformTypeIdentifiers

/// One picture, GIF or video that belongs to a capture. The file itself is in the `MediaStore`, under `fileName`.
public struct CaptureMedia: Identifiable, Codable, Sendable, Equatable {
    /// What the file is. Buffer takes a GIF as a type of its own, so it isn't a picture here either.
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case picture
        case gif
        case video

        /// What a file with `fileExtension` is, or `nil` if it's none of these.
        public init?(fileExtension: String) {
            guard let type = UTType(filenameExtension: fileExtension) else {
                return nil
            }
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

    /// The file's name in the `MediaStore`, unique there. Never log it.
    public let fileName: String
    public let kind: Kind
    /// The file's size in bytes, as it was saved.
    public let byteCount: Int
    /// How many seconds a video lasts. `nil` for anything else, and for a video that wouldn't say.
    public let duration: TimeInterval?
    /// The upload that's under way, or that was when the app ended. An answer to any other one isn't for this file any
    /// more: `docs/decisions/161-upload-ids.md`. Only a pending capture has one, like the next two.
    public var uploadID: UUID?
    /// What the file turned out to be once it was prepared, which is what Buffer has to be told.
    public var uploadedKind: Kind?
    /// What Buffer calls the file once it's uploaded, or `nil` before that. It only works in the account that uploaded
    /// it. Never log it.
    public var assetID: String?

    public var id: String {
        fileName
    }

    /// The name of the small picture that stands in for the file, next to it in the `MediaStore`.
    public var thumbnailFileName: String {
        "\(fileName).thumbnail"
    }

    public init(
        fileName: String,
        kind: Kind,
        byteCount: Int,
        duration: TimeInterval? = nil,
        uploadID: UUID? = nil,
        uploadedKind: Kind? = nil,
        assetID: String? = nil
    ) {
        self.fileName = fileName
        self.kind = kind
        self.byteCount = byteCount
        self.duration = duration
        self.uploadID = uploadID
        self.uploadedKind = uploadedKind
        self.assetID = assetID
    }
}
