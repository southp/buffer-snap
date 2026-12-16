import Foundation

/// One thing the user captured, waiting to be sent to Buffer: a note, or the pictures and videos of one camera session
/// or one share.
public struct Capture: Identifiable, Codable, Sendable, Equatable {
    /// What was captured.
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case text
        /// Pictures, videos or both: `media` says which.
        case photo
    }

    /// Where the capture is on its way to Buffer.
    public enum Status: String, Codable, Sendable, CaseIterable {
        case pending
        case submitted
        case failed
    }

    /// Why a capture shows as failed, so the list can say what would help.
    public enum Failure: String, Codable, Sendable, CaseIterable {
        /// Buffer refused the idea, and asking again the same way won't change that.
        case refused
        /// Buffer kept failing with errors that may pass, `SubmissionQueue.maxServerFailures` times, for the idea or
        /// for one of its files.
        case serverTrouble
        /// Held back when a sign-in started, as it may belong to someone else:
        /// `docs/decisions/44-hold-captures-at-sign-in.md`.
        case heldAtSignIn
        /// A picture or a video that can't be read, or isn't one.
        case unreadableMedia
        /// Its location couldn't be removed, so it's never sent: `docs/decisions/160-always-remove-location.md`.
        case locationNotRemoved
        /// A GIF over Buffer's limit. Pictures are made to fit.
        case mediaTooLarge
        /// A video that's over the limit, even compressed: `docs/decisions/160-hundred-megabytes-per-video.md`.
        case videoTooLong
        /// Buffer wouldn't take one of the files: its format, its size, or that it can't read it.
        case refusedMedia
    }

    /// Which batch of captures became, or will become, one idea.
    public typealias BatchID = UUID

    public let id: UUID
    public var kind: Kind
    public var createdAt: Date
    public var status: Status
    /// The note's body for `.text`, or an optional caption for `.photo`.
    public var text: String?
    /// The batch this capture was closed into. `nil` means it isn't closed yet, as it's still open to others joining,
    /// or it was made before batches existed: `docs/decisions/45-batch-membership.md`.
    public var batchID: BatchID?
    /// The pictures and videos, in the order they were made or shared. `nil` if there are none, so a file from before
    /// 1.2 reads as it is, and a note writes no key.
    public var media: [CaptureMedia]?
    /// Why it failed, while `status` is `.failed`. `nil` for any other status, and for a capture that failed before
    /// the reason was kept.
    public var failure: Failure?

    public init(
        id: UUID = UUID(),
        kind: Kind,
        createdAt: Date = .now,
        status: Status = .pending,
        text: String? = nil,
        batchID: BatchID? = nil,
        media: [CaptureMedia]? = nil,
        failure: Failure? = nil
    ) {
        self.id = id
        self.kind = kind
        self.createdAt = createdAt
        self.status = status
        self.text = text
        self.batchID = batchID
        self.media = media
        self.failure = failure
    }

    /// Changes the status. `failure` is kept only with `.failed`.
    ///
    /// A new status forgets what was uploaded, in the same write, so no asset ID can outlive a hold for a sign-in or a
    /// Resend: `docs/decisions/161-upload-ids.md`.
    mutating func setStatus(_ status: Status, failure: Failure?) {
        if status != self.status {
            media = media?.map { file in
                var file = file
                file.uploadID = nil
                file.uploadedKind = nil
                file.assetID = nil
                return file
            }
        }
        self.status = status
        self.failure = status == .failed ? failure : nil
    }
}
