import Foundation

// What the list asks of the queue, besides Resend.
extension SubmissionQueue {
    /// Closes whatever is open and starts sending it, without waiting for that to end. Once closed, it goes first
    /// thing whatever happens next, even after a relaunch, and nothing saved from now on joins it.
    public func sendNow() async throws {
        _ = try await closeOpenBatchesAndDrain()
    }

    /// Like `sendNow()`, but returns once the pass it starts is over, so the caller can show how it went. Failed
    /// batches stay as they are: `docs/decisions/46-sync-now.md`.
    public func syncNow() async throws {
        try await closeOpenBatchesAndDrain()?.waitUnlessCancelled()
    }

    private func closeOpenBatchesAndDrain() async throws -> Task<Void, Never>? {
        try await store.closeOpenBatches(planner.batches(of: store.pendingCaptures()))
        subscribers.publish(.capturesChanged)
        return startDrain()
    }

    /// Plans again, for when something other than a new capture may have changed when a batch goes, such as the
    /// setting or a delete. Doesn't wait for what that starts.
    public func replan() async {
        // Nothing may need an upload any more.
        await uploader.recheck()
        subscribers.publish(.capturesChanged)
        _ = startDrain()
    }

    /// The batches `captures` make with the current window, oldest first.
    public nonisolated func batches(of captures: [Capture]) -> [CaptureBatch] {
        planner.batches(of: captures)
    }
}
