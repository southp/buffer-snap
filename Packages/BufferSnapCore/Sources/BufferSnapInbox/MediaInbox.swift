import Foundation

/// Where pictures and videos wait until the app makes captures of them: `docs/decisions/171-media-inbox.md`.
///
/// The share extension and the camera write here, one entry per share or session, and never touch the captures. Only
/// the app takes entries out, through `MediaIntake`.
public protocol MediaInbox: Sendable {
    /// Starts an entry with nothing in it. It's safe as soon as this returns, and so is each file once it's added.
    func start(from source: MediaSource, at date: Date) async throws -> any MediaInboxWriter
    /// Closes every entry that's ready, so nothing can be added to it any more, and returns them, oldest first. They
    /// come back each time until they're removed, always with the same files.
    ///
    /// An entry is ready once it's complete. One that never was is ready when nobody can be working on it any more: a
    /// camera session from an earlier launch, or a share that started an hour ago.
    func closeReady(at now: Date) async throws -> [InboxEntry]
    /// Deletes the closed entry with `id` and its files. Does nothing if there is none.
    func remove(_ id: InboxEntry.ID) async throws
}

/// Adds to one entry in the inbox, from a share or a camera session.
///
/// It isn't `async`, because a share extension only has a file until the callback it was given it in returns. Every
/// error means that this file, or the completion, wasn't saved. Never log one: it can hold a file's name.
public protocol MediaInboxWriter: Sendable {
    /// Copies the file at `url` in, after the ones already there. It's never read into memory. Throws
    /// `MediaStoreError.unsupportedType` if it's neither a picture nor a video.
    @discardableResult
    func add(copying url: URL) throws -> InboxFile
    /// Writes `data` in as a file with `fileExtension`, after the ones already there: the camera has no file to copy.
    @discardableResult
    func add(_ data: Data, fileExtension: String) throws -> InboxFile
    /// Deletes a file that was added. Does nothing if it's gone.
    func remove(_ file: InboxFile) throws
    /// Everything is there, so the app can take it in, and nothing can be added or removed from here on. With no files
    /// in it, no capture comes of it. If it throws, it can be called again, and if that never works, the app still
    /// takes in what's there later.
    func complete(at date: Date) throws
}

/// Where a capture's pictures and videos came from.
public enum MediaSource: String, Codable, Sendable, CaseIterable {
    case share
    case camera
}

/// One picture or video in the inbox.
public struct InboxFile: Identifiable, Sendable, Equatable {
    /// Its name in its entry.
    public let id: String
    public let url: URL

    public init(id: String, url: URL) {
        self.id = id
        self.url = url
    }
}

/// One share or camera session that nothing can be added to any more.
public struct InboxEntry: Identifiable, Sendable, Equatable {
    public let id: UUID
    public let source: MediaSource
    /// When it was completed, or when it started if it never was.
    public let capturedAt: Date
    /// Every whole file, in the order they were added.
    public let files: [InboxFile]

    public init(id: UUID, source: MediaSource, capturedAt: Date, files: [InboxFile]) {
        self.id = id
        self.source = source
        self.capturedAt = capturedAt
        self.files = files
    }
}

public enum MediaInboxError: Error, Equatable, Sendable {
    /// The entry is complete, or the app has closed it.
    case closed
}

/// What every inbox keeps about an entry, next to its files.
struct InboxEntryInfo: Codable, Sendable {
    /// How long a share that never completed is left alone, in case the extension is still at it.
    static let longestShare: TimeInterval = 60 * 60

    let id: UUID
    let source: MediaSource
    let startedAt: Date
    var completedAt: Date?

    /// `isOurs` says whether this process started it, so that a camera session that's still running is left alone.
    func isReady(at now: Date, isOurs: Bool) -> Bool {
        if completedAt != nil {
            return true
        }
        guard !isOurs else {
            return false
        }
        return switch source {
        case .camera:
            true
        case .share:
            // Also a start in the future: the iPhone's clock was set back, and waiting for it could take forever.
            abs(now.timeIntervalSince(startedAt)) >= Self.longestShare
        }
    }

    func entry(files: [InboxFile]) -> InboxEntry {
        InboxEntry(id: id, source: source, capturedAt: completedAt ?? startedAt, files: files)
    }
}
