import BackgroundTasks
import BufferSnapCore
import OSLog
import UIKit

/// What keeps captures moving when the app isn't on screen. None of this can run on a simulator:
/// `docs/decisions/161-background-uploads.md`.
enum BackgroundSubmission {
    /// Asks for the next wake-up, no sooner than a date.
    typealias AskForWakeUp = @Sendable (Date) -> Void

    /// Also in `BGTaskSchedulerPermittedIdentifiers` in `App/Info.plist`.
    static let taskIdentifier = "me.southp.buffersnap.submit"
    /// How long to wait for uploads. iOS gave about 26 seconds after leaving the screen (#170), and the idea itself has
    /// to fit in there too.
    private static let uploadTime: TimeInterval = 18

    /// When nothing is known to be due.
    private static var defaultWakeUp: Date {
        Date(timeIntervalSinceNow: 15 * 60)
    }

    /// Asks iOS to wake the app in the background, at a time of its choosing, but no sooner than `earliest`. Asking
    /// again replaces the last request. A simulator refuses this, and the app works the same without it.
    static func scheduleWakeUp(earliest: Date = defaultWakeUp) {
        let request = BGAppRefreshTaskRequest(identifier: taskIdentifier)
        request.earliestBeginDate = earliest
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            Logger().notice("Can't schedule a background wake-up: \(error, privacy: .public)")
        }
    }

    /// Asks for the wake-up to be when the open batch is due, if the queue is waiting for one: it's the common case now
    /// that a capture doesn't go straight away. `docs/decisions/45-background-wake-at-window-end.md`.
    static func scheduleWakeUpForOpenBatch(
        on queue: SubmissionQueue, ask: AskForWakeUp = { scheduleWakeUp(earliest: $0) }
    ) async {
        if let windowEnd = await queue.nextWindowEnd {
            ask(windowEnd)
        }
    }

    /// What there is to do once iOS has started the app after a share. The share is too new to go, unless batching is
    /// off, so what counts is that it's taken in and that the next wake-up comes when it's due.
    ///
    /// `finishDownload` lets go of the download that did it. The share never waits for that, whatever became of it.
    static func takeInShare(
        to environment: AppEnvironment,
        ask: @escaping AskForWakeUp = { scheduleWakeUp(earliest: $0) },
        finishDownload: @escaping @Sendable () async -> Void
    ) async {
        // First, in case iOS lets the app go before the rest is done.
        ask(defaultWakeUp)
        async let finished: Void = finishDownload()
        await environment.takeInMedia()
        await send(on: environment.submissions, ask: ask)
        // iOS may freeze the app once this returns.
        await finished
    }

    /// Asks iOS for time to finish sending as the app leaves the screen, so saving an idea and locking the phone at
    /// once doesn't freeze the request halfway, which is how a duplicate happens.
    @MainActor
    static func finishSending(on queue: SubmissionQueue) {
        let time = ExtraBackgroundTime()
        time.begin()
        Task {
            await send(on: queue)
            time.end()
        }
    }

    /// Sends what's due. A picture usually gets to Buffer in a few seconds, so this waits for uploads a little, and its
    /// idea still goes. A long video goes on without the app, and iOS wakes it for the rest.
    ///
    /// It asks for the next wake-up before it waits, as nothing promises that iOS lets it get to the end.
    static func send(
        on queue: SubmissionQueue, ask: AskForWakeUp = { scheduleWakeUp(earliest: $0) }
    ) async {
        await queue.run()
        await scheduleWakeUpForOpenBatch(on: queue, ask: ask)
        await queue.finishUploads(within: uploadTime)
        await scheduleWakeUpForOpenBatch(on: queue, ask: ask)
    }
}

/// One stretch of extra time from iOS, which must be ended exactly once.
@MainActor
private final class ExtraBackgroundTime {
    private var identifier = UIBackgroundTaskIdentifier.invalid

    func begin() {
        identifier = UIApplication.shared.beginBackgroundTask(withName: "Finish sending") { [self] in
            end()
        }
    }

    func end() {
        guard identifier != .invalid else {
            return
        }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
