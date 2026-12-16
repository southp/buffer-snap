import Foundation

/// When `BufferMediaUploader` may try again: a pause for everything, and a wait for each file that had trouble of its
/// own.
struct UploadWaits {
    /// Until when nothing goes.
    private struct Pause {
        let until: Date
        let isRateLimit: Bool
    }

    /// Until when one file doesn't.
    private struct Wait {
        var failures = 0
        /// How many of those were answers from a server in trouble.
        var serverFailures = 0
        var until = Date.distantPast
        var endsEarly = true
    }

    private let backoff: SubmissionBackoff
    private let jitter: @Sendable () -> TimeInterval
    private var pause: Pause?
    private var files: [String: Wait] = [:]
    private var failuresInARow = 0

    init(backoff: SubmissionBackoff, jitter: @escaping @Sendable () -> TimeInterval) {
        self.backoff = backoff
        self.jitter = jitter
    }

    func isPaused(at now: Date) -> Bool {
        pause.map { now < $0.until } ?? false
    }

    func isWaiting(_ fileName: String, at now: Date) -> Bool {
        files[fileName].map { now < $0.until } ?? false
    }

    /// Whether `endBackoffs()` would let anything go at once.
    func hasBackoffs(at now: Date) -> Bool {
        if let pause, now < pause.until {
            return !pause.isRateLimit
        }
        return files.values.contains { $0.endsEarly && now < $0.until }
    }

    /// The next moment something may be tried again, if it's being waited for.
    func nextEnd(after now: Date) -> Date? {
        if let pause, now < pause.until {
            return pause.until
        }
        return files.values.map(\.until).filter { now < $0 }.min()
    }

    /// No connection, or something else that stops every file. Files that fail together count as one failure.
    mutating func pauseAfterFailure(at now: Date) {
        guard !isPaused(at: now) else {
            return
        }
        failuresInARow += 1
        let delay = backoff.delay(afterFailures: failuresInARow) + jitter()
        pause = Pause(until: now.addingTimeInterval(delay), isRateLimit: false)
    }

    /// Buffer asked to wait `retryAfter` seconds, or didn't say how long. Returns how long that makes it.
    mutating func startRateLimit(retryAfter: TimeInterval?, at now: Date) -> TimeInterval {
        failuresInARow += 1
        let delay = (retryAfter ?? backoff.delay(afterFailures: failuresInARow)) + jitter()
        pause = Pause(until: now.addingTimeInterval(delay), isRateLimit: true)
        return delay
    }

    /// Buffer answered an upload of this file with an error that may pass. Says whether it may go again, once its wait
    /// is over: not after `SubmissionQueue.maxServerFailures` of them, as each try can be 100 MB of mobile data.
    mutating func serverFailed(_ fileName: String, at now: Date) -> Bool {
        wait(for: fileName, endsEarly: true, at: now)
        files[fileName]?.serverFailures += 1
        return files[fileName].map { $0.serverFailures < SubmissionQueue.maxServerFailures } ?? true
    }

    /// `endsEarly` is whether `endBackoffs()` ends it too.
    mutating func wait(for fileName: String, endsEarly: Bool, at now: Date) {
        var wait = files[fileName] ?? Wait()
        wait.failures += 1
        wait.until = now.addingTimeInterval(backoff.delay(afterFailures: wait.failures) + jitter())
        wait.endsEarly = endsEarly
        files[fileName] = wait
    }

    /// Something got through, so the next failure is a first one again.
    mutating func succeeded() {
        failuresInARow = 0
    }

    /// Someone or something asked to send now. How often each failed still counts, for how long it waits next time.
    mutating func endBackoffs() {
        if pause?.isRateLimit == false {
            pause = nil
        }
        for (name, wait) in files where wait.endsEarly {
            files[name]?.until = .distantPast
        }
    }

    /// The file failed for good, so a Resend starts counting again.
    mutating func forget(_ fileName: String) {
        files[fileName] = nil
    }

    /// Forgets every file but these.
    mutating func keepOnly(_ fileNames: Set<String>) {
        files = files.filter { fileNames.contains($0.key) }
    }

    /// Nothing is being uploaded any more, so only a wait that Buffer asked for still counts.
    mutating func stop() {
        endBackoffs()
        files = [:]
    }

    /// Starts over, for another session: its limits are its own.
    mutating func reset() {
        pause = nil
        files = [:]
        failuresInARow = 0
    }
}
