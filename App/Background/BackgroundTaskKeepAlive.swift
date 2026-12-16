import BufferSnapCore
import UIKit

/// Keeps the app running for a few more seconds off screen, through a UIKit background task.
///
/// A dictation needs it once the mic is off, as the `audio` background mode only counts while listening, and the last
/// words, the save, the send and taking the Live Activity away are still to come.
@MainActor
final class BackgroundTaskKeepAlive: KeepAlive {
    private let name: String
    private var task = UIBackgroundTaskIdentifier.invalid

    /// `name` tells the task apart in the debugger and in iOS's logs.
    init(name: String) {
        self.name = name
    }

    func begin() {
        guard task == .invalid else {
            return
        }
        // iOS calls this on the main thread and expects the task ended before it returns, or it may kill the app, so
        // this ends it there and then rather than in a `Task` that runs later.
        task = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            MainActor.assumeIsolated {
                self?.end()
            }
        }
    }

    func end() {
        guard task != .invalid else {
            return
        }
        UIApplication.shared.endBackgroundTask(task)
        task = .invalid
    }
}
