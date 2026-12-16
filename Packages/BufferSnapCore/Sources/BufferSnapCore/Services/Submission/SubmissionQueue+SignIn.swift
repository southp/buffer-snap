import Foundation
import OSLog

// What the queue does around signing in: `docs/decisions/68-ideas-at-sign-in.md`.
extension SubmissionQueue {
    /// Turns every pending capture into a held one, so it goes nowhere until someone says it should. Called before a
    /// sign-in, which might be someone else's, and again once it's done for anything saved during it. Held captures
    /// are `.failed` with `.heldAtSignIn`, so a crash anywhere in between can't leave a new session with captures
    /// still pending: `docs/decisions/68-ideas-at-sign-in.md`.
    ///
    /// What's open closes first, in its own write, so a held batch stays together and nothing saved later can join it.
    /// A crash between the two writes leaves it closed and pending, and the next sign-in holds it again.
    ///
    /// What's in the inbox comes first: taken in later, it would be pending, and go to whoever signs in.
    ///
    /// Asset IDs belong to the account before, so the hold forgets them in its own write. The uploads stop after it:
    /// from then on no answer is saved and nothing new starts.
    public func holdPendingCaptures() async throws {
        await takeInWaitingMedia()
        let pending = try await store.pendingCaptures()
        if !pending.isEmpty {
            let ids = Set(pending.map(\.id))
            try await store.closeOpenBatches(planner.batches(of: pending))
            try await store.setStatus(.failed, failure: .heldAtSignIn, ids: ids)
            heldWhilePaused?.formUnion(ids)
            subscribers.publish(.capturesChanged)
        }
        forgetAccount()
        await uploader.cancelAll()
    }

    /// Someone signed in or out, or Buffer ended the session: uploads for the account before stop, and whether this
    /// one can upload is to be found out. What's uploaded already is forgotten by the hold that comes with a sign-in.
    public func sessionChanged() async {
        forgetAccount()
        await uploader.sessionChanged()
    }

    /// How many held ideas a sign-in should ask about. Each batch is one idea, and one with nothing to send isn't
    /// counted.
    public func heldIdeaCount() async throws -> Int {
        try await heldBatches().count
    }

    /// Sends every held idea, for "Send N ideas to this account?". Each is a batch, so each stays one idea.
    public func sendHeldIdeas() async throws {
        for batch in try await heldBatches() {
            try await resend(batch.id)
        }
    }

    /// Puts held captures back to waiting, for when nobody ended up signed in, such as a cancelled sign-in. Nothing can
    /// leave without a session, and the next sign-in holds them again.
    public func releaseHeldCaptures() async throws {
        try await release(heldCaptures())
    }

    /// Starts no new send or upload until `resumeSending()`, whatever asks. Holding what's pending isn't enough when
    /// someone who's signed in signs in again: the session before still works, so anything saved while Buffer's page is
    /// open would go with it. A pass under way stops before its next send.
    public func pauseSending() {
        heldWhilePaused = []
        forgetAccount()
    }

    /// Puts back to waiting what was held since `pauseSending()`, for when the session before goes on. What was held
    /// earlier stays held: someone may have said "Not Now" about it, and this would send it.
    public func releaseCapturesHeldWhilePaused() async throws {
        guard let heldWhilePaused else {
            return
        }
        try await release(heldCaptures().filter { heldWhilePaused.contains($0.id) })
    }

    /// Sends what's due, and goes on as before `pauseSending()`.
    public func resumeSending() {
        heldWhilePaused = nil
        _ = startDrain()
    }

    private func release(_ held: [Capture]) async throws {
        guard !held.isEmpty else {
            return
        }
        try await store.setStatus(.pending, ids: Set(held.map(\.id)))
        subscribers.publish(.capturesChanged)
    }

    private func heldCaptures() async throws -> [Capture] {
        try await store.all().filter { $0.status == .failed && $0.failure == .heldAtSignIn }
    }

    private func heldBatches() async throws -> [CaptureBatch] {
        planner.batches(of: try await heldCaptures()).filter(\.hasContent)
    }

    /// Nobody is signed in, so nothing can leave, and that isn't a failure of any kind. Batches still close by the
    /// same clock, so each becomes one idea after sign-in: `docs/decisions/68-batches-while-signed-out.md`.
    ///
    /// Returns when the next open batch's window ends, if one is still open.
    func closeDueBatchesWhileSignedOut() async -> Date? {
        do {
            let batches = planner.batches(of: try await store.pendingCaptures())
            let now = clock.now
            let due = batches.filter { batch in
                if case .open(let sendsAt) = batch.state {
                    return sendsAt <= now
                }
                return false
            }
            try await store.closeOpenBatches(due)
            return batches.compactMap { batch -> Date? in
                if case .open(let sendsAt) = batch.state, sendsAt > now {
                    return sendsAt
                }
                return nil
            }.min()
        } catch {
            // Nothing is lost: the next pass tries again, and nothing can leave in the meantime anyway.
            Logger.submission.error(
                "Can't close batches while signed out: \(String(describing: type(of: error)), privacy: .public)")
            return nil
        }
    }
}
