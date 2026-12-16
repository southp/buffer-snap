import BufferSnapCore
import Foundation
import Testing

/// The uploader and the queue on uploads that go on without the app.
struct BackgroundUploadsTests {
    private let fixture = UploaderFixture()
    private let session = FakeUploadSession()
    private let folder = UploadRecordsFolder()
    private let ideas = FakeIdeasServer()

    private struct App {
        let transport: BackgroundUploadTransport
        let uploader: BufferMediaUploader
        let queue: SubmissionQueue
    }

    /// What each launch of the app does, on the same store and the same session of iOS.
    private func launch(
        _ store: any CaptureStore,
        auth: any AuthService = StubAuthService(hasSavedSession: true),
        preparer: (any MediaPreparer)? = nil
    ) -> App {
        let transport = BackgroundUploadTransport(
            session: session, records: folder.records, clock: ManualSubmissionClock())
        let uploader = fixture.makeUploader(store: store, transport: transport, auth: auth, preparer: preparer)
        let queue = SubmissionQueue(
            store: store,
            auth: auth,
            client: GraphQLBufferClient(transport: ideas),
            uploader: uploader,
            clock: fixture.clock,
            jitter: { 0 }
        )
        return App(transport: transport, uploader: uploader, queue: queue)
    }

    /// Launches the app, lets it hand over the only file in `store`, and ends it.
    private func handOverAndQuit(
        _ store: any CaptureStore,
        preparer: (any MediaPreparer)? = nil
    ) async throws -> UploadRequest {
        let app = launch(store, preparer: preparer)
        await app.queue.run()
        await session.waitForRequests(1)
        session.appEnds()
        return try #require(session.requests.first)
    }

    /// What `BufferSnapApp` does when iOS starts it for an upload that ended.
    private func wake(_ app: App) async {
        async let collecting: Void = app.transport.collectAnswers()
        session.tellEverything()
        await collecting
        await app.queue.run()
        await app.queue.finishUploads(within: 18)
    }

    /// All of it in the one wake, as the next may be hours away.
    @Test func theIdeaGoesInTheWakeThatItsLastFileBrings() async throws {
        defer { folder.remove() }
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("long.mov")])
        let upload = try await handOverAndQuit(store)
        session.end(upload.id, with: .success(.created(assetID: "asset")))

        await wake(launch(store))

        #expect(await ideas.ideas.map(\.media) == [["video:asset"]])
        #expect(await store.all().map(\.status) == [.submitted])
        #expect(session.requests.count == 1)
        #expect(await eventually { folder.names.isEmpty })
    }

    /// iOS may get to it only once the token has expired. The app finds out after a relaunch, when the token it was
    /// sent with is long forgotten.
    @Test func aTokenThatExpiredMeanwhileSendsTheFileAgainWithANewOne() async throws {
        defer { folder.remove() }
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let first = try await handOverAndQuit(store)
        session.end(first.id, with: .success(UploadResponse(status: 401)))
        let oauth = OAuthFixture()
        let app = launch(store, auth: try await oauth.makeRestoredService(lifetime: 0))

        let waking = Task {
            await wake(app)
        }
        await session.waitForRequests(2)
        let second = try #require(session.requests.last)
        session.end(second.id, with: .success(.created(assetID: "asset")))
        await waking.value

        let tokens = session.requests.map { $0.request.value(forHTTPHeaderField: "Authorization") }
        #expect(tokens.first == "Bearer stub-access-token")
        #expect(tokens.last != tokens.first)
        #expect(await store.all().map(\.status) == [.submitted])
    }

    /// The picture must not reach the account before, or leave its asset to the next.
    @Test func signingOutStopsAnUploadFromAnEarlierRun() async throws {
        defer { folder.remove() }
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let upload = try await handOverAndQuit(store)
        let app = launch(store)

        await app.queue.sessionChanged()

        #expect(session.cancelled == [upload.id])
        #expect(await app.transport.knownUploads().isEmpty)
        #expect(await store.all().map(\.status) == [.pending])
    }

    /// And if it had already ended, its answer is for the account before too.
    @Test(arguments: [true, false])
    func aHoldForASignInStopsAnUploadFromAnEarlierRun(hasEnded: Bool) async throws {
        defer { folder.remove() }
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let upload = try await handOverAndQuit(store)
        if hasEnded {
            session.end(upload.id, with: .success(.created(assetID: "of the account before")))
        }
        let app = launch(store)

        try await app.queue.holdPendingCaptures()
        session.tellEverything()
        await app.queue.sessionChanged()
        try await app.queue.sendHeldIdeas()
        await session.waitForRequests(2)
        let again = try #require(session.requests.last)
        session.end(again.id, with: .success(.created(assetID: "asset")))

        #expect(await eventually { await ideas.ideas.map(\.media) == [["image:asset"]] })
        #expect(session.cancelled.contains(upload.id))
    }

    /// iOS reads it for as long as the upload takes, whether the app runs or not.
    @Test func theCopyStaysUntilItsUploadHasEnded() async throws {
        let files = try MediaFixtures()
        defer {
            files.remove()
            folder.remove()
        }
        let file = try await fixture.media.add(copying: try files.picture())
        let store = InMemoryCaptureStore(seed: [Capture(kind: .photo, batchID: fixture.batch, media: [file])])
        let preparer = FileMediaPreparer(directory: files.folder.appending(path: "copies"))
        let upload = try await handOverAndQuit(store, preparer: preparer)

        let app = launch(store, preparer: preparer)
        await app.uploader.recheck()
        await app.uploader.waitUntilIdle()
        #expect(FileManager.default.isReadableFile(atPath: upload.file.path))

        session.end(upload.id, with: .success(.created(assetID: "asset")))
        await wake(app)
        #expect(await store.all().map(\.status) == [.submitted])
        #expect(await eventually { !FileManager.default.fileExists(atPath: upload.file.path) })
    }

    /// A long video goes on without the app, so there's no point in staying awake for it.
    @Test func theWaitForALongUploadEnds() async throws {
        defer { folder.remove() }
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("long.mov")])
        let app = launch(store)
        await app.queue.run()
        await session.waitForRequests(1)

        let finishing = Task {
            await app.queue.finishUploads(within: 18)
        }
        #expect(await fixture.clock.waitForSleep(number: 1) == 18)
        fixture.clock.finishLatestSleep()
        await finishing.value

        #expect(session.cancelled.isEmpty)
        #expect(await store.all().map(\.status) == [.pending])
        #expect(await app.transport.knownUploads().count == 1)
    }

    /// One that's cut off halfway can end up in Buffer twice: the app returns only once it's through.
    @Test func anIdeaThatsOnItsWayIsWaitedForEvenWhenTimeIsUp() async throws {
        defer { folder.remove() }
        let store = InMemoryCaptureStore(seed: [
            try await fixture.capture("a.jpg"), try await fixture.capture("long.mov", at: 1, batch: UUID()),
        ])
        let app = launch(store)
        await ideas.holdNextIdea()
        await app.queue.run()
        await session.waitForRequests(2)
        let picture = try #require(session.requests.first { $0.file.lastPathComponent == "a.jpg" })
        session.end(picture.id, with: .success(.created(assetID: "asset")))
        await ideas.waitForHeldIdea()

        let finishing = Task {
            await app.queue.finishUploads(within: 18)
            return await store.all().map(\.status)
        }
        _ = await fixture.clock.waitForSleep(number: 1)
        fixture.clock.finishLatestSleep()
        await ideas.releaseIdea()

        #expect(await finishing.value == [.submitted, .pending])
    }
}
