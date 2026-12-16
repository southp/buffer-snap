import Foundation

/// Uploads the files of closed batches, apart from `SubmissionQueue`, so that a long video never holds up a note:
/// `docs/decisions/161-uploads-apart-from-the-queue.md`.
///
/// The queue says which batches are due, and what's in them is always read from the store. Asset IDs go back there too,
/// so a relaunch uploads only what's missing.
public protocol MediaUploader: Sendable {
    /// Whether handing over `batchIDs` would change anything now. It costs a token and a request to Buffer, so the
    /// queue asks first.
    func canStart(_ batchIDs: [Capture.BatchID]) async -> Bool
    /// Uploads what these batches still miss to the organization, and returns without waiting for it. Asking again for
    /// a batch that's under way is fine, and ends any back-off, but not a wait that Buffer asked for.
    func upload(_ batchIDs: [Capture.BatchID], organizationID: String) async
    /// What's stored has changed, or may have: stops uploads that nothing needs any more, and deletes left-over copies.
    func recheck() async
    /// Stops everything, because the captures are held for a sign-in. Forgetting their asset IDs is the store's part.
    func cancelAll() async
    /// Someone signed in or out: stops everything, and forgets what's known of the account before, such as
    /// `needsNewSignIn`.
    func sessionChanged() async
    /// Returns once nothing is being prepared or uploaded, even if some files wait to be tried again, or when the
    /// caller is cancelled.
    func waitUntilIdle() async

    /// How far each batch is that's being uploaded right now. One that's waiting for anything isn't in it.
    var progress: [Capture.BatchID: UploadProgress] { get async }
    /// Whether Buffer said that this sign-in can't upload. Nothing is uploaded until `sessionChanged()`.
    var needsNewSignIn: Bool { get async }
    /// What's happening, from now until the stream's consumer goes away.
    func events() -> AsyncStream<MediaUploadEvent>
}

public enum MediaUploadEvent: Sendable, Equatable {
    /// `progress` changed.
    case progressChanged
    /// Every file of a batch is in, so its idea can go.
    case batchReady
    /// A file can't be sent, so its batch failed.
    case batchFailed
    /// `needsNewSignIn` changed.
    case signInNeedChanged
    /// Buffer ended the session.
    case sessionLost
}

/// How many of a batch's files Buffer has, as in "Sending 2 of 5".
public struct UploadProgress: Sendable, Equatable {
    public let done: Int
    public let total: Int

    public init(done: Int, total: Int) {
        self.done = done
        self.total = total
    }

    public init(of batch: CaptureBatch) {
        let total = batch.media.count
        self.init(done: total - batch.mediaToUpload.count, total: total)
    }
}

/// A `MediaUploader` that uploads nothing, and keeps what it was asked for, for tests that don't care about media.
public actor MockMediaUploader: MediaUploader {
    /// Every batch it was handed, in order.
    public private(set) var requested: [Capture.BatchID] = []
    public private(set) var progress: [Capture.BatchID: UploadProgress] = [:]
    public private(set) var needsNewSignIn = false
    private let subscribers = EventSubscribers<MediaUploadEvent>()

    public init() {}

    public func canStart(_ batchIDs: [Capture.BatchID]) -> Bool {
        !batchIDs.allSatisfy(requested.contains)
    }

    public func upload(_ batchIDs: [Capture.BatchID], organizationID: String) {
        requested += batchIDs
    }

    public func recheck() {}

    public func cancelAll() {
        requested = []
    }

    public func sessionChanged() {
        requested = []
    }

    public func waitUntilIdle() {}

    public nonisolated func events() -> AsyncStream<MediaUploadEvent> {
        subscribers.subscribe()
    }
}
