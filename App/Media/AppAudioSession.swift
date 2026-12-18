import AVFoundation
import OSLog
import Synchronization

/// The app's one audio session, for a dictation and for a clip's sound, which can run at once: a dictation goes on in
/// the background while Snap an Idea's camera is open. Both set it up the same way, and only the last one to finish
/// turns it off, so neither cuts the other off (`docs/decisions/190-record-clips-in-snap.md`).
enum AppAudioSession {
    private static let users = Mutex(0)

    /// Sets it up and turns it on for one more user, who must call `end(logger:)` once done. If it throws, there's no
    /// user to end.
    static func begin() throws {
        try users.withLock { count in
            if count == 0 {
                let session = AVAudioSession.sharedInstance()
                // What recorded from a control with the app closed, on an iPhone (#57). An app in the background can't
                // take the audio from others: `.record` fails there with `!int`.
                try session.setCategory(.playAndRecord, mode: .default, options: .mixWithOthers)
                // Recording silences haptics and system sounds by default, and neither should take them from the phone.
                try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
                try session.setActive(true, options: .notifyOthersOnDeactivation)
            }
            count += 1
        }
    }

    /// One user is done. The last one turns it off.
    static func end(logger: Logger) {
        users.withLock { count in
            guard count > 0 else {
                return
            }
            count -= 1
            guard count == 0 else {
                return
            }
            do {
                try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            } catch {
                logger.error("Can't deactivate the audio session: \(error)")
            }
        }
    }
}
