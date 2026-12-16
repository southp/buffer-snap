import AVFoundation
import BufferSnapCore
import Foundation
import Testing

/// Videos on their way to Buffer, with real files, each copy read back from disk.
struct VideoFilePreparationTests {
    private let fixtures: MediaFixtures

    init() throws {
        fixtures = try MediaFixtures()
    }

    private var copies: URL {
        fixtures.folder.appending(path: "Prepared", directoryHint: .isDirectory)
    }

    private func preparer(
        video: Int = MediaSizeLimits.buffer.video,
        exporter: any VideoExporter = AVVideoExporter()
    ) -> FileMediaPreparer {
        FileMediaPreparer(
            directory: copies,
            limits: MediaSizeLimits(picture: 1, gif: 1, video: video),
            videoExporter: exporter
        )
    }

    private func leftovers() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: copies.path())
    }

    // MARK: Location

    @Test(arguments: ["IMG_0001.mov", "video.mp4"])
    func aVideoThatFitsLosesItsLocationAndNothingElse(name: String) async throws {
        defer { fixtures.remove() }
        // An MP4 has no room for the two that QuickTime adds.
        let places: [VideoLocationPlace] = name.hasSuffix("mp4") ? [.file] : VideoLocationPlace.allCases
        let original = try await fixtures.cameraVideo(name, places: places)
        let before = try await VideoReading(original)

        let media = try await preparer().prepare(original)

        let after = try await VideoReading(media.url)
        #expect(media.kind == .video)
        #expect(media.url.pathExtension == original.pathExtension)
        #expect(after.metadata.isEmpty)
        #expect(after.tracks.sorted { $0.rawValue < $1.rawValue } == [.audio, .video])
        #expect(after.frames == before.frames)
        #expect(after.codec == before.codec)
        #expect(after.transform == before.transform)
        #expect(abs(after.seconds - before.seconds) < 0.1)
        let bytes = try Data(contentsOf: media.url)
        #expect(!bytes.contains("48.8584"))
        #expect(!bytes.contains("location"))
        #expect(!bytes.contains("loci"))
    }

    /// Each of these is a file that says where it was filmed, from an export that claims to have worked.
    @Test(arguments: VideoLocationPlace.allCases)
    func aVideoThatStillHasItsLocationIsNeverReturned(place: VideoLocationPlace) async throws {
        defer { fixtures.remove() }
        let original = try await fixtures.cameraVideo(places: [place])

        await #expect(throws: MediaPreparationError.failed(.locationNotRemoved)) {
            try await preparer(exporter: KeepingVideoExporter()).prepare(original)
        }
        #expect(try leftovers().isEmpty)
    }

    @Test func anMP4ThatStillHasItsLocationIsNeverReturned() async throws {
        defer { fixtures.remove() }
        let original = try await fixtures.cameraVideo("video.mp4", places: [.file])

        await #expect(throws: MediaPreparationError.failed(.locationNotRemoved)) {
            try await preparer(exporter: KeepingVideoExporter()).prepare(original)
        }
    }

    /// So the two above fail for the location, and not because of the stand-in.
    @Test func aVideoThatNeverHadALocationPasses() async throws {
        defer { fixtures.remove() }
        let original = try await fixtures.cameraVideo(places: [])

        let media = try await preparer(exporter: KeepingVideoExporter()).prepare(original)

        #expect(try Data(contentsOf: media.url) == Data(contentsOf: original))
    }

    // MARK: Size

    @Test func aVideoOverTheLimitIsCompressedToFit() async throws {
        defer { fixtures.remove() }
        let original = try await fixtures.cameraVideo(seconds: 4, isDetailed: true)
        let limit = 1_500_000
        try #require(try Data(contentsOf: original).count > limit)

        let media = try await preparer(video: limit).prepare(original)

        let after = try await VideoReading(media.url)
        #expect(media.byteCount <= limit)
        #expect(try Data(contentsOf: media.url).count == media.byteCount)
        #expect(abs(after.seconds - 4) < 0.2)
        #expect(after.metadata.isEmpty)
        #expect(after.tracks.count == 2)
        #expect(try !Data(contentsOf: media.url).contains("48.8584"))
    }

    /// Too long to look good in the space there is, so it fails before spending minutes on it.
    @Test func aVideoThatIsTooLongFailsAndStaysAsItIs() async throws {
        defer { fixtures.remove() }
        let original = try await fixtures.cameraVideo(isDetailed: true)
        let before = try Data(contentsOf: original)

        await #expect(throws: MediaPreparationError.failed(.videoTooLong)) {
            try await preparer(video: 100_000).prepare(original)
        }
        #expect(try Data(contentsOf: original) == before)
        #expect(try leftovers().isEmpty)
    }

    @Test func aVideoThatIsStillTooLargeCompressedFails() async throws {
        defer { fixtures.remove() }
        let original = try await fixtures.cameraVideo(places: [], isDetailed: true)

        await #expect(throws: MediaPreparationError.failed(.videoTooLong)) {
            try await preparer(video: 1_000_000, exporter: KeepingVideoExporter()).prepare(original)
        }
    }

    @Test func aVideoIsNeverCutShortToFit() async throws {
        defer { fixtures.remove() }
        let original = try await fixtures.cameraVideo(seconds: 4, isDetailed: true)
        let exporter = FixedVideoExporter(video: try await fixtures.cameraVideo("short.mov", places: [], seconds: 1))

        await #expect(throws: MediaPreparationError.failed(.videoTooLong)) {
            try await preparer(video: 1_500_000, exporter: exporter).prepare(original)
        }
    }

    // MARK: Being stopped

    /// The first is what iOS says when the app leaves the screen. The names for some of these exist only on iOS.
    @Test(arguments: [
        NSError(domain: AVFoundationErrorDomain, code: -11847),
        NSError(
            domain: AVFoundationErrorDomain, code: AVError.unknown.rawValue,
            userInfo: [NSUnderlyingErrorKey: NSError(domain: AVFoundationErrorDomain, code: -11819)]),
        NSError(domain: NSCocoaErrorDomain, code: CocoaError.fileWriteOutOfSpace.rawValue),
    ])
    func aVideoThatIOSStopsStartsAgainLater(error: NSError) async throws {
        defer { fixtures.remove() }
        let original = try await fixtures.cameraVideo()

        await #expect(throws: MediaPreparationError.interrupted) {
            try await preparer(exporter: StoppedVideoExporter(error: error)).prepare(original)
        }
        #expect(try leftovers().isEmpty)

        let media = try await preparer().prepare(original)
        #expect(try await VideoReading(media.url).metadata.isEmpty)
    }

    @Test func anyOtherErrorFailsTheVideo() async throws {
        defer { fixtures.remove() }
        let original = try await fixtures.cameraVideo()
        let error = NSError(domain: AVFoundationErrorDomain, code: AVError.decodeFailed.rawValue)

        await #expect(throws: MediaPreparationError.failed(.unreadableMedia)) {
            try await preparer(exporter: StoppedVideoExporter(error: error)).prepare(original)
        }
    }

    @Test func cancellingLeavesNothingBehind() async throws {
        defer { fixtures.remove() }
        let original = try await fixtures.cameraVideo(seconds: 4, isDetailed: true)
        let preparer = preparer(video: 1_500_000)

        let task = Task { try await preparer.prepare(original) }
        try await Task.sleep(for: .milliseconds(20))
        task.cancel()

        await #expect(throws: CancellationError.self) {
            try await task.value
        }
        #expect(try leftovers().isEmpty)
    }
}
