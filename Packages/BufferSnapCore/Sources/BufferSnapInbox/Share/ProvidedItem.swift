import Foundation
import OSLog
import UniformTypeIdentifiers

/// A picture or video from another app's share sheet.
public struct ProvidedItem: SharedItem {
    private let provider: NSItemProvider
    private let types: SharedTypes
    private let encodeImage: SharedFile.ImageEncoder

    /// `nil` if `provider` has neither a picture nor a video.
    public init?(_ provider: NSItemProvider, encodeImage: @escaping SharedFile.ImageEncoder) {
        guard let types = SharedTypes(provider.registeredTypeIdentifiers) else {
            return nil
        }
        self.provider = provider
        self.types = types
        self.encodeImage = encodeImage
    }

    public func save(to writer: any MediaInboxWriter) async throws -> InboxFile {
        var problem: ShareProblem?
        // As a file in each format, and only then as whatever it is, which can be a picture in memory.
        for load in [saveFile, saveObject] {
            for type in types.types {
                do {
                    return try await load(SharedFile(type: type, encodeImage: encodeImage, writer: writer))
                } catch let error as ShareProblem where error != .iPhoneFull {
                    // The first one says the most: it's about the best format.
                    problem = problem ?? error
                }
            }
        }
        throw problem ?? .unreadable
    }

    private func saveFile(_ file: SharedFile) async throws -> InboxFile {
        try await PendingLoad.run { finish in
            // The file is deleted as soon as this callback returns, so it has to be copied in here.
            provider.loadFileRepresentation(forTypeIdentifier: file.type.identifier) { url, error in
                finish {
                    guard let url else {
                        throw Self.problem(error)
                    }
                    return try file.add(url)
                }
            }
        }
    }

    /// For an app that shares a link to a file, or a picture that was never in a file, such as a screenshot that's
    /// shared while it's being edited.
    private func saveObject(_ file: SharedFile) async throws -> InboxFile {
        try await PendingLoad.run { finish in
            provider.loadItem(forTypeIdentifier: file.type.identifier, options: nil) { object, error in
                finish {
                    guard let object else {
                        throw Self.problem(error)
                    }
                    return try file.add(object)
                }
            }
            return nil
        }
    }

    private nonisolated static func problem(_ error: (any Error)?) -> ShareProblem {
        guard let error else {
            return .notAvailable
        }
        Logger.share(error, "An app didn't hand over what it shared")
        return ShareProblem(error, otherwise: .notAvailable)
    }
}
