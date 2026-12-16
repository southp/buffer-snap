import BufferSnapCore
import Foundation
import Testing

/// While someone who's signed in signs in again, the session before still works, so the queue has to keep everything
/// back by itself: `docs/decisions/162-keep-the-session-until-the-next-one.md`.
@Suite(.timeLimit(.minutes(1)))
struct SubmissionQueuePauseTests {
    private let fixture = QueueFixture()
    private var server: FakeIdeasServer {
        fixture.server
    }

    @Test func whilePausedNothingLeavesWhateverAsks() async throws {
        let held = Capture.text("Held")
        let store = InMemoryCaptureStore(seed: [held])
        let queue = fixture.makeQueue(store: store)
        await queue.pauseSending()
        try await queue.holdPendingCaptures()

        await store.add([.text("Saved while the page is open", at: 1)])
        await queue.run()
        try await queue.sendNow()
        try await queue.syncNow()
        try await queue.resend(held.id)
        await queue.replan()
        await queue.finishUploads(within: 18)

        #expect(await server.organizationRequests == 0)
        #expect(await server.ideaRequests == 0)
        #expect(await store.all().map(\.status) == [.pending, .pending])
    }

    @Test func resumingSendsWhatWaits() async throws {
        let store = InMemoryCaptureStore(seed: [.text("An idea")])
        let queue = fixture.makeQueue(store: store)
        await queue.pauseSending()
        await queue.run()

        await queue.resumeSending()
        await queue.run()

        #expect(await server.ideaTexts == ["An idea"])
    }

    /// The pass has its token already. What's captured from then on isn't held yet, so the pass itself has to stop.
    @Test func aPassThatHasItsTokenSendsNothingOncePaused() async throws {
        let store = InMemoryCaptureStore(seed: [.text("Before")])
        let auth = StubAuthService(hasSavedSession: true)
        let queue = fixture.makeQueue(store: store, auth: auth)
        await auth.setOnValidAccessToken {
            await queue.pauseSending()
            try? await queue.holdPendingCaptures()
            await store.add([.text("During", at: 1)])
        }

        await queue.run()

        #expect(await server.ideaRequests == 0)
        #expect(await store.all().map(\.status) == [.failed, .pending])
    }

    /// The same, for a pass that was still reading what to send, and asks for its token only after the pause.
    @Test func aPassThatIsStillPlanningSendsNothingOncePaused() async throws {
        let store = HookedCaptureStore(seed: [.text("Before")])
        let queue = fixture.makeQueue(store: store)
        await store.setOnNextClose {
            await queue.pauseSending()
            try? await queue.holdPendingCaptures()
            try? await store.add([.text("During", at: 1)])
        }

        await queue.run()

        #expect(await server.ideaRequests == 0)
        #expect(await store.base.all().map(\.status) == [.failed, .pending])
    }

    /// "Not Now" at an earlier sign-in is still the answer, so cancelling a later one mustn't send those.
    @Test func onlyWhatWasHeldWhilePausedIsReleased() async throws {
        let store = InMemoryCaptureStore(seed: [.text("Not now")])
        let queue = fixture.makeQueue(store: store)
        try await queue.holdPendingCaptures()
        await store.add([.text("Waiting", at: 1)])

        await queue.pauseSending()
        try await queue.holdPendingCaptures()
        #expect(await store.all().map(\.failure) == [.heldAtSignIn, .heldAtSignIn])
        try await queue.releaseCapturesHeldWhilePaused()
        await queue.resumeSending()
        await queue.run()

        #expect(await server.ideaTexts == ["Waiting"])
        #expect(await store.all().map(\.status) == [.failed, .submitted])
        #expect(await store.all().map(\.failure) == [.heldAtSignIn, nil])
    }

    /// It was on its way before the pause, and Buffer took it. Releasing mustn't make it wait, and go, again.
    @Test func anIdeaThatWasAlreadyOnItsWayGoesOnce() async throws {
        let store = InMemoryCaptureStore(seed: [.text("On its way")])
        let queue = fixture.makeQueue(store: store)
        await server.holdNextIdea()
        let pass = Task {
            await queue.run()
        }
        await server.waitForHeldIdea()

        await queue.pauseSending()
        try await queue.holdPendingCaptures()
        await server.releaseIdea()
        await pass.value
        try await queue.releaseCapturesHeldWhilePaused()
        await queue.resumeSending()
        await queue.run()

        #expect(await server.ideaTexts == ["On its way"])
        #expect(await store.all().map(\.status) == [.submitted])
    }

    /// A wait Buffer asked for goes on through it.
    @Test func resumingDoesntEndARateLimit() async throws {
        let store = InMemoryCaptureStore(seed: [.text("An idea")])
        let queue = fixture.makeQueue(store: store)
        await server.failIdeas(.answer(.tooManyRequests(retryAfter: 60)))
        await queue.run()

        await queue.pauseSending()
        await queue.resumeSending()
        await queue.run()

        #expect(await server.ideaRequests == 1)
        #expect(await queue.rateLimitedUntil != nil)
    }
}
