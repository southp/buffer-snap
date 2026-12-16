import Foundation
import Synchronization

/// One answer from an `NSItemProvider`, which can take long and may never come, so cancelling doesn't wait for it.
final class PendingLoad: Sendable {
    private struct State {
        var continuation: CheckedContinuation<InboxFile, any Error>?
        var progress: Progress?
        var isCancelled = false
    }

    private let state = Mutex(State())

    /// Starts a load, which calls `finish` with what there is to do with the answer. That runs right there, unless the
    /// task was cancelled before it.
    @MainActor
    static func run(
        _ start: (_ finish: @escaping @Sendable (() throws -> InboxFile) -> Void) -> Progress?
    ) async throws -> InboxFile {
        let load = PendingLoad()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard load.begin(continuation) else {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                load.cancels(start { load.finish($0) })
            }
        } onCancel: {
            load.cancel()
        }
    }

    private func begin(_ continuation: CheckedContinuation<InboxFile, any Error>) -> Bool {
        state.withLock { state in
            guard !state.isCancelled else {
                return false
            }
            state.continuation = continuation
            return true
        }
    }

    private func cancels(_ progress: Progress?) {
        let isCancelled = state.withLock { state in
            state.progress = progress
            return state.isCancelled
        }
        if isCancelled {
            progress?.cancel()
        }
    }

    private func finish(_ save: () throws -> InboxFile) {
        // Taken before saving, so from here on cancelling waits for the file rather than leaving it behind.
        let continuation = state.withLock { $0.continuation.take() }
        continuation?.resume(with: Result { try save() })
    }

    private func cancel() {
        let (continuation, progress) = state.withLock { state in
            state.isCancelled = true
            return (state.continuation.take(), state.progress)
        }
        progress?.cancel()
        continuation?.resume(throwing: CancellationError())
    }
}
