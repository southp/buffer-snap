import BufferSnapCore
import Foundation
import Testing

/// Taking in the inbox when nothing crashes. `MediaIntakeCrashTests` has the rest.
struct MediaIntakeTests {
    private let fixture: MediaIntakeFixture

    init() throws {
        fixture = try MediaIntakeFixture()
    }

    @Test func aShareBecomesOneCapture() async throws {
        defer { fixture.files.remove() }
        let completed = fixture.now - 120
        try await fixture.share(contents(3), completedAt: completed)
        let app = fixture.launch()

        #expect(await app.intake.takeIn())

        let capture = try #require(try await fixture.captures.all().first)
        #expect(capture.kind == .photo)
        #expect(capture.status == .pending)
        #expect(capture.batchID == nil)
        // When it was shared, not when the app got to it.
        #expect(capture.createdAt == completed)
        #expect(try await fixture.savedContents() == [contents(3)])
        #expect(try fixture.inboxFolders().isEmpty)
    }

    @Test func thereIsNothingLeftForASecondTime() async throws {
        defer { fixture.files.remove() }
        try await fixture.share(contents(3))
        let app = fixture.launch()
        await app.intake.takeIn()

        #expect(await app.intake.takeIn() == false)

        #expect(try await fixture.savedContents() == [contents(3)])
    }

    /// Launch, foreground, a background refresh and the queue can all ask at once.
    @Test func manyCallsAtOnceGiveOneCapture() async throws {
        defer { fixture.files.remove() }
        try await fixture.share(contents(14))
        let app = fixture.launch()

        let saves = await withTaskGroup(of: Bool.self) { group in
            for _ in 1...20 {
                group.addTask {
                    await app.intake.takeIn()
                }
            }
            return await group.reduce(into: 0) { $0 += $1 ? 1 : 0 }
        }

        #expect(saves == 1)
        #expect(try await fixture.savedContents() == [contents(10), ["a11", "a12", "a13", "a14"]])
    }

    /// The pass under way has already looked in the inbox, so joining it would miss the new share.
    @Test func aShareMadeDuringAPassIsInTheStoreOnceItsOwnCallReturns() async throws {
        defer { fixture.files.remove() }
        let store = HookedCaptureStore()
        let media = InMemoryMediaStore()
        let intake = MediaIntake(
            inbox: fixture.extensionInbox,
            captures: MediaCleaningCaptureStore(base: store, media: media),
            media: media,
            now: { [fixture] in fixture.now }
        )
        let (second, continuation) = AsyncStream.makeStream(of: Task<Int, any Error>.self)
        await store.setOnAdd { [fixture] in
            await store.setOnAdd {}
            _ = try? await fixture.share(contents(2, "b"))
            continuation.yield(
                Task {
                    await intake.takeIn()
                    return try await store.all().count
                })
        }
        try await fixture.share(contents(1, "a"))

        await intake.takeIn()

        for await call in second {
            #expect(try await call.value == 2)
            break
        }
    }

    @Test(arguments: [(1, [1]), (10, [10]), (11, [10, 1]), (14, [10, 4]), (30, [10, 10, 10])])
    func moreFilesThanAnIdeaHoldsBecomeSeveralCaptures(shared: Int, parts: [Int]) async throws {
        defer { fixture.files.remove() }
        try await fixture.share(contents(shared))

        await fixture.launch().intake.takeIn()

        let saved = try await fixture.savedContents()
        #expect(saved.map(\.count) == parts)
        #expect(Array(saved.joined()) == contents(shared))
        #expect(try await Set(fixture.captures.all().map(\.id)).count == parts.count)
    }

    /// The batching rules see the parts as captures made together. They must neither join them nor turn them around,
    /// and whatever's said just before or after still goes along.
    @Test func thePartsStayTheirOwnIdeasNextToWhatWasDictated() async throws {
        defer { fixture.files.remove() }
        let before = Capture(kind: .text, createdAt: fixture.now - 60, text: "Before")
        let after = Capture(kind: .text, createdAt: fixture.now + 60, text: "After")
        try await fixture.captures.add([after, before])
        try await fixture.share(contents(24))

        await fixture.launch().intake.takeIn()

        let captures = try await fixture.captures.all()
        let parts = captures.filter { $0.kind == .photo }.sorted { $0.createdAt < $1.createdAt }
        for order in [captures, captures.reversed()] {
            let batches = CaptureBatch.batches(of: order, window: 300)
            #expect(
                batches.map { $0.captures.map(\.id) } == [
                    [before.id, parts[0].id], [parts[1].id], [parts[2].id, after.id],
                ])
            #expect(batches.map(\.media.count) == [10, 10, 4])
        }
        #expect(try await fixture.savedContents().joined().elementsEqual(contents(24)))
    }

    /// "Done" with no shots, or a share that had nothing in it.
    @Test func anEmptyEntryGivesNoCaptureAndGoes() async throws {
        defer { fixture.files.remove() }
        try await fixture.share([])
        let app = fixture.launch()

        #expect(await app.intake.takeIn() == false)

        #expect(try await fixture.captures.all().isEmpty)
        #expect(try fixture.inboxFolders().isEmpty)
    }

    /// Such as with a full iPhone. The share stays in the inbox, and the copies made for nothing don't pile up.
    @Test func ifTheCapturesCantBeSavedTheShareWaits() async throws {
        defer { fixture.files.remove() }
        try await fixture.share(contents(2))
        let media = FileMediaStore(directory: fixture.files.folder.appending(path: "Media"))
        let failing = MediaIntake(
            inbox: fixture.extensionInbox,
            captures: MediaCleaningCaptureStore(base: ReadOnlyCaptureStore(captures: []), media: media),
            media: media
        )

        #expect(await failing.takeIn() == false)

        #expect(try fixture.savedFileCount() == 0)
        await fixture.launch().intake.takeIn()
        #expect(try await fixture.savedContents() == [contents(2)])
    }

    /// Without the captures, nobody can tell which shares were saved already.
    @Test func ifTheCapturesCantBeReadNothingIsTakenIn() async throws {
        defer { fixture.files.remove() }
        try await fixture.share(contents(2))
        let media = InMemoryMediaStore()
        let failing = MediaIntake(
            inbox: fixture.extensionInbox,
            captures: MediaCleaningCaptureStore(base: UnreadableCaptureStore(), media: media),
            media: media
        )

        #expect(await failing.takeIn() == false)

        #expect(try fixture.inboxFolders().count == 1)
    }

    /// The share is saved but can't be deleted. By the next try someone has deleted its capture, and it stays gone.
    @Test func aCaptureDeletedBeforeItsEntryIsDoesntComeBack() async throws {
        defer { fixture.files.remove() }
        try await fixture.share(contents(1))
        let store = InMemoryCaptureStore()
        let media = InMemoryMediaStore()
        let inbox = InboxThatKeepsEntries(base: fixture.extensionInbox)
        let intake = MediaIntake(
            inbox: inbox, captures: MediaCleaningCaptureStore(base: store, media: media), media: media)
        #expect(await intake.takeIn())
        let id = try #require(await store.all().first?.id)
        await store.delete(id: id)

        #expect(await intake.takeIn() == false)
        await inbox.allowRemoving()
        #expect(await intake.takeIn() == false)

        #expect(await store.all().isEmpty)
        #expect(try fixture.inboxFolders().isEmpty)
    }
}

/// A `MediaInbox` whose entries can't be deleted until a test says so.
private actor InboxThatKeepsEntries: MediaInbox {
    private let base: any MediaInbox
    private var canRemove = false

    init(base: any MediaInbox) {
        self.base = base
    }

    func allowRemoving() {
        canRemove = true
    }

    func start(from source: MediaSource, at date: Date) async throws -> any MediaInboxWriter {
        try await base.start(from: source, at: date)
    }

    func closeReady(at now: Date) async throws -> [InboxEntry] {
        try await base.closeReady(at: now)
    }

    func remove(_ id: InboxEntry.ID) async throws {
        guard canRemove else {
            throw TestError()
        }
        try await base.remove(id)
    }
}
