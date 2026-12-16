import BufferSnapCore
import Foundation
import Testing

/// Which files can be why a batch failed, and what deleting them leaves:
/// `docs/decisions/163-what-would-help-a-file.md`.
struct CaptureBatchFailureTests {
    private static let batchID = UUID()

    private func capture(_ kinds: [CaptureMedia.Kind], failure: Capture.Failure?) -> Capture {
        Capture(
            kind: kinds.isEmpty ? .text : .photo,
            status: .failed,
            text: kinds.isEmpty ? "A note" : nil,
            batchID: Self.batchID,
            media: kinds.isEmpty
                ? nil : kinds.map { CaptureMedia(fileName: UUID().uuidString, kind: $0, byteCount: 1) },
            failure: failure
        )
    }

    private func batch(_ captures: [[CaptureMedia.Kind]], failure: Capture.Failure?) throws -> CaptureBatch {
        try #require(CaptureBatch.batches(of: captures.map { capture($0, failure: failure) }, window: 300).first)
    }

    @Test(arguments: [
        (Capture.Failure.videoTooLong, [CaptureMedia.Kind.video]),
        (.mediaTooLarge, [.gif]),
        (.unreadableMedia, [.picture, .gif, .video]),
        (.locationNotRemoved, [.picture, .gif, .video]),
        (.refusedMedia, [.picture, .gif, .video]),
    ])
    func onlyFilesTheReasonIsAboutAreSuspects(failure: Capture.Failure, kinds: [CaptureMedia.Kind]) throws {
        let batch = try batch([[.picture, .gif, .video]], failure: failure)

        #expect(batch.suspectMedia.map(\.kind) == kinds)
    }

    @Test(arguments: [Capture.Failure.refused, .serverTrouble, .heldAtSignIn, nil])
    func otherReasonsSuspectNoFile(failure: Capture.Failure?) throws {
        #expect(try batch([[.picture, .video]], failure: failure).suspectMedia.isEmpty)
    }

    /// What's left keeps the reason, but the file it was about is gone, so Resend works.
    @Test func nothingIsSuspectOnceItsFileIsDeleted() throws {
        #expect(try batch([[.picture], []], failure: .videoTooLong).suspectMedia.isEmpty)
        #expect(try batch([[]], failure: .unreadableMedia).suspectMedia.isEmpty)
    }

    @Test func aBatchThatDidntFailSuspectsNothing() throws {
        let pending = Capture.pictures(2, at: 0)
        let batch = try #require(CaptureBatch.batches(of: [pending], window: 300).first)

        #expect(batch.suspectMedia.isEmpty)
    }

    @Test func removalSaysWhatGoesAlong() throws {
        #expect(try batch([[.video]], failure: .videoTooLong).removal == .leavesNothing)
        #expect(try batch([[.video, .picture]], failure: .videoTooLong).removal == .takesOtherFiles)
        #expect(try batch([[.video], []], failure: .videoTooLong).removal == .leavesOtherCaptures)
        #expect(try batch([[.video, .picture], []], failure: .videoTooLong).removal == .leavesOtherCaptures)
    }
}
