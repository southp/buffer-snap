import BufferSnapCore
import Testing

struct MediaCountsTests {
    private func counts(_ kinds: [CaptureMedia.Kind]) -> MediaCounts {
        MediaCounts(
            of: kinds.enumerated().map { index, kind in
                CaptureMedia(fileName: "\(index)", kind: kind, byteCount: 1)
            }
        )
    }

    @Test func eachKindIsCountedOnItsOwn() {
        let counts = counts([.picture, .video, .picture, .gif, .picture])

        #expect(counts.pictures == 3)
        #expect(counts.gifs == 1)
        #expect(counts.videos == 1)
        #expect(!counts.isEmpty)
    }

    @Test func noMediaIsEmpty() {
        #expect(counts([]).isEmpty)
        #expect(!counts([]).isOnlyVideos)
    }

    @Test func onlyVideosMeansNothingElse() {
        #expect(counts([.video, .video]).isOnlyVideos)
        #expect(!counts([.video, .gif]).isOnlyVideos)
        #expect(!counts([.video, .picture]).isOnlyVideos)
    }
}
