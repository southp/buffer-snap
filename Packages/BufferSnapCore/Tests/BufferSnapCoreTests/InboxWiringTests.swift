import BufferSnapCore
import Foundation
import Synchronization
import Testing

/// When the inbox is taken in, through the environment and the queue as the app builds them.
struct InboxWiringTests {
    private let inbox = InMemoryMediaInbox()

    private func makeEnvironment(
        seed: [Capture] = [],
        auth: any AuthService = MockAuthService(hasSavedSession: true),
        client: any BufferClient = MockBufferClient()
    ) -> AppEnvironment {
        AppEnvironment(
            captureStore: InMemoryCaptureStore(seed: seed),
            mediaInbox: inbox,
            auth: auth,
            bufferClient: client,
            connectivity: MockConnectivityMonitor(),
            batchWindow: InMemoryBatchWindowSetting(window: 300)
        )
    }

    private func share(completedAt date: Date = .now) async throws {
        let writer = await inbox.start(from: .share, at: date)
        try writer.add(copying: URL(filePath: "/picture.jpg"))
        try writer.complete(at: date)
    }

    /// The dictation is what wakes the app, and nothing else took the share in before.
    @Test func aShareMadeJustBeforeADictationGoesInTheSameIdea() async throws {
        let environment = makeEnvironment()
        try await share(completedAt: .now - 60)
        try await environment.captureStore.add(Capture(kind: .text, text: "What a flower"))

        await environment.submissions.run()

        let batches = environment.submissions.batches(of: try await environment.captureStore.all())
        #expect(batches.count == 1)
        #expect(batches.first?.media.count == 1)
        #expect(batches.first?.text == "What a flower")
    }

    /// Without a session too, as someone may share before they ever sign in.
    @Test func signedOutAShareIsTakenInToo() async throws {
        let environment = makeEnvironment(auth: MockAuthService())
        try await share()

        await environment.submissions.run()

        #expect(try await environment.captureStore.all().map(\.status) == [.pending])
    }

    /// A pass that's asked for while one runs has to look in the inbox again, for what came since.
    @Test func aRunDuringAPassLooksInTheInboxAgain() async throws {
        let fixture = QueueFixture()
        let looks = Mutex(0)
        let queue = SubmissionQueue(
            store: InMemoryCaptureStore(seed: [.text("An idea")]),
            auth: StubAuthService(hasSavedSession: true),
            client: GraphQLBufferClient(transport: fixture.server),
            clock: fixture.clock,
            takeInMedia: {
                looks.withLock { $0 += 1 }
                return false
            }
        )
        await fixture.server.holdNextIdea()
        async let first: Void = queue.run()
        await fixture.server.waitForHeldIdea()
        #expect(looks.withLock { $0 } == 1)

        async let second: Void = queue.run()
        // Gets in line behind `second`'s call, so the pass has been asked to go again.
        _ = await queue.isOffline
        try await Task.sleep(for: .milliseconds(20))
        await fixture.server.releaseIdea()
        _ = await (first, second)

        #expect(looks.withLock { $0 } == 2)
    }

    /// What was shared before a sign-in may be someone else's, so it has to be held like the rest.
    @Test func aShareFromBeforeASignInIsHeld() async throws {
        let environment = makeEnvironment(auth: MockAuthService())
        try await share()

        try await environment.submissions.holdPendingCaptures()

        #expect(try await environment.captureStore.all().map(\.failure) == [.heldAtSignIn])
        #expect(try await environment.submissions.heldIdeaCount() == 1)
    }

    /// The queue starts no pass then, but the list should still show the share.
    @Test func whileBufferAskedToWaitAShareStillShows() async throws {
        let environment = makeEnvironment(
            seed: [.text("An idea", at: 0)],
            client: MockBufferClient(failures: [.rateLimited(retryAfter: 120)])
        )
        await environment.submissions.run()
        #expect(await environment.submissions.rateLimitedUntil != nil)
        try await share()
        var events = environment.submissions.events().makeAsyncIterator()

        await environment.takeInMedia()

        #expect(try await environment.captureStore.all().count == 2)
        #expect(await events.next() == .capturesChanged)
    }

    @Test func theListHearsAboutAShareTheQueueTookIn() async throws {
        let environment = makeEnvironment()
        try await share()
        var events = environment.submissions.events().makeAsyncIterator()

        await environment.submissions.run()

        #expect(await events.next() == .capturesChanged)
    }

    /// A background refresh that runs out of time stops waiting, and what it started still finishes.
    @Test func runningOutOfTimeDoesntStopTakingIn() async throws {
        let environment = makeEnvironment()
        try await share()

        let refresh = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            await environment.takeInMedia()
        }
        await refresh.value
        // Goes after the pass the refresh started.
        await environment.takeInMedia()

        #expect(try await environment.captureStore.all().count == 1)
    }
}
