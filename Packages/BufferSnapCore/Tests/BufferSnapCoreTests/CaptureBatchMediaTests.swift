import BufferSnapCore
import Foundation
import Testing

extension Capture {
    /// `count` pictures captured together, like a camera session, `seconds` after a fixed reference date.
    static func pictures(
        _ count: Int,
        at seconds: TimeInterval,
        status: Status = .pending,
        text: String? = nil,
        batch: BatchID? = nil
    ) -> Capture {
        Capture(
            kind: .photo,
            createdAt: Date(timeIntervalSinceReferenceDate: seconds),
            status: status,
            text: text,
            batchID: batch,
            media: (0..<count).map { _ in
                CaptureMedia(fileName: "\(UUID().uuidString).heic", kind: .picture, byteCount: 1)
            }
        )
    }
}

/// How pictures and videos join batches, and where a batch splits: `docs/decisions/159-ten-attachments-per-idea.md`.
struct CaptureBatchMediaTests {
    private let window: TimeInterval = 300

    private func batches(_ captures: [Capture]) -> [CaptureBatch] {
        CaptureBatch.batches(of: captures, window: window)
    }

    @Test func aPictureAndADictationWithinTheWindowAreOneIdea() throws {
        let pictures = Capture.pictures(2, at: 0)
        let captures = [pictures, .text("What a flower", at: 100)]

        let batch = try #require(batches(captures).first)

        #expect(batches(captures).count == 1)
        #expect(batch.text == "What a flower")
        #expect(batch.media == pictures.media)
        #expect(batch.state == .open(sendsAt: Date(timeIntervalSinceReferenceDate: 400)))
    }

    @Test func mediaKeepsTheOrderItWasCapturedIn() {
        let first = Capture.pictures(2, at: 0)
        let second = Capture.pictures(1, at: 10)

        #expect(batches([second, first]).first?.media == (first.media ?? []) + (second.media ?? []))
    }

    @Test func picturesAloneAreEnoughForAnIdea() throws {
        let batch = try #require(batches([.pictures(1, at: 0)]).first)

        #expect(batch.hasContent)
        #expect(batch.text == nil)
        #expect(batch.state == .open(sendsAt: Date(timeIntervalSinceReferenceDate: 300)))
    }

    @Test func aClosedBatchOfPicturesIsClosedNotUnsendable() {
        #expect(batches([.pictures(1, at: 0, batch: UUID())]).map(\.state) == [.closed])
    }

    /// The widget's old mock buttons wrote photos with no file, and those must never become an idea.
    @Test(arguments: [nil, "Mock photo capture", "A caption"])
    func aPhotoWithoutMediaIsNothingToSend(text: String?) {
        let photo = Capture(kind: .photo, text: text)

        #expect(batches([photo]).map(\.state) == [.unsendable])
        #expect(batches([photo]).map(\.hasContent) == [false])
    }

    // MARK: - The limit

    @Test func tenAttachmentsFitInOneIdea() {
        #expect(CaptureBatch.maxAttachments == 10)
        #expect(batches([.pictures(6, at: 0), .pictures(4, at: 1)]).map(\.media.count) == [10])
    }

    @Test func goingPastTheLimitStartsAnotherIdea() {
        let captures = [Capture.pictures(6, at: 0), .pictures(5, at: 1), .pictures(5, at: 2)]

        #expect(batches(captures).map(\.media.count) == [6, 10])
    }

    /// It goes with the pictures made just before it, not back into the idea that's full.
    @Test func aNoteAfterTheSplitJoinsTheNewerIdea() {
        let captures = [Capture.pictures(10, at: 0), .pictures(1, at: 1), .text("These", at: 2)]

        #expect(batches(captures).map(\.text) == [nil, "These"])
    }

    @Test func aNoteAlwaysFitsInAFullIdea() {
        let captures = [Capture.pictures(10, at: 0), .text("All of them", at: 1)]

        #expect(batches(captures).map(\.text) == ["All of them"])
    }

    /// Once the first half is closed, the rest is worked out again without it, and must come out the same.
    @Test func closingOneHalfLeavesTheOtherAsItWas() {
        var captures = [Capture.pictures(6, at: 0), .pictures(5, at: 1), .text("After", at: 2)]
        let before = batches(captures)

        captures[0].batchID = before[0].id

        #expect(batches(captures).map(\.id) == before.map(\.id))
        #expect(batches(captures).map(\.media) == before.map(\.media))
        #expect(batches(captures).map(\.text) == [nil, "After"])
    }

    /// A batch closed under an older, higher limit stays whole, so a retry sends the same idea.
    @Test func aClosedBatchIsNeverSplit() {
        let batchID = UUID()
        let captures = [Capture.pictures(8, at: 0, batch: batchID), .pictures(8, at: 1, batch: batchID)]

        #expect(batches(captures).map(\.media.count) == [16])
    }
}
