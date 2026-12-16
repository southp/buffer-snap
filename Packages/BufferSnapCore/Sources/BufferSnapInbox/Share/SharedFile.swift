import Foundation
import ImageIO
import OSLog
import UniformTypeIdentifiers

/// Puts what an app hands over in the inbox, as a file whose name says what it is.
///
/// It's copied from file to file wherever that's possible. A picture's file is only opened to see what format it is,
/// never decoded, as an extension gets little memory. Every error is a `ShareProblem`.
public struct SharedFile: Sendable {
    /// Turns a picture that exists only in memory, a `UIImage`, into the data of a file. `nil` if it isn't one.
    public typealias ImageEncoder = @Sendable (Any) -> Data?

    /// What it was offered as.
    let type: UTType
    let encodeImage: ImageEncoder
    let writer: any MediaInboxWriter

    private var isVideo: Bool {
        type.conforms(to: .movie)
    }

    /// Copies the file at `url`.
    func add(_ url: URL) throws -> InboxFile {
        try reportingProblems {
            guard try url.resourceValues(forKeys: [.fileSizeKey]).fileSize != 0 else {
                throw ShareProblem.unreadable
            }
            // A video goes by its name. A picture's can be missing or wrong, and what's in the file can't.
            let type = isVideo ? type : try pictureType(CGImageSourceCreateWithURL(url as CFURL, nil))
            if MediaKind(fileExtension: url.pathExtension) == MediaKind(type) {
                return try writer.add(copying: url)
            }
            // The inbox goes by the name too, so give it one that's right. It's a clone, so it takes no space.
            let renamed = FileManager.default.temporaryDirectory.appending(
                path: "\(UUID().uuidString).\(type.preferredFilenameExtension ?? (isVideo ? "mov" : ""))")
            defer { try? FileManager.default.removeItem(at: renamed) }
            try FileManager.default.copyItem(at: url, to: renamed)
            return try writer.add(copying: renamed)
        }
    }

    /// Adds whatever `object` is: a link to a file, a picture's data, or a picture in memory.
    func add(_ object: Any) throws -> InboxFile {
        if let url = object as? URL {
            return try add(linked: url)
        }
        guard !isVideo, let picture = object as? Data ?? encodeImage(object) else {
            throw ShareProblem.unreadable
        }
        return try reportingProblems {
            let type = try pictureType(CGImageSourceCreateWithData(picture as CFData, nil))
            return try writer.add(picture, fileExtension: type.preferredFilenameExtension ?? "")
        }
    }

    private func add(linked url: URL) throws -> InboxFile {
        guard url.isFileURL else {
            // Never download what's shared: nobody is to learn from us what that is.
            throw ShareProblem.unreadable
        }
        let isScoped = url.startAccessingSecurityScopedResource()
        defer {
            if isScoped {
                url.stopAccessingSecurityScopedResource()
            }
        }
        return try add(url)
    }

    private func pictureType(_ source: CGImageSource?) throws -> UTType {
        guard
            let source, let identifier = CGImageSourceGetType(source) as String?,
            let type = UTType(identifier), type.conforms(to: .image)
        else {
            throw ShareProblem.unreadable
        }
        return type
    }

    private func reportingProblems(_ add: () throws -> InboxFile) throws -> InboxFile {
        do {
            return try add()
        } catch {
            Logger.share(error, "Can't save what was shared")
            throw ShareProblem(error, otherwise: .other)
        }
    }
}

extension Logger {
    /// Only the error's domain and code, as anything else can hold a file's name.
    static func share(_ error: any Error, _ what: String) {
        let error = error as NSError
        media.error("\(what, privacy: .public): \(error.domain, privacy: .public) \(error.code, privacy: .public)")
    }
}
