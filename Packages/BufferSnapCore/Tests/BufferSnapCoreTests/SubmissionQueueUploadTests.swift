import BufferSnapCore
import Foundation
import Testing

/// From a capture with pictures to an idea with them: the queue and the uploader together.
struct SubmissionQueueUploadTests {
    private let fixture = UploaderFixture()
    private let ideas = FakeIdeasServer()
    private var server: FakeUploadServer {
        fixture.server
    }

    private struct Setup {
        let queue: SubmissionQueue
        let uploader: BufferMediaUploader
    }

    private func makeQueue(
        store: any CaptureStore,
        auth: any AuthService = StubAuthService(hasSavedSession: true),
        window: TimeInterval = 300
    ) -> Setup {
        let uploader = fixture.makeUploader(store: store, auth: auth)
        let queue = SubmissionQueue(
            store: store,
            auth: auth,
            client: GraphQLBufferClient(transport: ideas),
            uploader: uploader,
            planner: SubmissionPlanner { window },
            clock: fixture.clock,
            jitter: { 0 }
        )
        return Setup(queue: queue, uploader: uploader)
    }

    /// Pending and not closed yet, as a share or the camera leaves it.
    private func openCapture(_ names: String..., at seconds: TimeInterval = 0) async throws -> Capture {
        var files: [CaptureMedia] = []
        for name in names {
            files.append(try await fixture.media.add(copying: URL(filePath: "/\(name)")))
        }
        let date = Date(timeIntervalSinceReferenceDate: seconds)
        return Capture(kind: .photo, createdAt: date, media: files)
    }

    @Test func picturesAndTheirWordsArriveAsOneIdea() async throws {
        let captures = [try await openCapture("b.mov", "a.jpg"), .text("What a flower", at: 1)]
        let store = InMemoryCaptureStore(seed: captures)
        let queue = makeQueue(store: store).queue

        await queue.runThroughUploads()

        let idea = FakeIdeasServer.Idea(
            text: "What a flower", organizationID: "org-1", media: ["video:b.mov/1", "image:a.jpg/1"])
        #expect(await ideas.ideas == [idea])
        #expect(await store.all().map(\.status) == [.submitted, .submitted])
    }

    /// Nobody has to ask again: the last file being in is enough.
    @Test func theIdeaGoesByItselfOnceItsLastFileIsIn() async throws {
        let store = InMemoryCaptureStore(seed: [try await openCapture("a.jpg")])
        let queue = makeQueue(store: store).queue
        await server.hold("a.jpg")

        await queue.run()
        await server.waitForHeld("a.jpg")
        #expect(await ideas.ideaRequests == 0)
        await server.release("a.jpg")

        #expect(await eventually { await store.all().map(\.status) == [.submitted] })
        #expect(await ideas.ideas.map(\.media) == [["image:a.jpg/1"]])
    }

    /// A background refresh that runs out of time stops waiting, and the upload goes on for as long as it can.
    @Test func runningOutOfTimeOnlyStopsTheWait() async throws {
        let store = InMemoryCaptureStore(seed: [try await openCapture("a.jpg")])
        let queue = makeQueue(store: store).queue
        await server.hold("a.jpg")
        let refresh = Task {
            await queue.runThroughUploads()
        }
        await server.waitForHeld("a.jpg")

        refresh.cancel()
        await refresh.value
        await server.release("a.jpg")

        #expect(await eventually { await store.all().map(\.status) == [.submitted] })
    }

    @Test func aNoteGetsPastASlowVideo() async throws {
        let video = try await openCapture("long.mov")
        let store = InMemoryCaptureStore(seed: [video, .text("Later", at: 1000)])
        let queue = makeQueue(store: store).queue
        await server.hold("long.mov")

        await queue.run()
        await server.waitForHeld("long.mov")

        #expect(await ideas.ideaTexts == ["Later"])
        #expect(await store.all().map(\.status) == [.pending, .submitted])
        #expect(await queue.uploadProgress == [video.id: UploadProgress(done: 0, total: 1)])
        await server.release("long.mov")
        #expect(await eventually { await ideas.ideaRequests == 2 })
    }

    /// The batch closed before its first upload, so what's captured meanwhile is the next idea, and a retry after a
    /// lost answer sends the same one, with the same assets.
    @Test func aBatchStaysTheSameFromItsFirstUploadOn() async throws {
        let capture = try await openCapture("a.jpg")
        let store = InMemoryCaptureStore(seed: [capture])
        let queue = makeQueue(store: store).queue
        await server.hold("a.jpg")
        await ideas.failIdeas(.responseLost)
        await queue.run()
        await server.waitForHeld("a.jpg")

        try await store.add(.text("Too late", at: 1))
        await server.release("a.jpg")
        #expect(await eventually { await ideas.ideaRequests >= 1 })
        await queue.run()

        #expect(await eventually { await ideas.ideas.count == 3 })
        #expect(await ideas.ideas.map(\.media) == [["image:a.jpg/1"], ["image:a.jpg/1"], []])
        #expect(await server.names == ["a.jpg"])
    }

    /// Nothing leaves before its window ends, and the queue knows when to wake up.
    @Test func openPicturesWaitForTheirWindow() async throws {
        let now = fixture.clock.now.timeIntervalSinceReferenceDate
        let store = InMemoryCaptureStore(seed: [try await openCapture("a.jpg", at: now)])
        let queue = makeQueue(store: store).queue

        await queue.run()

        #expect(await queue.nextWindowEnd == fixture.clock.now.addingTimeInterval(300))
        #expect(await ideas.organizationRequests == 0)
        #expect(await server.names.isEmpty)
    }

    /// Text goes on, the list gets told, and no more is asked of Buffer for the pictures.
    @Test func aMissingScopeKeepsPicturesPendingAndTextGoing() async throws {
        let store = InMemoryCaptureStore(seed: [try await openCapture("a.jpg")])
        let queue = makeQueue(store: store).queue
        var events = queue.events().makeAsyncIterator()
        await server.answer("a.jpg", with: .response(.missingScope))
        await queue.runThroughUploads()
        while let event = await events.next(), event != .signInForMediaChanged {
            #expect(event == .uploadsChanged)
        }
        #expect(await queue.needsSignInForMedia)

        try await store.add(.text("Still works", at: 1000))
        await queue.run()

        #expect(await ideas.ideaTexts == ["Still works"])
        #expect(await store.all().map(\.status) == [.pending, .submitted])
        #expect(await server.names.count == 1)
    }

    /// Buffer counts uploads and ideas apart.
    @Test func anUploadLimitDoesntHoldBackText() async throws {
        let store = InMemoryCaptureStore(seed: [try await openCapture("a.jpg")])
        let queue = makeQueue(store: store).queue
        let limited = UploadResponse(status: 429, headers: ["Retry-After": "90"])
        await server.answer("a.jpg", with: .response(limited))
        await queue.runThroughUploads()

        try await store.add(.text("Still works", at: 1000))
        await queue.run()

        #expect(await ideas.ideaTexts == ["Still works"])
        #expect(await queue.rateLimitedUntil == nil)
    }

    /// Signed in to the first account, held halfway, and confirmed for the second: every file goes again, and none of
    /// the first account's assets end up in the idea.
    @Test func afterSwitchingAccountsThePicturesArriveInTheNewOne() async throws {
        let store = InMemoryCaptureStore(seed: [try await openCapture("a.jpg", "b.jpg")])
        let setup = makeQueue(store: store)
        await server.hold("b.jpg")
        await setup.queue.run()
        await server.waitForHeld("b.jpg")
        #expect(try await eventually { try await store.assetIDs() == ["a.jpg/1", nil] })

        try await setup.queue.holdPendingCaptures()
        #expect(try await store.assetIDs() == [nil, nil])
        await setup.queue.sessionChanged()
        await ideas.setOrganizations(["org-9"])
        try await setup.queue.holdPendingCaptures()
        await setup.queue.run()
        #expect(await server.names == ["a.jpg", "b.jpg"])
        try await setup.queue.sendHeldIdeas()
        await server.release("b.jpg")

        #expect(await eventually { await ideas.ideas.count == 1 })
        let idea = FakeIdeasServer.Idea(
            text: "", organizationID: "org-9", media: ["image:a.jpg/2", "image:b.jpg/2"])
        #expect(await ideas.ideas == [idea])
    }

    /// The lookup was for the account before, so what it found mustn't be used for the next.
    @Test func aSignInDuringAPassStartsItOver() async throws {
        let capture = try await openCapture("a.jpg")
        let store = InMemoryCaptureStore(seed: [capture])
        let auth = StubAuthService(hasSavedSession: true)
        let queue = makeQueue(store: store, auth: auth).queue
        let didSwitch = Switch()
        await auth.setOnValidAccessToken { [ideas] in
            guard await didSwitch.turnOn() else {
                return
            }
            try? await queue.holdPendingCaptures()
            await queue.sessionChanged()
            await ideas.setOrganizations(["org-9"])
            try? await store.setStatus(.pending, ids: [capture.id])
        }

        await queue.runThroughUploads()

        #expect(await ideas.ideas.map(\.organizationID) == ["org-9"])
        #expect(await ideas.ideas.map(\.media) == [["image:a.jpg/1"]])
    }

    @Test func signingOutHalfwayKeepsThePicturesForTheNextSignIn() async throws {
        let store = InMemoryCaptureStore(seed: [try await openCapture("a.jpg", "b.jpg")])
        let auth = StubAuthService(hasSavedSession: true)
        let setup = makeQueue(store: store, auth: auth)
        await server.hold("b.jpg")
        await setup.queue.run()
        await server.waitForHeld("b.jpg")

        await auth.setTokenError(AuthError.notSignedIn)
        await setup.queue.sessionChanged()
        await server.release("b.jpg")
        await setup.uploader.waitUntilIdle()
        await setup.queue.run()

        #expect(await store.all().map(\.status) == [.pending])
        #expect(await ideas.ideaRequests == 0)
        #expect(await server.names.count == 2)
    }

    /// Such as after Buffer deleted the files, which it does when nothing uses them for 7 days.
    @Test func resendUploadsEverythingAgain() async throws {
        let capture = try await openCapture("a.jpg")
        let store = InMemoryCaptureStore(seed: [capture])
        let queue = makeQueue(store: store).queue
        await ideas.failIdeas(.answer(.invalidInput))
        await queue.runThroughUploads()
        #expect(await store.all().map(\.failure) == [.refused])
        #expect(try await store.assetIDs() == [nil])

        try await queue.resend(capture.id)

        #expect(await eventually { await store.all().map(\.status) == [.submitted] })
        #expect(await ideas.ideas.map(\.media) == [["image:a.jpg/2"]])
    }

    /// A failed batch that's resent while the rest of it was still uploading.
    @Test func aRefusedFileFailsTheIdeaAndResendTriesTheWholeOfIt() async throws {
        let capture = try await openCapture("a.jpg", "b.jpg")
        let store = InMemoryCaptureStore(seed: [capture])
        let queue = makeQueue(store: store).queue
        await server.hold("b.jpg")
        await server.answer("a.jpg", with: .response(UploadResponse(status: 422)))
        await queue.run()
        #expect(await eventually { await store.all().map(\.failure) == [.refusedMedia] })
        await server.waitForHeld("b.jpg")

        try await queue.resend(capture.id)
        await server.release("b.jpg")

        #expect(await eventually { await store.all().map(\.status) == [.submitted] })
        #expect(await ideas.ideas.map(\.media) == [["image:a.jpg/2", "image:b.jpg/2"]])
    }

    /// The last missing file went with its capture, so the rest can go.
    @Test func deletingTheCaptureThatsStillUploadingLetsTheRestGo() async throws {
        let video = try await openCapture("long.mov")
        let store = InMemoryCaptureStore(seed: [video, .text("The rest", at: 1)])
        let queue = makeQueue(store: store).queue
        await server.hold("long.mov")
        await queue.run()
        await server.waitForHeld("long.mov")

        await store.delete(id: video.id)
        await queue.replan()

        #expect(await eventually { await ideas.ideaTexts == ["The rest"] })
        await server.release("long.mov")
    }

    /// An account without an organization can't take pictures either, and waiting won't change that.
    @Test func withoutAnOrganizationPicturesFailLikeText() async throws {
        let store = InMemoryCaptureStore(seed: [try await openCapture("a.jpg")])
        await ideas.setOrganizations([])

        await makeQueue(store: store).queue.run()

        #expect(await store.all().map(\.failure) == [.refused])
        #expect(await server.names.isEmpty)
    }

    /// The wait is worth a lookup once, not on every pass.
    @Test func whileItUploadsAPassAsksBufferForNothing() async throws {
        let store = InMemoryCaptureStore(seed: [try await openCapture("a.jpg")])
        let queue = makeQueue(store: store).queue
        await server.hold("a.jpg")
        await queue.run()
        await server.waitForHeld("a.jpg")

        await queue.run()
        await queue.run()

        #expect(await ideas.organizationRequests == 1)
        await server.release("a.jpg")
    }
}

extension SubmissionQueue {
    /// What the app does when iOS gives it time in the background.
    func runThroughUploads() async {
        await run()
        await finishUploads(within: 18)
    }
}

/// Says yes once.
private actor Switch {
    private var isOn = false

    func turnOn() -> Bool {
        defer {
            isOn = true
        }
        return !isOn
    }
}
