import BufferSnapCore
import Foundation
import Testing

struct SubmissionPlannerTests {
    private let planner = SubmissionPlanner { 300 }

    private func at(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    @Test func nothingPendingMeansNothingToDo() {
        #expect(planner.plan(pending: [], now: at(0)) == .nothing)
    }

    /// Timestamps are all it takes, so a relaunch mid-window lands here with the same answer.
    @Test func anOpenBatchWaitsForAWindowAfterItsLastCapture() {
        let pending = [Capture.text("A", at: 0), .text("B", at: 100)]

        #expect(planner.plan(pending: pending, now: at(150)) == .wait(until: at(400)))
    }

    @Test func aBatchGoesAsOneIdeaExactlyWhenItsWindowEnds() {
        let first = Capture.text("A", at: 0)
        let second = Capture.text("B", at: 100)

        let plan = planner.plan(pending: [second, first], now: at(400))

        #expect(
            plan
                == .send(Submission(batchID: first.id, captureIDs: [first.id, second.id], text: "A\n\nB"))
        )
    }

    @Test func aBatchStillWaitsJustBeforeItsWindowEnds() {
        #expect(planner.plan(pending: [.text("A", at: 0)], now: at(299.9)) == .wait(until: at(300)))
    }

    @Test func aClosedBatchGoesWhateverTheWindowSays() {
        let batchID = UUID()
        let captures = [Capture.text("A", at: 0, batch: batchID), .text("B", at: 1, batch: batchID)]

        let plan = planner.plan(pending: captures, now: at(2))

        #expect(plan == .send(Submission(batchID: batchID, captureIDs: captures.map(\.id), text: "A\n\nB")))
    }

    @Test func aDueBatchGoesBeforeAnOpenOne() {
        let due = Capture.text("Due", at: 0)
        let open = Capture.text("Open", at: 1000)

        let plan = planner.plan(pending: [open, due], now: at(1100))

        #expect(plan == .send(Submission(batchID: due.id, captureIDs: [due.id], text: "Due")))
    }

    /// Off: nothing waits, and each capture is its own idea.
    @Test func noBatchingSendsEachCaptureAtOnce() {
        let first = Capture.text("A", at: 0)
        let plan = SubmissionPlanner.noBatching.plan(pending: [first, .text("B", at: 1)], now: at(1))

        #expect(plan == .send(Submission(batchID: first.id, captureIDs: [first.id], text: "A")))
    }

    @Test func whatCantBecomeAnIdeaNeverPlansAnything() {
        let photo = Capture(kind: .photo, createdAt: at(0), text: "A caption")

        #expect(planner.plan(pending: [photo], now: at(1000)) == .nothing)
    }

    /// A failed resend can leave one like this: it mustn't hold up what's behind it.
    @Test func aClosedBatchWithNothingToSendIsSkipped() {
        let photo = Capture(kind: .photo, createdAt: at(0), batchID: UUID())
        let text = Capture.text("A", at: 1)

        let plan = planner.plan(pending: [photo, text], now: at(1000))

        #expect(plan == .send(Submission(batchID: text.id, captureIDs: [text.id], text: "A")))
    }

    // MARK: - Media

    /// A capture whose files went as `assets`, each prepared as `kind`.
    private func uploaded(_ assets: [String], as kind: CaptureMedia.Kind, at seconds: TimeInterval) -> Capture {
        var capture = Capture.pictures(assets.count, at: seconds)
        for (index, asset) in assets.enumerated() {
            capture.media?[index].assetID = asset
            capture.media?[index].uploadedKind = kind
        }
        return capture
    }

    /// The order they were captured in, and what each was prepared as: both files are called pictures in the store.
    @Test func anUploadedBatchGoesWithItsMediaInOrder() {
        let later = uploaded(["c"], as: .video, at: 2)
        let first = uploaded(["a", "b"], as: .picture, at: 0)
        let note = Capture.text("A", at: 1)

        let plan = planner.plan(pending: [later, note, first], now: at(1000))

        let media = [
            IdeaMedia(assetID: "a", kind: .picture), IdeaMedia(assetID: "b", kind: .picture),
            IdeaMedia(assetID: "c", kind: .video),
        ]
        let ids = [first.id, note.id, later.id]
        #expect(plan == .send(Submission(batchID: first.id, captureIDs: ids, text: "A", media: media)))
    }

    @Test func picturesWithoutWordsAreAnIdeaToo() {
        let capture = uploaded(["a"], as: .gif, at: 0)

        let plan = planner.plan(pending: [capture], now: at(1000))

        let media = [IdeaMedia(assetID: "a", kind: .gif)]
        #expect(plan == .send(Submission(batchID: capture.id, captureIDs: [capture.id], text: nil, media: media)))
    }

    @Test func aBatchMissingOneFileIsToUploadAndLetsTheNextPast() {
        var capture = Capture.pictures(2, at: 0)
        capture.media?[0].assetID = "a"
        let note = Capture.text("A", at: 1000)

        let pending = [capture, note]
        let submission = Submission(batchID: note.id, captureIDs: [note.id], text: "A")
        #expect(planner.plan(pending: pending, now: at(1300)) == .send(submission))
        #expect(planner.batchesToUpload(pending: pending, now: at(1300)).map(\.id) == [capture.id])
    }

    /// Until then, something that changes the idea may still come.
    @Test func nothingIsUploadedBeforeItsWindowEnds() {
        let capture = Capture.pictures(1, at: 0)

        #expect(planner.batchesToUpload(pending: [capture], now: at(299)).isEmpty)
        #expect(planner.plan(pending: [capture], now: at(299)) == .wait(until: at(300)))
        #expect(planner.batchesToUpload(pending: [capture], now: at(300)).map(\.id) == [capture.id])
    }
}
