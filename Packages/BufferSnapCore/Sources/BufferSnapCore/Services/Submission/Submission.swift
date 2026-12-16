import Foundation

/// One idea to create, and the captures it came from. The captures' statuses change together with its fate.
public struct Submission: Sendable, Equatable {
    public let batchID: Capture.BatchID
    public let captureIDs: [Capture.ID]
    /// `nil` for an idea that's only pictures and videos.
    public let text: String?
    /// In the order they were captured.
    public let media: [IdeaMedia]

    public init(batchID: Capture.BatchID, captureIDs: [Capture.ID], text: String?, media: [IdeaMedia] = []) {
        self.batchID = batchID
        self.captureIDs = captureIDs
        self.text = text
        self.media = media
    }
}

/// What to do about what's pending, as of now.
public enum SubmissionPlan: Sendable, Equatable {
    case send(Submission)
    /// Nothing goes until this moment, when a batch's window ends.
    case wait(until: Date)
    case nothing

    /// The idea to create now, if that's the plan.
    var submission: Submission? {
        guard case .send(let submission) = self else {
            return nil
        }
        return submission
    }
}

/// Decides **what** to send next, one batch at a time. `SubmissionQueue` decides how, and its callers decide when to
/// try.
public struct SubmissionPlanner: Sendable {
    private let window: @Sendable () -> TimeInterval

    /// `window` is asked each time, so a changed setting applies at once to everything that's still open:
    /// `docs/decisions/45-changing-the-window.md`.
    public init(window: @escaping @Sendable () -> TimeInterval) {
        self.window = window
    }

    /// Each capture becomes its own idea.
    public static let noBatching = SubmissionPlanner { 0 }

    /// The batches `captures` make with the current window, oldest first.
    public func batches(of captures: [Capture]) -> [CaptureBatch] {
        CaptureBatch.batches(of: captures, window: window())
    }

    /// The next idea to create from `pending`, or how long nothing should go for.
    ///
    /// A batch that's due but still has files to upload is passed over, text and all: sending the text alone would lose
    /// the pictures. It stays pending, and doesn't hold up what's behind it. `batchesToUpload` says which those are.
    public func plan(pending: [Capture], now: Date) -> SubmissionPlan {
        var nextWindowEnd: Date?
        for batch in batches(of: pending) {
            switch batch.state {
            case .open(let sendsAt) where sendsAt > now:
                nextWindowEnd = min(sendsAt, nextWindowEnd ?? sendsAt)
            case .open, .closed:
                if let submission = batch.submission {
                    return .send(submission)
                }
            case .submitted, .failed, .unsendable:
                break
            }
        }
        return nextWindowEnd.map { .wait(until: $0) } ?? .nothing
    }

    /// The batches in `pending` that would go now if all their files were uploaded, oldest first.
    public func batchesToUpload(pending: [Capture], now: Date) -> [CaptureBatch] {
        batches(of: pending).filter { batch in
            guard !batch.mediaToUpload.isEmpty else {
                return false
            }
            return switch batch.state {
            case .open(let sendsAt): sendsAt <= now
            case .closed: true
            case .submitted, .failed, .unsendable: false
            }
        }
    }
}

extension CaptureBatch {
    /// The idea to create, or `nil` if it has nothing in it or a file that isn't uploaded yet.
    fileprivate var submission: Submission? {
        let uploaded = media.compactMap { file in
            file.assetID.map { IdeaMedia(assetID: $0, kind: file.uploadedKind ?? file.kind) }
        }
        guard hasContent, uploaded.count == media.count else {
            return nil
        }
        return Submission(batchID: id, captureIDs: captures.map(\.id), text: text, media: uploaded)
    }
}
