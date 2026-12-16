import BufferSnapCore
import Foundation
import Testing

/// What the queue does about media by itself, with an uploader that never gets a file in.
/// `SubmissionQueueUploadTests` has the two together.
struct SubmissionQueueMediaTests {
    private let fixture = QueueFixture()

    @Test func picturesWaitAndLetLaterIdeasPast() async {
        let store = InMemoryCaptureStore(seed: [.pictures(2, at: 0), .text("An idea", at: 1)])
        let queue = fixture.makeQueue(store: store)

        await queue.run()

        #expect(await fixture.server.ideaTexts == ["An idea"])
        #expect(await store.all().map(\.status) == [.pending, .submitted])
    }

    /// Sending only the words would lose the pictures they're about.
    @Test func aNoteNeverLeavesWithoutItsPictures() async throws {
        let store = InMemoryCaptureStore(seed: [.pictures(1, at: 0), .text("What a flower", at: 1)])
        let queue = fixture.makeQueue(store: store, window: 300)

        await queue.run()
        try await queue.syncNow()

        #expect(await fixture.server.ideaRequests == 0)
        #expect(await store.all().map(\.status) == [.pending, .pending])
        // It's closed, as one idea.
        #expect(await Set(store.all().map(\.batchID)).count == 1)
    }

    /// Closed first, or a capture saved meanwhile could still join it.
    @Test func duePicturesAreClosedAndHandedOverOnce() async {
        let due = Capture.pictures(1, at: 0)
        let open = Capture.pictures(1, at: fixture.clock.now.timeIntervalSinceReferenceDate)
        let store = InMemoryCaptureStore(seed: [due, open])
        let uploader = MockMediaUploader()
        let queue = SubmissionQueue(
            store: store,
            auth: StubAuthService(hasSavedSession: true),
            client: GraphQLBufferClient(transport: fixture.server),
            uploader: uploader,
            planner: SubmissionPlanner { 300 },
            clock: fixture.clock
        )

        await queue.run()
        await queue.run()

        #expect(await uploader.requested == [due.id])
        #expect(await store.all().map(\.batchID) == [due.id, nil])
        #expect(await fixture.server.organizationRequests == 1)
    }

    /// A batch that can't be closed could change between two tries, so nothing of it may leave.
    @Test func whatCantBeClosedIsntHandedOver() async {
        let store = FlakyStatusCaptureStore(seed: [.pictures(1, at: 0)])
        await store.failBatchWrites(true)

        await fixture.makeQueue(store: store).run()

        #expect(await fixture.server.organizationRequests == 0)
        #expect(await fixture.clock.waitForSleep(number: 1) == 5)
    }

    @Test func thePlannerPassesOverMedia() {
        let planner = SubmissionPlanner { 300 }
        let note = Capture.text("Later", at: 1000)

        let plan = planner.plan(pending: [.pictures(1, at: 0), note], now: Date(timeIntervalSinceReferenceDate: 1100))

        #expect(plan == .wait(until: Date(timeIntervalSinceReferenceDate: 1300)))
    }
}
