import BufferSnapCore
import Foundation
import Testing

/// Nothing can upload media yet (#161), so it waits, with whatever was captured along with it.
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
        // Send now still closed them, as one idea.
        #expect(await Set(store.all().map(\.batchID)).count == 1)
    }

    /// With only media waiting, there's nothing to wake up for and no reason to ask Buffer for anything.
    @Test func picturesAloneAskBufferForNothing() async {
        let queue = fixture.makeQueue(store: InMemoryCaptureStore(seed: [.pictures(1, at: 0)]), window: 300)

        await queue.run()

        #expect(await queue.nextWindowEnd == nil)
        #expect(await fixture.server.organizationRequests == 0)
    }

    @Test func thePlannerPassesOverMedia() {
        let planner = SubmissionPlanner { 300 }
        let note = Capture.text("Later", at: 1000)

        let plan = planner.plan(pending: [.pictures(1, at: 0), note], now: Date(timeIntervalSinceReferenceDate: 1100))

        #expect(plan == .wait(until: Date(timeIntervalSinceReferenceDate: 1300)))
    }
}
