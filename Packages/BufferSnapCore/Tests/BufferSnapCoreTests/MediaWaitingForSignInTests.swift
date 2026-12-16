import BufferSnapCore
import Foundation
import Testing

/// What the list says once Buffer has refused a picture because the sign-in can't upload.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct MediaWaitingForSignInTests {
    private let fixture = UploaderFixture()
    private let ideas = FakeIdeasServer()
    private let store = InMemoryCaptureStore()

    private func makeQueue() -> SubmissionQueue {
        let auth = StubAuthService(hasSavedSession: true)
        return SubmissionQueue(
            store: store,
            auth: auth,
            client: GraphQLBufferClient(transport: ideas),
            uploader: fixture.makeUploader(store: store, auth: auth),
            clock: fixture.clock,
            jitter: { 0 }
        )
    }

    /// The queue and its list, once Buffer has refused `picture`.
    private func afterARefusal(of picture: Capture) async -> (SubmissionQueue, CaptureListModel) {
        let queue = makeQueue()
        let list = CaptureListModel(store: store, submissions: queue)
        await store.add([picture])
        await fixture.server.answer("a.jpg", with: .response(.missingScope))
        await queue.runThroughUploads()
        await list.load()
        return (queue, list)
    }

    /// Before Buffer has said no, nobody knows, so nobody is asked.
    @Test func aPictureAloneAsksForNothing() async throws {
        let list = CaptureListModel(store: store, submissions: makeQueue())
        await store.add([try await fixture.capture("a.jpg")])
        await list.load()

        #expect(!list.isMediaWaitingForSignIn)
        #expect(list.syncStatus(at: fixture.clock.now) == .waiting(count: 1, nextSendAt: nil))
    }

    /// No promise that it goes by itself, and no Sync now that does nothing.
    @Test func aRefusedPictureWaitsForASignIn() async throws {
        let (_, list) = await afterARefusal(of: try await fixture.capture("a.jpg"))

        #expect(list.isMediaWaitingForSignIn)
        #expect(list.syncStatus(at: fixture.clock.now) == .needsSignIn(count: 1))
        #expect(!list.syncStatus(at: fixture.clock.now).canSyncNow)
    }

    /// The need is still there, but nothing waits for it, so text alone never asks.
    @Test func withThePictureGoneTextAloneDoesntAsk() async throws {
        let picture = try await fixture.capture("a.jpg")
        let (queue, list) = await afterARefusal(of: picture)
        // Or the text would be gone before this looks.
        await queue.pauseSending()
        await list.delete(picture)
        await store.add([.text("Only text", batch: UUID())])
        await list.load()

        #expect(await queue.needsSignInForMedia)
        #expect(!list.isMediaWaitingForSignIn)
        #expect(list.syncStatus(at: fixture.clock.now) == .waiting(count: 1, nextSendAt: nil))
    }

    /// Otherwise the row would go away and come back around a sign-in that gets cancelled.
    @Test func whatsHeldMeanwhileStillCounts() async throws {
        let (queue, list) = await afterARefusal(of: try await fixture.capture("a.jpg"))

        await queue.pauseSending()
        try await queue.holdPendingCaptures()
        await list.load()

        #expect(list.isMediaWaitingForSignIn)
    }

    /// It follows the queue, so the row shows up, and goes, without anyone reloading.
    @Test func theListHearsAboutItBothTimes() async throws {
        let queue = makeQueue()
        let list = CaptureListModel(store: store, submissions: queue)
        let following = Task {
            await list.loadAndFollowChanges()
        }
        defer {
            following.cancel()
        }
        await store.add([try await fixture.capture("a.jpg")])
        await fixture.server.answer("a.jpg", with: .response(.missingScope))
        await queue.runThroughUploads()
        #expect(await eventually { await list.isMediaWaitingForSignIn })

        await queue.sessionChanged()

        #expect(await eventually { await !list.needsSignInForMedia })
    }
}
