import BackgroundTasks
import BufferSnapCore
import OSLog
import UIKit

/// What keeps captures moving when the app isn't on screen. None of this can run on a simulator:
/// `docs/decisions/161-background-uploads.md`.
enum BackgroundSubmission {
    /// Also in `BGTaskSchedulerPermittedIdentifiers` in `App/Info.plist`.
    static let taskIdentifier = "me.southp.buffersnap.submit"
    /// How long to wait for uploads. iOS gave about 26 seconds after leaving the screen (#170), and the idea itself has
    /// to fit in there too.
    private static let uploadTime: TimeInterval = 18

    /// Asks iOS to wake the app in the background, at a time of its choosing, but no sooner than `earliest`. Asking
    /// again replaces the last request. A simulator refuses this, and the app works the same without it.
    static func scheduleWakeUp(earliest: Date = Date(timeIntervalSinceNow: 15 * 60)) {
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
    static func scheduleWakeUpForOpenBatch(on queue: SubmissionQueue) async {
        if let windowEnd = await queue.nextWindowEnd {
            scheduleWakeUp(earliest: windowEnd)
        }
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
    static func send(on queue: SubmissionQueue) async {
        await queue.run()
        await scheduleWakeUpForOpenBatch(on: queue)
        await queue.finishUploads(within: uploadTime)
        await scheduleWakeUpForOpenBatch(on: queue)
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
