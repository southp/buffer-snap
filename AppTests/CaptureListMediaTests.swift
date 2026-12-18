import BufferSnapCore
import SwiftUI
import Testing

@testable import BufferSnap

/// Pictures and videos in the capture list, rendered to AppTests/__Snapshots__/CaptureListMediaTests/.
///
/// The thumbnails are `SampleThumbnail`'s drawings, already loaded, unless a test says otherwise.
@MainActor
struct CaptureListMediaTests {
    /// One picture, with nothing said about it: the row says what it is.
    @Test func onePicture() {
        let captures = [capture([.picture], minutesAgo: 1)]
        assertScreenSnapshot(of: listScreen(captures), named: "onePicture")
        assertScreenSnapshot(of: listScreen(captures), named: "onePicture-dark", appearance: .dark)
    }

    /// As many as one idea holds: two full rows.
    @Test func tenPictures() {
        let captures = [capture(Array(repeating: .picture, count: 10), minutesAgo: 1)]
        assertScreenSnapshot(of: listScreen(captures), named: "tenPictures")
        assertScreenSnapshot(of: listScreen(captures), named: "tenPictures-dark", appearance: .dark)
    }

    /// The narrowest iPhone: the tiles shrink, and it's still two full rows with room for a video's length.
    @Test func tenOnASmallPhone() {
        let kinds: [CaptureMedia.Kind] = Array(repeating: .picture, count: 8) + [.gif, .video]
        let captures = [capture(kinds, minutesAgo: 1)]
        assertScreenSnapshot(of: listScreen(captures).frame(width: 320), named: "tenOnASmallPhone")
    }

    /// Videos: the play symbol, and how long each is if it's known.
    @Test func videos() {
        let captures = [
            capture([.video], minutesAgo: 1, status: .submitted, batch: UUID()),
            capture([.video, .video, .video], minutesAgo: 10, status: .submitted, batch: UUID()),
        ]
        assertScreenSnapshot(of: listScreen(captures), named: "videos")
        assertScreenSnapshot(of: listScreen(captures), named: "videos-dark", appearance: .dark)
    }

    /// Pictures, and what was dictated right after: one card, one idea, while it waits and once it's sent.
    @Test func picturesAndWords() {
        assertScreenSnapshot(of: listScreen(picturesAndWordsCaptures), named: "picturesAndWords")
        assertScreenSnapshot(
            of: listScreen(picturesAndWordsCaptures), named: "picturesAndWords-dark", appearance: .dark)
    }

    /// The largest size without the accessibility ones, and the largest there is, where the status goes below.
    @Test func largeText() {
        let captures = [capture(Array(repeating: .picture, count: 9) + [.video], minutesAgo: 1)]
        assertScreenSnapshot(of: listScreen(captures).dynamicTypeSize(.xxxLarge), named: "xxxLarge")
        // Only the row, as wide as in its card: the rest of the list would push it off the screen.
        let row = CaptureRow(
            capture: captures[0],
            now: Capture.samplesReferenceDate,
            thumbnail: SampleThumbnail.thumbnail,
            onShowMedia: { _ in }
        )
        .padding(.horizontal, Theme.cardMargin + Theme.cardPadding)
        .frame(maxHeight: .infinity)
        .background(Theme.surface)
        .dynamicTypeSize(.accessibility5)
        assertScreenSnapshot(of: row, named: "largest")
    }

    /// At the largest size, what would help has the whole width, and Resend goes below it.
    @Test func largestFailure() throws {
        var tooLong = capture([.video], minutesAgo: 62, length: 1_510, status: .failed, batch: UUID())
        tooLong.failure = .videoTooLong
        let batch = try #require(CaptureBatch.batches(of: [tooLong], window: 300).first)
        let header = CaptureBatchHeader(
            batch: batch,
            now: Capture.samplesReferenceDate,
            onSendNow: {},
            onResend: {}
        )
        .padding(.horizontal, Theme.cardMargin + 6)
        .frame(maxHeight: .infinity)
        .background(Theme.paper)
        .dynamicTypeSize(.accessibility5)
        assertScreenSnapshot(of: header, named: "largestFailure")
    }

    /// At the largest size, the idea's one status goes below what the header says, and Send now below that.
    @Test func largestBatchOfSeveral() throws {
        let captures = [
            capture([.picture, .picture], minutesAgo: 2),
            words("What the sign says", minutesAgo: 1),
        ]
        let batch = try #require(CaptureBatch.batches(of: captures, window: 300).first)
        let header = CaptureBatchHeader(
            batch: batch,
            now: Capture.samplesReferenceDate,
            onSendNow: {},
            onResend: {}
        )
        .padding(.horizontal, Theme.cardMargin + 6)
        .frame(maxHeight: .infinity)
        .background(Theme.paper)
        .dynamicTypeSize(.accessibility5)
        assertScreenSnapshot(of: header, named: "largestBatchOfSeveral")
    }

    /// Being uploaded: the header counts the files, and there's nothing left to tap. A note beside it reads as ever.
    @Test func uploading() {
        let uploading = UUID()
        let captures = [
            words("A note made meanwhile", minutesAgo: 1, batch: UUID()),
            capture([.picture, .picture, .picture, .picture, .video], minutesAgo: 12, batch: uploading),
            words("Five from the opening", minutesAgo: 11, batch: uploading),
        ]
        let uploads = [uploading: UploadProgress(done: 1, total: 5)]
        assertScreenSnapshot(of: listScreen(captures, uploads: uploads), named: "uploading")
        assertScreenSnapshot(of: listScreen(captures, uploads: uploads), named: "uploading-dark", appearance: .dark)
    }

    /// Each reason that's about a file, and what would help: on its own, with words, and among other files.
    @Test func failures() {
        func failed(_ captures: [Capture], _ failure: Capture.Failure) -> [Capture] {
            let batch = UUID()
            return captures.map { capture in
                var capture = capture
                capture.status = .failed
                capture.batchID = batch
                capture.failure = failure
                return capture
            }
        }
        let videoAndLocation =
            failed(
                [capture([.video], minutesAgo: 62, length: 1_510), words("The whole opening", minutesAgo: 61)],
                .videoTooLong)
            + failed([capture([.video], minutesAgo: 120)], .locationNotRemoved)
        assertScreenSnapshot(of: listScreen(videoAndLocation), named: "videoTooLongAndLocation")
        assertScreenSnapshot(
            of: listScreen(videoAndLocation), named: "videoTooLongAndLocation-dark", appearance: .dark)
        let gifAndUnreadable =
            failed([capture([.gif], minutesAgo: 60)], .mediaTooLarge)
            + failed([capture([.picture, .picture, .picture], minutesAgo: 120)], .unreadableMedia)
        assertScreenSnapshot(of: listScreen(gifAndUnreadable), named: "gifTooLargeAndUnreadable")
    }

    /// No thumbnail, or not yet: the tiles keep their places.
    @Test func withoutThumbnails() {
        let captures = [capture([.picture, .gif, .video], minutesAgo: 1)]
        assertScreenSnapshot(of: listScreen(captures) { _ in .missing }, named: "missing")
        assertScreenSnapshot(of: listScreen(captures) { _ in .missing }, named: "missing-dark", appearance: .dark)
        assertScreenSnapshot(of: listScreen(captures) { _ in .loading }, named: "loading")
    }
}

extension CaptureListMediaTests {
    /// Media whose names, and so whose pictures, follow from `minutesAgo` and their order.
    private func capture(
        _ kinds: [CaptureMedia.Kind],
        minutesAgo: Int,
        length: TimeInterval = 42,
        status: Capture.Status = .pending,
        batch: UUID? = nil
    ) -> Capture {
        // The last has no length, as when a video won't say.
        let durations: [TimeInterval?] = [length, 754, nil]
        return Capture(
            kind: .photo,
            createdAt: Capture.samplesReferenceDate.addingTimeInterval(-Double(minutesAgo) * 60),
            status: status,
            batchID: batch,
            media: kinds.enumerated().map { index, kind in
                CaptureMedia(
                    fileName: "\(minutesAgo)-\(index)",
                    kind: kind,
                    byteCount: 1,
                    duration: kind == .video ? durations[index % durations.count] : nil
                )
            }
        )
    }

    private func words(
        _ text: String,
        minutesAgo: Int,
        status: Capture.Status = .pending,
        batch: UUID? = nil
    ) -> Capture {
        Capture(
            kind: .text,
            createdAt: Capture.samplesReferenceDate.addingTimeInterval(-Double(minutesAgo) * 60),
            status: status,
            text: text,
            batchID: batch
        )
    }

    private var picturesAndWordsCaptures: [Capture] {
        let sent = UUID()
        return [
            capture([.picture, .picture, .picture], minutesAgo: 3),
            words("The new sign is up, and the light at noon is perfect for it", minutesAgo: 1),
            capture([.video], minutesAgo: 92, status: .submitted, batch: sent),
            words("How the sign was made", minutesAgo: 90, status: .submitted, batch: sent),
        ]
    }
}
