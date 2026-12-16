import BufferSnapCore
import Foundation
import Testing

/// What happens after a dictation outside the app is saved: it's handed on to be sent, with the app kept awake.
@MainActor
struct HandsFreeDictationSendingTests {
    private let speech = MockSpeechTranscriber()
    private let display = MockDictationDisplay()
    private let keepAlive = MockKeepAlive()
    private let clock = ManualDictationClock()

    /// Sending can outlast the outcome on screen, and iOS must not suspend the app halfway through a request.
    @Test func staysAwakeUntilTheSendReturns() async {
        let send = Gate()
        let session = HandsFreeDictationSession(
            speech: speech,
            store: InMemoryCaptureStore(),
            display: display,
            keepAlive: keepAlive,
            clock: clock,
            onSaved: {
                await send.wait()
            }
        )
        await session.press()
        await speech.hear("An idea")
        await waitFor { display.shown.last?.words == "An idea" }

        await session.press()
        await waitFor { session.dictation.phase == .ended(.saved) }
        clock.advance(by: HandsFreeDictation.outcomeDuration)
        await waitFor { session.dictation.phase == .idle }
        #expect(keepAlive.isHolding)

        await send.open()
        await waitFor { !keepAlive.isHolding }
    }

    /// The first one's send can go on long after iOS has ended the time for it, such as with a video. The last words of
    /// the next still need some.
    @Test func theNextDictationAsksForTimeAgainOnceIOSHasEndedIt() async {
        let send = Gate()
        let session = HandsFreeDictationSession(
            speech: speech,
            store: InMemoryCaptureStore(),
            display: display,
            keepAlive: keepAlive,
            clock: clock,
            onSaved: {
                await send.wait()
            }
        )
        await session.press()
        await speech.hear("An idea")
        await waitFor { display.shown.last?.words == "An idea" }
        await session.press()
        await waitFor { session.dictation.phase == .ended(.saved) }
        clock.advance(by: HandsFreeDictation.outcomeDuration)
        await waitFor { session.dictation.phase == .idle }
        keepAlive.expire()

        await session.press()
        await speech.hear("Another")
        await waitFor { display.shown.last?.words == "Another" }
        await session.press()
        #expect(keepAlive.isHolding)

        await waitFor { session.dictation.phase == .ended(.saved) }
        await send.open()
        clock.advance(by: HandsFreeDictation.outcomeDuration)
        await waitFor { !keepAlive.isHolding }
    }

    /// The pictures' window ended while the app was closed, so it's the dictation that gets them going.
    @Test func aDictationThatGetsPicturesGoingStaysAwakeUntilTheirIdeaIsSent() async throws {
        let files = try MediaFixtures()
        defer {
            files.remove()
        }
        let buffer = MockBufferClient()
        let environment = AppEnvironment(
            captureStore: InMemoryCaptureStore(),
            uploadTransport: InProcessUploadTransport.mock(delay: 0.2),
            auth: MockAuthService(hasSavedSession: true),
            bufferClient: buffer,
            connectivity: MockConnectivityMonitor(),
            batchWindow: InMemoryBatchWindowSetting(window: 300)
        )
        let picture = try await environment.mediaStore.add(copying: files.picture())
        try await environment.captureStore.add(
            Capture(kind: .photo, createdAt: .now - 3600, media: [picture]))
        let session = HandsFreeDictationSession(
            speech: speech,
            store: environment.captureStore,
            display: display,
            keepAlive: keepAlive,
            clock: clock,
            onSaved: {
                await environment.submissions.runThroughUploads()
            }
        )

        await session.press()
        await speech.hear("An idea")
        await waitFor { display.shown.last?.words == "An idea" }
        await session.press()
        await waitFor { session.dictation.phase == .ended(.saved) }
        clock.advance(by: HandsFreeDictation.outcomeDuration)
        await waitFor { !keepAlive.isHolding }

        #expect(await buffer.createdIdeas.count == 1)
        #expect(try await environment.captureStore.all().map(\.status).contains(.submitted))
    }
}

/// Signed out, a press still listens and the words are saved: only sending needs an account.
@MainActor
struct HandsFreeDictationSignedOutTests {
    private let speech = MockSpeechTranscriber()
    private let display = MockDictationDisplay()

    @Test func aDictationWhileSignedOutSavesAndWaits() async throws {
        let store = InMemoryCaptureStore()
        let buffer = MockBufferClient()
        let queue = SubmissionQueue(store: store, auth: MockAuthService(), client: buffer)
        let session = HandsFreeDictationSession(
            speech: speech,
            store: store,
            display: display,
            keepAlive: MockKeepAlive(),
            clock: ManualDictationClock(),
            onSaved: {
                await queue.run()
            }
        )

        await session.press()
        await speech.hear("An idea")
        await waitFor { display.shown.last?.words == "An idea" }
        await session.press()
        await waitFor { session.dictation.phase == .ended(.saved) }

        await queue.run()
        #expect(await store.all().map(\.status) == [.pending])
        #expect(await speech.startCount == 1)
        #expect(await buffer.createdIdeas.isEmpty)
    }
}

/// Holds whoever waits on it until the test opens it.
private actor Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen {
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        isOpen = true
        for waiter in waiters {
            waiter.resume()
        }
        waiters = []
    }
}
