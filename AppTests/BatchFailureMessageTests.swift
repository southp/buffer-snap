import BufferSnapCore
import Foundation
import Testing

@testable import BufferSnap

/// What a failed batch's header says: `docs/decisions/163-what-would-help-a-file.md`.
struct BatchFailureMessageTests {
    /// A failed batch with one capture per item of `captures`: its files' kinds, or none for a note.
    private func message(
        _ captures: [[CaptureMedia.Kind]],
        _ failure: Capture.Failure?
    ) throws -> (title: String, detail: String?) {
        let batchID = UUID()
        let captures = captures.map { kinds in
            Capture(
                kind: kinds.isEmpty ? .text : .photo,
                status: .failed,
                text: kinds.isEmpty ? "A note" : nil,
                batchID: batchID,
                media: kinds.map { CaptureMedia(fileName: UUID().uuidString, kind: $0, byteCount: 1) },
                failure: failure
            )
        }
        let message = BatchFailureMessage(try #require(CaptureBatch.batches(of: captures, window: 300).first))
        return (String(localized: message.title), message.detail.map { String(localized: $0) })
    }

    @Test(arguments: [
        (Capture.Failure.videoTooLong, CaptureMedia.Kind.video, "This video is too long for Buffer"),
        (.mediaTooLarge, .gif, "This GIF is too large for Buffer"),
        (.unreadableMedia, .picture, "This picture can't be read"),
        (.unreadableMedia, .gif, "This GIF can't be read"),
        (.unreadableMedia, .video, "This video can't be read"),
        (.locationNotRemoved, .picture, "This picture still has its location"),
        (.locationNotRemoved, .gif, "This GIF still has its location"),
        (.locationNotRemoved, .video, "This video still has its location"),
        (.refusedMedia, .picture, "Buffer can't use this picture"),
        (.refusedMedia, .gif, "Buffer can't use this GIF"),
        (.refusedMedia, .video, "Buffer can't use this video"),
    ])
    func namesTheOnlyFileItCanBe(failure: Capture.Failure, kind: CaptureMedia.Kind, title: String) throws {
        #expect(try message([[kind]], failure).title == title)
    }

    /// It could be any of them, so it doesn't say "this".
    @Test func doesntGuessBetweenSeveral() throws {
        #expect(try message([[.video, .video]], .videoTooLong).title == "A video here is too long for Buffer")
        #expect(try message([[.gif], [.gif]], .mediaTooLarge).title == "A GIF here is too large for Buffer")
        #expect(try message([[.picture, .video]], .unreadableMedia).title == "A picture or video here can't be read")
        #expect(try message([[.picture], [.gif]], .refusedMedia).title == "Buffer can't use a picture or video here")
        #expect(
            try message([[.picture, .picture]], .locationNotRemoved).title
                == "A picture or video here still has its location"
        )
    }

    /// With ten pictures and a video, "too long" can only be the video.
    @Test func namesTheOneVideoAmongPictures() throws {
        #expect(
            try message([[.picture, .picture, .video]], .videoTooLong).title == "This video is too long for Buffer")
    }

    @Test func saysWhatHelpsAndThenHowToGetItOutOfTheWay() throws {
        #expect(
            try message([[.video]], .videoTooLong).detail
                == "Trim it in Photos, then share it again. About 10 minutes fits. Then delete this one."
        )
        #expect(
            try message([[.gif], []], .mediaTooLarge).detail
                == "Buffer takes GIFs up to 15 MB. Share a smaller one. "
                + "Then delete its capture here, and resend the rest."
        )
        #expect(
            try message([[.picture, .picture]], .unreadableMedia).detail
                == "The file may be damaged. Share it again, or use another one. "
                + "Then delete this capture. That deletes its other files too, so share those again."
        )
        #expect(
            try message([[.video]], .locationNotRemoved).detail
                == "BufSnap never sends a location. Share it again from Photos, with Location off under Options. "
                + "Then delete this one."
        )
        #expect(
            try message([[.picture], []], .refusedMedia).detail
                == "It may be too large, damaged, or a kind of file Buffer doesn't take. Share another version of it. "
                + "Then delete its capture here, and resend the rest."
        )
    }

    /// The video was deleted, so only Resend is left to do, and the reason would make no sense over a note.
    @Test(arguments: [
        Capture.Failure.videoTooLong, .mediaTooLarge, .unreadableMedia, .locationNotRemoved, .refusedMedia,
    ])
    func saysOnlyNotSentOnceTheFileIsGone(failure: Capture.Failure) throws {
        let message = try message([[]], failure)

        #expect(message.title == "Not sent")
        #expect(message.detail == nil)
    }

    @Test func theOtherReasonsReadAsBefore() throws {
        #expect(try message([[]], .refused).detail == "Resend will likely fail again.")
        #expect(
            try message([[], []], .refused).detail
                == "Resend will likely fail again. Delete some of its captures, then resend the rest."
        )
        #expect(try message([[]], .serverTrouble).title == "Not sent: Buffer kept failing")
        #expect(try message([[]], .heldAtSignIn).title == "Held at sign-in")
        #expect(try message([[]], nil).title == "Not sent")
    }
}
