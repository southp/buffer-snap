import BufferSnapCore
import Foundation
import Testing

@testable import BufferSnap

/// The words for a capture's media, which VoiceOver reads, and a video's length.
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

    @Test(arguments: [
        (0.4, "0:01"), (1.5, "0:02"), (42, "0:42"), (59.7, "1:00"), (754, "12:34"), (3_599.8, "1:00:00"),
        (3_753, "1:02:33"),
    ])
    func aVideosLengthReadsLikeAPlayers(seconds: TimeInterval, text: String) {
        #expect(VideoLength.text(seconds, locale: english) == text)
    }
}
