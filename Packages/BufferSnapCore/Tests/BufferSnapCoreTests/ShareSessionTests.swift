import BufferSnapCore
import Foundation
import Synchronization
import Testing

/// What a share says, next to what's really in the inbox for the app to take in.
@MainActor
struct ShareSessionTests {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000_000)
    private let inbox = InMemoryMediaInbox()

    private func session(
        _ items: [any SharedItem],
        failing failure: WriterFailure? = nil,
        wait: @escaping @Sendable () async throws -> Void = { try await Task.sleep(for: .seconds(60)) }
    ) -> ShareSession {
        let inbox = inbox
        let start = start
        return ShareSession(
            items: items, inbox: { FailingInbox(base: inbox, failure: failure) }, now: { start }, wait: wait)
    }

    /// The names of what the app would take in right now.
    private func takenIn() async -> [[String]] {
        await inbox.closeReady(at: start).map { $0.files.map { $0.url.lastPathComponent } }
    }

    @Test func everythingIsSavedInTheOrderItWasSelected() async {
        let names = (1...30).map { "\($0).jpg" }
        let session = session(names.map { FakeItem($0) })

        await session.run()

        #expect(session.phase == .saved(count: 30))
        #expect(session.phase.hasSaved)
        #expect(await takenIn() == [names])
    }

    /// Never two at once, as each can be a large video.
    @Test func oneItemIsSavedAfterTheOther() async {
        var phases: [ShareSession.Phase] = []
        var session: ShareSession?
        let items = (1...3).map { number in
            FakeItem("\(number).jpg") { phases.append(session?.phase ?? .cancelled) }
        }
        session = self.session(items)

        await session?.run()

        #expect(phases == (1...3).map { .saving(number: $0, total: 3) })
    }

    @Test func oneThatFailsDoesntTakeTheOthersAlong() async {
        let session = session([FakeItem("1.jpg"), FakeItem(.notAvailable), FakeItem("3.jpg")])

        await session.run()

        #expect(session.phase == .savedSome(saved: 2, total: 3, missing: [2...2], .notAvailable))
        #expect(session.phase.hasSaved)
        #expect(await takenIn() == [["1.jpg", "3.jpg"]])
    }

    /// The rest may have to download first, only to find no room.
    @Test func aFullIPhoneEndsTheShare() async {
        var wasAsked = false
        let session = session([
            FakeItem("1.jpg"), FakeItem(.unreadable), FakeItem(.iPhoneFull), FakeItem("4.jpg") { wasAsked = true },
        ])

        await session.run()

        #expect(session.phase == .savedSome(saved: 1, total: 4, missing: [2...4], .iPhoneFull))
        #expect(!wasAsked)
        #expect(await takenIn() == [["1.jpg"]])
    }

    @Test(arguments: [ShareProblem.iPhoneFull, .notAvailable, .unreadable, .other])
    func withNothingSavedNothingIsTakenIn(problem: ShareProblem) async {
        let session = session([FakeItem(problem)])

        await session.run()

        #expect(session.phase == .notSaved(total: 1, problem))
        #expect(!session.phase.hasSaved)
        #expect(await takenIn().joined().isEmpty)
    }

    @Test func withNothingToSaveItSaysSo() async {
        let session = session([])

        await session.run()

        #expect(session.phase == .notSaved(total: 0, .unreadable))
    }

    @Test func withoutAnInboxNothingIsSaved() async {
        let session = ShareSession(items: [FakeItem("1.jpg")], inbox: { throw CocoaError(.fileNoSuchFile) })

        await session.run()

        #expect(session.phase == .notSaved(total: 1, .other))
    }

    @Test func aShareThatCantEvenStartSaysWhy() async {
        let session = session([FakeItem("1.jpg")], failing: WriterFailure(step: .start))

        await session.run()

        #expect(session.phase == .notSaved(total: 1, .iPhoneFull))
    }

    /// The files are all there, but the app wouldn't know for an hour. Better to take them back than to say "Saved".
    @Test func aShareThatCantBeCompletedIsTakenBack() async {
        let session = session(
            [FakeItem("1.jpg"), FakeItem("2.jpg")], failing: WriterFailure(step: .complete, times: 2))

        await session.run()

        #expect(session.phase == .notSaved(total: 2, .iPhoneFull))
        #expect(await takenIn().joined().isEmpty)
    }

    @Test func completingIsTriedTwice() async {
        let session = session([FakeItem("1.jpg")], failing: WriterFailure(step: .complete, times: 1))

        await session.run()

        #expect(session.phase == .saved(count: 1))
        #expect(await takenIn() == [["1.jpg"]])
    }

    /// Such as when the app closed the entry because an hour had passed: then it has the files.
    @Test func ifNothingCanBeTakenBackItDoesntClaimToKnow() async {
        let session = session([FakeItem("1.jpg")], failing: WriterFailure(step: .completeAndRemove, times: 9))

        await session.run()

        #expect(session.phase == .notSaved(total: 1, .unclear))
    }

    @Test func cancellingTakesEverythingBack() async {
        var session: ShareSession?
        var wasAsked = false
        session = self.session([
            FakeItem("1.jpg"), FakeItem("2.jpg") { session?.cancel() }, FakeItem("3.jpg") { wasAsked = true },
        ])

        await session?.run()

        #expect(session?.phase == .cancelled)
        #expect(session?.phase.hasSaved == false)
        #expect(!wasAsked)
        #expect(await takenIn().joined().isEmpty)
    }

    @Test func cancellingAfterwardsChangesNothing() async {
        let session = session([FakeItem("1.jpg")])
        await session.run()

        session.cancel()

        #expect(session.phase == .saved(count: 1))
        #expect(await takenIn() == [["1.jpg"]])
    }

    /// A picture that has to download first. The next one is quick, so it says nothing about that.
    @Test func itSaysWhenOneTakesLong() async {
        var session: ShareSession?
        var wasTakingLong: [Bool?] = []
        session = self.session(
            [
                FakeItem("1.jpg") {
                    while session?.isTakingLong == false {
                        await Task.yield()
                    }
                    wasTakingLong.append(session?.isTakingLong)
                },
                FakeItem("2.jpg") { wasTakingLong.append(session?.isTakingLong) },
            ],
            wait: {})

        await session?.run()

        #expect(wasTakingLong == [true, false])
        #expect(session?.isTakingLong == false)
    }
}

// MARK: - Test doubles

/// Adds a file with this name, or fails with a problem.
private struct FakeItem: SharedItem {
    private let result: Result<String, ShareProblem>
    private let onSave: @MainActor () async -> Void

    init(_ name: String, onSave: @escaping @MainActor () async -> Void = {}) {
        result = .success(name)
        self.onSave = onSave
    }

    init(_ problem: ShareProblem) {
        result = .failure(problem)
        onSave = {}
    }

    func save(to writer: any MediaInboxWriter) async throws -> InboxFile {
        await onSave()
        return try writer.add(copying: URL(filePath: "/\(try result.get())"))
    }
}

private struct WriterFailure: Sendable {
    enum Step {
        case start
        case complete
        case completeAndRemove
    }

    let step: Step
    var times = 1
}

/// An inbox on a full disk, for the steps that `failure` names.
private struct FailingInbox: MediaInbox {
    let base: InMemoryMediaInbox
    let failure: WriterFailure?

    func start(from source: MediaSource, at date: Date) async throws -> any MediaInboxWriter {
        if failure?.step == .start {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        return FailingWriter(base: await base.start(from: source, at: date), failure: failure)
    }

    func closeReady(at now: Date) async -> [InboxEntry] {
        await base.closeReady(at: now)
    }

    func remove(_ id: InboxEntry.ID) async {
        await base.remove(id)
    }
}

private final class FailingWriter: MediaInboxWriter {
    private let base: any MediaInboxWriter
    private let removeFails: Bool
    private let completeFailures: Mutex<Int>

    init(base: any MediaInboxWriter, failure: WriterFailure?) {
        self.base = base
        removeFails = failure?.step == .completeAndRemove
        completeFailures = Mutex(failure?.times ?? 0)
    }

    func add(copying url: URL) throws -> InboxFile {
        try base.add(copying: url)
    }

    func add(_ data: Data, fileExtension: String) throws -> InboxFile {
        try base.add(data, fileExtension: fileExtension)
    }

    func remove(_ file: InboxFile) throws {
        if removeFails {
            throw MediaInboxError.closed
        }
        try base.remove(file)
    }

    func complete(at date: Date) throws {
        let fails = completeFailures.withLock { left in
            left -= 1
            return left >= 0
        }
        if fails {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        try base.complete(at: date)
    }
}
