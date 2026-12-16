import BufferSnapCore
import Foundation
import Testing

/// What the uploader does when something gets in between: the app ending, a sign-in, or iOS stopping it.
struct MediaUploaderInterruptionTests {
    private let fixture = UploaderFixture()
    private var server: FakeUploadServer {
        fixture.server
    }

    private func upload(_ uploader: BufferMediaUploader) async {
        await uploader.upload([fixture.batch], organizationID: "org-1")
        await uploader.waitUntilIdle()
    }

    // MARK: - Relaunches

    /// The uploads of an ordinary session end with the app. What Buffer has confirmed doesn't go again.
    @Test func afterARelaunchOnlyWhatsMissingIsUploaded() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg", "b.jpg")])
        await server.hold("b.jpg")
        let before = fixture.makeUploader(store: store)
        await before.upload([fixture.batch], organizationID: "org-1")
        await server.waitForHeld("b.jpg")
        #expect(try await eventually { try await store.assetIDs() == ["a.jpg/1", nil] })

        await upload(fixture.makeUploader(store: store))

        #expect(await server.names == ["a.jpg", "b.jpg", "b.jpg"])
        #expect(try await store.assetIDs() == ["a.jpg/1", "b.jpg/2"])
        // Nobody waits for that one any more.
        await server.release("b.jpg")
        await before.waitUntilIdle()
        #expect(try await store.assetIDs() == ["a.jpg/1", "b.jpg/2"])
    }

    /// A capture whose file went as `id` in an earlier run of the app, on a transport that outlives it.
    private func sentBeforeARelaunch(
        _ name: String,
        as id: UUID,
        on transport: any UploadTransport
    ) async throws -> InMemoryCaptureStore {
        var capture = try await fixture.capture(name)
        capture.media?[0].uploadID = id
        capture.media?[0].uploadedKind = .gif
        let request = URLRequest(url: URL(filePath: "/"))
        try await transport.start(UploadRequest(id: id, request: request, file: URL(filePath: "/\(name)")))
        return InMemoryCaptureStore(seed: [capture])
    }

    @Test func anUploadThatFinishedWithoutTheAppIsntStartedAgain() async throws {
        let id = UUID()
        let transport = fixture.makeTransport()
        let store = try await sentBeforeARelaunch("a.jpg", as: id, on: transport)
        _ = try await transport.response(to: id)

        await upload(fixture.makeUploader(store: store, transport: transport))

        #expect(await server.names == ["a.jpg"])
        #expect(try await store.assetIDs() == ["a.jpg/1"])
        #expect(await store.all().first?.media?.first?.uploadedKind == .gif)
        #expect(await transport.knownUploads().isEmpty)
    }

    @Test func anUploadThatsStillGoingAfterARelaunchIsWaitedFor() async throws {
        let transport = fixture.makeTransport()
        await server.hold("a.jpg")
        let store = try await sentBeforeARelaunch("a.jpg", as: UUID(), on: transport)
        await server.waitForHeld("a.jpg")
        let uploader = fixture.makeUploader(store: store, transport: transport)

        await uploader.upload([fixture.batch], organizationID: "org-1")
        #expect(await eventually { await uploader.progress == [fixture.batch: UploadProgress(done: 0, total: 1)] })
        await server.release("a.jpg")
        await uploader.waitUntilIdle()

        #expect(await server.names == ["a.jpg"])
        #expect(try await store.assetIDs() == ["a.jpg/1"])
    }

    /// At launch, before the queue asks for anything: the capture was deleted or resent after the app had ended.
    @Test func anUploadFromBeforeARelaunchThatNothingWaitsForIsStopped() async throws {
        let transport = fixture.makeTransport()
        _ = try await sentBeforeARelaunch("a.jpg", as: UUID(), on: transport)
        let uploader = fixture.makeUploader(store: InMemoryCaptureStore(), transport: transport)

        await uploader.recheck()
        await uploader.waitUntilIdle()

        #expect(await transport.knownUploads().isEmpty)
    }

    /// The copy it sends from has to stay, too.
    @Test func atLaunchAnUploadThatsStillWantedIsLeftAlone() async throws {
        let transport = fixture.makeTransport()
        let store = try await sentBeforeARelaunch("a.jpg", as: UUID(), on: transport)
        let leftOver = URL(filePath: "/copy.jpg")
        _ = try await fixture.preparer.prepare(leftOver)
        let uploader = fixture.makeUploader(store: store, transport: transport)

        await uploader.recheck()
        await uploader.waitUntilIdle()

        #expect(await transport.knownUploads().count == 1)
        #expect(await fixture.preparer.prepared == [leftOver])
    }

    @Test func copiesThatACrashLeftAreDeletedAtLaunch() async throws {
        _ = try await fixture.preparer.prepare(URL(filePath: "/copy.jpg"))
        let uploader = fixture.makeUploader(store: InMemoryCaptureStore())

        await uploader.recheck()
        await uploader.waitUntilIdle()

        #expect(await fixture.preparer.prepared.isEmpty)
    }

    // MARK: - Sign-ins

    /// The race that matters: the answer is on its way while the captures are held, and it comes once they're waiting
    /// again, for another account. That account would be refused the asset.
    @Test func anAnswerFromBeforeAHoldIsNeverSaved() async throws {
        let capture = try await fixture.capture("a.jpg")
        let store = InMemoryCaptureStore(seed: [capture])
        let uploader = fixture.makeUploader(store: store)
        await server.hold("a.jpg")
        await uploader.upload([fixture.batch], organizationID: "org-1")
        await server.waitForHeld("a.jpg")

        await store.setStatus(.failed, failure: .heldAtSignIn, ids: [capture.id])
        await uploader.cancelAll()
        await uploader.sessionChanged()
        try await store.setStatus(.pending, ids: [capture.id])
        await uploader.upload([fixture.batch], organizationID: "org-2")
        #expect(try await eventually { try await store.assetIDs() == ["a.jpg/2"] })
        await server.release("a.jpg")
        await uploader.waitUntilIdle()

        #expect(try await store.assetIDs() == ["a.jpg/2"])
        let organizations = await server.requests.compactMap {
            $0.request.value(forHTTPHeaderField: "Upload-Metadata")?.split(separator: " ").last
        }
        #expect(organizations == ["b3JnLTE=", "b3JnLTI="])
    }

    @Test func signingOutStopsEverythingAndKeepsThePicturesPending() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg", "b.jpg")])
        let transport = fixture.makeTransport()
        let uploader = fixture.makeUploader(store: store, transport: transport)
        await server.hold("b.jpg")
        await uploader.upload([fixture.batch], organizationID: "org-1")
        await server.waitForHeld("b.jpg")
        #expect(try await eventually { try await store.assetIDs() == ["a.jpg/1", nil] })

        await uploader.sessionChanged()
        #expect(await transport.knownUploads().isEmpty)
        await server.release("b.jpg")
        await uploader.waitUntilIdle()

        #expect(await store.all().map(\.status) == [.pending])
        #expect(try await store.assetIDs() == ["a.jpg/1", nil])
        #expect(await uploader.progress.isEmpty)
        #expect(await fixture.preparer.prepared.isEmpty)
    }

    @Test func aSessionThatEndedIsReportedAndEverythingWaits() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let auth = StubAuthService(tokenError: AuthError.sessionExpired)
        let uploader = fixture.makeUploader(store: store, auth: auth)
        var events = uploader.events().makeAsyncIterator()

        await upload(uploader)

        while let event = await events.next(), event != .sessionLost {
            #expect(event == .progressChanged)
        }
        #expect(await server.names.isEmpty)
        #expect(await store.all().map(\.status) == [.pending])
        #expect(await uploader.canStart([fixture.batch]))
    }

    // MARK: - Preparing

    @Test func aFileThatCantBePreparedFailsTheIdeaWithItsReason() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.mov")])
        await fixture.preparer.fail(with: .failed(.videoTooLong))

        await upload(fixture.makeUploader(store: store))

        #expect(await server.names.isEmpty)
        #expect(await store.all().map(\.failure) == [.videoTooLong])
    }

    /// Nothing is wrong with the file, so it stays pending. As it may be for lack of memory, it's tried less and less
    /// often, whoever asks.
    @Test func aFileThatIOSInterruptsWaitsWhoeverAsks() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.mov")])
        let uploader = fixture.makeUploader(store: store)
        await fixture.preparer.fail(with: .interrupted)

        await upload(uploader)
        #expect(await uploader.canStart([fixture.batch]) == false)
        #expect(await fixture.clock.waitForSleep(number: 1) == 5)
        fixture.clock.finishLatestSleep()
        #expect(await fixture.clock.waitForSleep(number: 2) == 10)
        await fixture.preparer.fail(with: nil)
        await upload(uploader)

        #expect(await server.names.isEmpty)
        #expect(await store.all().map(\.status) == [.pending])
        fixture.clock.finishLatestSleep()
        #expect(try await eventually { try await store.assetIDs() == ["a.mov/1"] })
    }

    @Test func aFileThatsGoneFailsTheIdea() async throws {
        let capture = try await fixture.capture("a.jpg")
        let store = InMemoryCaptureStore(seed: [capture])
        await fixture.media.remove(Set((capture.media ?? []).map(\.fileName)))

        await upload(fixture.makeUploader(store: store))

        #expect(await store.all().map(\.failure) == [.unreadableMedia])
    }

    /// Compressing a long video for every lost connection would take minutes each time. But iOS may have deleted the
    /// copy, and then there has to be a new one.
    @Test(arguments: [true, false])
    func aCopyIsMadeAgainOnlyIfItsGone(isGone: Bool) async throws {
        let files = try MediaFixtures()
        defer {
            files.remove()
        }
        let file = try await fixture.media.add(copying: try files.picture())
        let capture = Capture(kind: .photo, batchID: fixture.batch, media: [file])
        let store = InMemoryCaptureStore(seed: [capture])
        let copies = files.folder.appending(path: "copies")
        let uploader = fixture.makeUploader(store: store, preparer: FileMediaPreparer(directory: copies))
        await server.answer("media.jpeg", with: .noConnection)
        await upload(uploader)
        if isGone {
            try FileManager.default.removeItem(at: copies)
        }

        await upload(uploader)

        let sent = await server.requests.map(\.file)
        #expect(sent.count == 2)
        #expect((sent.first == sent.last) == !isGone)
        #expect(try await store.assetIDs() == ["media.jpeg/2"])
    }

    /// Buffer has the file. Sending a long video again because the iPhone was full for a moment would be a waste.
    @Test func anAnswerThatCantBeSavedIsAskedForAgain() async throws {
        let store = FlakyUploadsCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let uploader = fixture.makeUploader(store: store)
        await store.failAnswers(true)
        await upload(uploader)
        #expect(await store.all().map(\.status) == [.pending])
        await store.failAnswers(false)

        await upload(uploader)

        #expect(await server.names == ["a.jpg"])
        #expect(try await store.assetIDs() == ["a.jpg/1"])
    }
}

/// A `CaptureStore` over an in-memory one that can't save the answer to an upload while a test says so.
private actor FlakyUploadsCaptureStore: CaptureStore {
    private let base: InMemoryCaptureStore
    private var isFailing = false

    init(seed: [Capture]) {
        base = InMemoryCaptureStore(seed: seed)
    }

    func failAnswers(_ isFailing: Bool) {
        self.isFailing = isFailing
    }

    func all() async -> [Capture] {
        await base.all()
    }

    func add(_ captures: [Capture]) async {
        await base.add(captures)
    }

    func delete(id: Capture.ID) async {
        await base.delete(id: id)
    }

    func deleteSubmitted() async {
        await base.deleteSubmitted()
    }

    func setStatus(_ status: Capture.Status, failure: Capture.Failure?, ids: Set<Capture.ID>) async {
        await base.setStatus(status, failure: failure, ids: ids)
    }

    func assignBatches(_ batchIDs: [Capture.ID: Capture.BatchID]) async {
        await base.assignBatches(batchIDs)
    }

    func record(_ change: UploadChange) async throws -> Bool {
        if isFailing, case .finished = change {
            throw TestError()
        }
        return await base.record(change)
    }
}
