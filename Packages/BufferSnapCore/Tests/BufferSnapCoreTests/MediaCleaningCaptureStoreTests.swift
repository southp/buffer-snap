import BufferSnapCore
import Foundation
import Testing

/// The one clean-up, with real files: `docs/decisions/159-media-files.md`.
struct MediaCleaningCaptureStoreTests {
    private let fixtures: MediaFixtures
    private let media: FileMediaStore
    private let base = InMemoryCaptureStore()
    private let store: MediaCleaningCaptureStore

    init() throws {
        fixtures = try MediaFixtures()
        media = FileMediaStore(directory: fixtures.folder.appending(path: "Media Store", directoryHint: .isDirectory))
        store = MediaCleaningCaptureStore(base: base, media: media)
    }

    /// Saves a capture of `count` pictures, the way the app does.
    private func addPictures(_ count: Int = 1, at seconds: TimeInterval = 0) async throws -> Capture {
        var files: [CaptureMedia] = []
        for _ in 0..<count {
            files.append(try await media.add(copying: try fixtures.picture()))
        }
        let date = Date(timeIntervalSinceReferenceDate: seconds)
        let capture = Capture(kind: .photo, createdAt: date, media: files)
        try await store.add(capture)
        return capture
    }

    private func savedFiles() throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: media.directory.path(percentEncoded: false)))
    }

    private func allFiles(of captures: Capture...) -> Set<String> {
        Set(captures.flatMap { $0.media ?? [] }.flatMap { [$0.fileName, $0.thumbnailFileName] })
    }

    private func thumbnails(of captures: Capture...) -> Set<String> {
        Set(captures.flatMap { $0.media ?? [] }.map(\.thumbnailFileName))
    }

    @Test func deletingACaptureDeletesItsFilesAndNoOthers() async throws {
        defer { fixtures.remove() }
        let deleted = try await addPictures(2)
        let kept = try await addPictures()

        try await store.delete(id: deleted.id)

        #expect(try savedFiles() == allFiles(of: kept))
    }

    /// Buffer has the picture now, and the list still shows what was sent.
    @Test func sendingKeepsOnlyTheThumbnails() async throws {
        defer { fixtures.remove() }
        let sent = try await addPictures(2)
        let waiting = try await addPictures()

        try await store.setStatus(.submitted, ids: [sent.id])

        #expect(try savedFiles() == thumbnails(of: sent).union(allFiles(of: waiting)))
    }

    /// A failed idea may be resent, so it needs everything.
    @Test(arguments: [Capture.Failure.refused, .serverTrouble, .heldAtSignIn])
    func failingKeepsEverything(failure: Capture.Failure) async throws {
        defer { fixtures.remove() }
        let failed = try await addPictures()

        try await store.setStatus(.failed, failure: failure, ids: [failed.id])
        await store.cleanUp()

        #expect(try savedFiles() == allFiles(of: failed))
    }

    @Test func clearingWhatWasSentLeavesNothingOfIt() async throws {
        defer { fixtures.remove() }
        let sent = try await addPictures()
        let waiting = try await addPictures()
        try await store.setStatus(.submitted, ids: [sent.id])

        try await store.deleteSubmitted()

        #expect(try savedFiles() == allFiles(of: waiting))
    }

    /// The capture limit drops captures by itself, deeper down, and their thumbnails go too.
    @Test func theCaptureLimitLeavesNothingBehind() async throws {
        defer { fixtures.remove() }
        let capped = MediaCleaningCaptureStore(base: CappedCaptureStore(base: base, limit: 1), media: media)
        let older = try await addPictures(at: 0)
        let newer = try await addPictures(at: 1)

        try await capped.setStatus(.submitted, ids: [older.id])
        try await capped.setStatus(.submitted, ids: [newer.id])

        #expect(try savedFiles() == thumbnails(of: newer))
    }

    /// As the inbox does (#171): the files go in first, then the capture. Something else finishing in between mustn't
    /// take them.
    @Test func aFileWhoseCaptureIsStillToBeSavedStays() async throws {
        defer { fixtures.remove() }
        let other = try await addPictures()
        let file = try await media.add(copying: try fixtures.picture())

        try await store.delete(id: other.id)
        let capture = Capture(kind: .photo, media: [file])
        try await store.add(capture)
        await store.cleanUp()

        #expect(try savedFiles() == allFiles(of: capture))
    }

    /// A crash before the capture was saved, or before a deleted one's files went.
    @Test func atLaunchFilesNoCaptureNamesGo() async throws {
        defer { fixtures.remove() }
        let kept = try await addPictures()
        _ = try await media.add(copying: try fixtures.picture())

        let relaunched = MediaCleaningCaptureStore(base: base, media: FileMediaStore(directory: media.directory))
        await relaunched.cleanUp()

        #expect(try savedFiles() == allFiles(of: kept))
    }

    /// Without the captures, any file might be one that hasn't gone yet.
    @Test func ifTheCapturesCantBeReadNothingIsDeleted() async throws {
        defer { fixtures.remove() }
        let capture = try await addPictures()

        await MediaCleaningCaptureStore(base: UnreadableCaptureStore(), media: media).cleanUp()

        #expect(try savedFiles() == allFiles(of: capture))
    }

    /// A delete that didn't happen leaves the capture, so its files stay too.
    @Test func aDeleteThatFailsKeepsTheFiles() async throws {
        defer { fixtures.remove() }
        let capture = try await addPictures()
        let failing = MediaCleaningCaptureStore(base: ReadOnlyCaptureStore(captures: [capture]), media: media)

        await #expect(throws: TestError.self) {
            try await failing.delete(id: capture.id)
        }

        #expect(try savedFiles() == allFiles(of: capture))
    }

    /// The environment puts the clean-up in front of the store it's given, so nothing can forget it.
    @Test func theEnvironmentsStoreCleansUp() async throws {
        let mediaStore = InMemoryMediaStore()
        let environment = AppEnvironment(
            captureStore: InMemoryCaptureStore(),
            mediaStore: mediaStore,
            auth: MockAuthService(),
            bufferClient: MockBufferClient(),
            connectivity: MockConnectivityMonitor(),
            batchWindow: InMemoryBatchWindowSetting(window: BatchWindow.off)
        )
        let file = try await mediaStore.add(copying: URL(filePath: "/picture.jpg"))
        let capture = Capture(kind: .photo, media: [file])
        try await environment.captureStore.add(capture)
        await environment.cleanUpMedia()
        #expect(await mediaStore.fileURL(for: file) != nil)

        try await environment.captureStore.delete(id: capture.id)

        #expect(await mediaStore.claimedFileNames().isEmpty)
    }
}
