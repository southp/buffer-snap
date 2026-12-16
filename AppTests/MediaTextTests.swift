import BufferSnapCore
import Foundation
import Testing

@testable import BufferSnap

/// The words for a capture's media, which VoiceOver reads, for a video's length, and for how far an upload is.
struct MediaTextTests {
    private let english = Locale(identifier: "en_US")

    @Test(arguments: [
        ([CaptureMedia.Kind.picture], "1 picture"),
        ([.gif], "1 GIF"),
        ([.video], "1 video"),
        ([.gif, .gif], "2 GIFs"),
        ([.video, .video], "2 videos"),
        ([.video, .picture, .picture, .picture], "3 pictures, 1 video"),
        ([.video, .gif, .picture], "1 picture, 1 GIF, 1 video"),
        ([], ""),
    ])
    func saysTheKindsAndHowMany(kinds: [CaptureMedia.Kind], text: String) {
        let media = kinds.map { CaptureMedia(fileName: "a", kind: $0, byteCount: 1) }

        #expect(MediaCounts(of: media).text(locale: english) == text)
    }

    /// It names the file that's on its way, not how many have arrived.
    @Test(arguments: [
        (0, 5, "Sending 1 of 5"),
        (1, 5, "Sending 2 of 5"),
        (4, 5, "Sending 5 of 5"),
        (5, 5, "Sending 5 of 5"),
        (0, 1, "Sending…"),
        (1, 1, "Sending…"),
    ])
    func saysHowFarAnUploadIs(done: Int, total: Int, text: String) {
        #expect(String(localized: UploadProgress(done: done, total: total).title) == text)
    }

    @Test(arguments: [
        (0.4, "0:01"), (1.5, "0:02"), (42, "0:42"), (59.7, "1:00"), (754, "12:34"), (3_599.8, "1:00:00"),
        (3_753, "1:02:33"),
    ])
    func aVideosLengthReadsLikeAPlayers(seconds: TimeInterval, text: String) {
        #expect(VideoLength.text(seconds, locale: english) == text)
    }
}
