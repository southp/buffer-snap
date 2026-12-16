import Foundation

/// One file to send to Buffer, as its own request.
public struct UploadRequest: Sendable, Equatable {
    /// Also in the captures file, so whoever asks later can tell which answer is for which file.
    public let id: UUID
    /// Everything but the body. It holds a token, so never log it.
    public let request: URLRequest
    /// The body. It's sent from disk, never read into memory.
    public let file: URL

    public init(id: UUID, request: URLRequest, file: URL) {
        self.id = id
        self.request = request
        self.file = file
    }
}

/// What Buffer answered to an upload, whatever its status.
public struct UploadResponse: Codable, Sendable, Equatable {
    public let status: Int
    /// The names are in lowercase, as HTTP doesn't care and a dictionary does.
    public let headers: [String: String]
    /// It holds an asset ID and links to the file, so never log it.
    public let body: Data

    public init(status: Int, headers: [String: String] = [:], body: Data = Data()) {
        self.status = status
        self.headers = Dictionary(headers.map { ($0.key.lowercased(), $0.value) }) { first, _ in first }
        self.body = body
    }

    /// The header called `name`, however it's written.
    public func header(_ name: String) -> String? {
        headers[name.lowercased()]
    }
}

public enum UploadTransportError: Error, Equatable, Sendable {
    /// The transport knows no upload with this ID, or it was discarded.
    case unknownUpload
}

/// Moves the bytes of a file to Buffer, and nothing else: what to send, when, and what an answer means are the
/// uploader's to decide.
///
/// An upload may outlive the app. Such a transport says so after a relaunch: `knownUploads()` then has the ones that
/// are still going or that finished meanwhile, and `response(to:)` gives their answers. One whose uploads end with the
/// app knows none, and the uploader starts those files over.
public protocol UploadTransport: Sendable {
    /// Starts sending, and returns once that's under way, without waiting for the answer.
    func start(_ upload: UploadRequest) async throws
    /// Every upload that was started and not discarded, by this run of the app or an earlier one.
    func knownUploads() async -> Set<UUID>
    /// Buffer's answer, waiting for it if need be. It stays available until `discard(_:)`, so it can be asked for again
    /// if it couldn't be saved. Throws if no answer came, or if the upload isn't known or gets discarded meanwhile.
    func response(to id: UUID) async throws -> UploadResponse
    /// Forgets an upload and its answer, and stops it if it's still going. Does nothing if it isn't known.
    func discard(_ id: UUID) async
    /// Returns once the answers that came while the app was away are known, for when iOS starts the app to hear them.
    /// Until this returns, iOS mustn't be told that the app is done.
    func collectAnswers() async
}
