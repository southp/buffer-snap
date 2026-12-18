import Synchronization
import Testing

@testable import BufferSnap

/// A dictation and a clip share the app's audio session: whichever ends first must not turn it off under the other.
struct SharedAudioSessionTests {
    @Test func aClipThatEndsFirstLeavesTheDictationListening() throws {
        let fixture = Fixture()

        try fixture.session.begin()  // The dictation
        try fixture.session.begin()  // The clip
        try fixture.session.end()  // The clip ends
        #expect(fixture.calls() == ["on"])

        try fixture.session.end()  // The dictation ends
        #expect(fixture.calls() == ["on", "off"])
    }

    @Test func aDictationThatEndsFirstLeavesTheClipRecording() throws {
        let fixture = Fixture()

        try fixture.session.begin()  // The clip
        try fixture.session.begin()  // The dictation
        try fixture.session.end()  // The dictation ends
        #expect(fixture.calls() == ["on"])

        try fixture.session.end()  // The clip ends
        #expect(fixture.calls() == ["on", "off"])
    }

    /// A user whose `begin()` threw has nothing to end, and the next one tries to turn it on again.
    @Test func aFailedBeginCountsNoUser() throws {
        let fixture = Fixture(failsToActivate: true)

        #expect(throws: CancellationError.self) {
            try fixture.session.begin()
        }
        try fixture.session.end()

        #expect(fixture.calls() == ["on"])
    }

    private struct Fixture {
        let session: SharedAudioSession
        private let log = CallLog()

        init(failsToActivate: Bool = false) {
            let log = log
            session = SharedAudioSession(
                activate: {
                    log.append("on")
                    if failsToActivate {
                        throw CancellationError()
                    }
                },
                deactivate: {
                    log.append("off")
                }
            )
        }

        func calls() -> [String] {
            log.all()
        }
    }
}

/// What the session was told to do, in order.
private final class CallLog: Sendable {
    private let calls = Mutex<[String]>([])

    func append(_ call: String) {
        calls.withLock { $0.append(call) }
    }

    func all() -> [String] {
        calls.withLock { $0 }
    }
}
