import Foundation

/// Whether everything reached Buffer, at a glance: `docs/decisions/105-say-when-buffer-asks-to-wait.md`.
public enum SyncStatus: Sendable, Equatable {
    /// There are no captures at all.
    case nothingYet
    /// Everything that can go is in Buffer.
    case allSent
    /// `count` captures will go by themselves, not counting any that need a new sign-in. `nextSendAt` is when the next
    /// open batch goes, if one is counting down.
    case waiting(count: Int, nextSendAt: Date?)
    /// `count` captures are waiting, and the last try couldn't reach Buffer. They go once there's a connection.
    case offline(count: Int)
    /// `count` captures are waiting, and Buffer asked BufSnap not to send anything before `until`. They go then.
    case rateLimited(count: Int, until: Date)
    /// `count` captures are waiting, and nothing goes before someone signs in again, as this sign-in can't upload their
    /// pictures and videos.
    case needsSignIn(count: Int)
    /// `count` captures didn't go, and won't by themselves. `waiting` more will. `isFixedByResend` is whether Resend is
    /// all that any of them needs: otherwise something has to be deleted first, as that batch's header says.
    case failed(count: Int, waiting: Int, isFixedByResend: Bool = true)

    /// The status of `batches` at `now`. `isOffline` is whether the queue's last pass couldn't reach Buffer, and
    /// `rateLimitedUntil` is until when Buffer asked it to wait, if it did. `needsSignInForMedia` is whether this
    /// sign-in can't upload, so a batch that misses a file stays here, its text included.
    ///
    /// A rate limit with something waiting comes first: nothing moves until it ends, a Resend included, and each failed
    /// batch still says so in its own header.
    public init(
        batches: [CaptureBatch],
        isOffline: Bool,
        rateLimitedUntil: Date? = nil,
        needsSignInForMedia: Bool = false,
        now: Date
    ) {
        let goingByThemselves = batches.filter { !needsSignInForMedia || $0.mediaToUpload.isEmpty }
        let waiting = Self.waitingCount(of: goingByThemselves)
        let failedBatches = batches.filter { $0.state == .failed }
        let failed = failedBatches.reduce(0) { count, batch in
            count + batch.captures.count { $0.status == .failed }
        }
        if waiting > 0, let rateLimitedUntil, now < rateLimitedUntil {
            self = .rateLimited(count: waiting, until: rateLimitedUntil)
        } else if failed > 0 {
            self = .failed(
                count: failed,
                waiting: waiting,
                isFixedByResend: failedBatches.allSatisfy(\.isFixedByResend)
            )
        } else if waiting > 0 && isOffline {
            self = .offline(count: waiting)
        } else if waiting > 0 {
            let countingDown = goingByThemselves.compactMap { batch -> Date? in
                guard case .open(let sendsAt) = batch.state, batch.isWaiting(at: now) else {
                    return nil
                }
                return sendsAt
            }
            self = .waiting(count: waiting, nextSendAt: countingDown.min())
        } else if case let count = Self.waitingCount(of: batches), count > 0 {
            self = .needsSignIn(count: count)
        } else if batches.isEmpty {
            self = .nothingYet
        } else {
            self = .allSent
        }
    }

    /// Whether Sync now has anything to send, and Buffer will take it now.
    public var canSyncNow: Bool {
        switch self {
        case .waiting, .offline:
            true
        case .failed(_, let waiting, _):
            waiting > 0
        case .nothingYet, .allSent, .rateLimited, .needsSignIn:
            false
        }
    }

    /// How many captures in `batches` are on their way to Buffer: pending ones that can become an idea.
    private static func waitingCount(of batches: [CaptureBatch]) -> Int {
        batches.reduce(0) { count, batch in
            switch batch.state {
            case .open, .closed:
                count + batch.captures.count { $0.status == .pending }
            case .submitted, .failed, .unsendable:
                count
            }
        }
    }
}
