import BufferSnapCore
import Foundation
import Testing

/// What the uploader builds on: Buffer's limits, and the mock that stands in for the real preparer.
struct MediaPreparerTests {
    /// Buffer's guide gives these in binary units, except for what one request can carry, which it doesn't say.
    @Test func theLimitsAreBuffers() {
        #expect(MediaSizeLimits.buffer.picture == 10_485_760)
        #expect(MediaSizeLimits.buffer.gif == 15_728_640)
        #expect(MediaSizeLimits.buffer.video == 100_000_000)
    }

    @Test func theMockHandsBackWhatItWasGivenUntilItIsDiscarded() async throws {
        let preparer = MockMediaPreparer()
        let file = URL(filePath: "/made-up/video.mov")

        let media = try await preparer.prepare(file)
        #expect(media.url == file)
        #expect(media.kind == .video)
        #expect(await preparer.prepared == [file])

        await preparer.discard(media)
        #expect(await preparer.prepared.isEmpty)
    }

    @Test func theMockFailsWhenAsked() async throws {
        let preparer = MockMediaPreparer(error: .interrupted)
        let file = URL(filePath: "/made-up/picture.jpg")

        await #expect(throws: MediaPreparationError.interrupted) {
            try await preparer.prepare(file)
        }
        await preparer.fail(with: nil)
        #expect(try await preparer.prepare(file).kind == .picture)
    }
}
