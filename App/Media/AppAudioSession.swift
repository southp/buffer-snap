import AVFoundation
import OSLog
import Synchronization

/// The app's one audio session, for a dictation and for a clip's sound, which can run at once: a dictation goes on in
/// the background while Snap an Idea's camera is open. Both set it up the same way, and only the last one to finish
/// turns it off, so neither cuts the other off (`docs/decisions/190-record-clips-in-snap.md`).
///
/// Each successful `begin()` needs exactly one `end(logger:)`: a second one would take another user's count and turn
/// the session off under it. `AppleSpeechTranscriber` ends once per run (`isAudioRunning`), `ClipRecorder` once per
/// clip (`audioInput`).
enum AppAudioSession {
    static let shared = SharedAudioSession(
        activate: {
            let session = AVAudioSession.sharedInstance()
            // What recorded from a control with the app closed, on an iPhone (#57). An app in the background can't
            // take the audio from others: `.record` fails there with `!int`.
            try session.setCategory(.playAndRecord, mode: .default, options: .mixWithOthers)
            // Recording silences haptics and system sounds by default, and neither should take them from the phone.
            try session.setAllowHapticsAndSystemSoundsDuringRecording(true)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        },
        deactivate: {
            try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    )

    /// Sets it up and turns it on for one more user, who must call `end(logger:)` once done. If it throws, there's no
    /// user to end.
    static func begin() throws {
        try shared.begin()
    }

    /// One user is done. The last one turns it off.
    static func end(logger: Logger) {
        do {
            try shared.end()
        } catch {
            logger.error("Can't deactivate the audio session: \(error)")
        }
    }
}

/// Counts the users of one audio session: the first one turns it on, and only the last one turns it off. Apart from
/// `AVAudioSession`, so tests can check the counting.
final class SharedAudioSession: Sendable {
    private let users = Mutex(0)
    private let activate: @Sendable () throws -> Void
    private let deactivate: @Sendable () throws -> Void

    init(activate: @escaping @Sendable () throws -> Void, deactivate: @escaping @Sendable () throws -> Void) {
        self.activate = activate
        self.deactivate = deactivate
    }

    /// If it throws, there's no user to end.
    func begin() throws {
        try users.withLock { count in
            if count == 0 {
                try activate()
            }
            count += 1
        }
    }

    func end() throws {
        try users.withLock { count in
            guard count > 0 else {
                return
            }
            count -= 1
            if count == 0 {
                try deactivate()
            }
        }
    }
}
