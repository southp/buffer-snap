import BufferSnapCore
import Foundation
import Synchronization
import Testing

/// The app and the share extension on real folders, which outlive a crash of either.
struct MediaIntakeFixture {
    /// One launch of the app.
    struct App {
        let inbox: FileMediaInbox
        let media: FileMediaStore
        let store: MediaCleaningCaptureStore
        let intake: MediaIntake
    }

    let files: MediaFixtures
    let now = Date(timeIntervalSinceReferenceDate: 1_000_000)
    /// What the share extension writes through.
    let extensionInbox: FileMediaInbox

    var inboxDirectory: URL {
        files.folder.appending(path: "Inbox", directoryHint: .isDirectory)
    }

    /// The captures file, read past everything the app puts in front of it.
    var captures: JSONFileCaptureStore {
        JSONFileCaptureStore(fileURL: files.folder.appending(path: "captures.json"))
    }

    init() throws {
        files = try MediaFixtures()
        extensionInbox = FileMediaInbox(directory: files.folder.appending(path: "Inbox", directoryHint: .isDirectory))
    }

    /// Starts the app, which stops for good when it gets to `crash`.
    func launch(crashingAt crash: Crash = Crash(nil)) -> App {
        let inbox = FileMediaInbox(directory: inboxDirectory)
        let media = FileMediaStore(directory: files.folder.appending(path: "Media", directoryHint: .isDirectory))
        let crashingMedia = CrashingMediaStore(base: media, crash: crash)
        let store = MediaCleaningCaptureStore(
            base: CrashingCaptureStore(base: captures, crash: crash), media: crashingMedia)
        let intake = MediaIntake(
            inbox: CrashingInbox(base: inbox, crash: crash), captures: store, media: crashingMedia,
            now: { [now] in now })
        return App(inbox: inbox, media: media, store: store, intake: intake)
    }

    /// Starts the app and has it take in the inbox until it crashes at `step`.
    func launchAndCrash(at step: Crash.Step) async {
        let crash = Crash(step)
        let app = launch(crashingAt: crash)
        Task {
            await app.intake.takeIn()
        }
        await crash.waitUntilItHappens()
    }

    /// Shares files that hold `contents`, each a name and a number to tell them by.
    @discardableResult
    func share(_ contents: [String], completedAt date: Date? = nil) async throws -> any MediaInboxWriter {
        let writer = try await extensionInbox.start(from: .share, at: date ?? now)
        for content in contents {
            try writer.add(Data(content.utf8), fileExtension: "jpg")
        }
        try writer.complete(at: date ?? now)
        return writer
    }

    /// What's in each capture's files, oldest capture first.
    func savedContents() async throws -> [[String]] {
        let media = FileMediaStore(directory: files.folder.appending(path: "Media", directoryHint: .isDirectory))
        var contents: [[String]] = []
        for capture in try await captures.all().sorted(by: { $0.createdAt < $1.createdAt }) {
            var ofCapture: [String] = []
            for file in capture.media ?? [] {
                let url = try #require(await media.fileURL(for: file))
                ofCapture.append(try #require(String(data: try Data(contentsOf: url), encoding: .utf8)))
            }
            contents.append(ofCapture)
        }
        return contents
    }

    func inboxFolders() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: inboxDirectory.path(percentEncoded: false))
    }

    func savedFileCount() throws -> Int {
        let folder = files.folder.appending(path: "Media").path(percentEncoded: false)
        return try FileManager.default.contentsOfDirectory(atPath: folder).count
    }
}

/// `count` contents, `a1`, `a2` and so on.
func contents(_ count: Int, _ name: String = "a") -> [String] {
    (1...count).map { "\(name)\($0)" }
}

/// Where the app stops for good, as when iOS kills it: the call it was making never comes back, so nothing after it
/// runs, not even what handles errors.
final class Crash: Sendable {
    enum Step: Sendable, Equatable {
        case closedTheEntries
        case copiedFile(Int)
        case aboutToSave
        case saved
        case removedTheEntry
    }

    private let step: Step?
    private let hasHappened = Mutex(false)

    init(_ step: Step?) {
        self.step = step
    }

    func pass(_ step: Step) async {
        guard step == self.step else {
            return
        }
        hasHappened.withLock { $0 = true }
        await withUnsafeContinuation { (_: UnsafeContinuation<Void, Never>) in }
    }

    func waitUntilItHappens() async {
        let deadline = ContinuousClock.now + .seconds(5)
        while !hasHappened.withLock({ $0 }), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(1))
        }
        #expect(hasHappened.withLock { $0 })
    }
}

private struct CrashingInbox: MediaInbox {
    let base: any MediaInbox
    let crash: Crash

    func start(from source: MediaSource, at date: Date) async throws -> any MediaInboxWriter {
        try await base.start(from: source, at: date)
    }

    func closeReady(at now: Date) async throws -> [InboxEntry] {
        let entries = try await base.closeReady(at: now)
        await crash.pass(.closedTheEntries)
        return entries
    }

    func remove(_ id: InboxEntry.ID) async throws {
        try await base.remove(id)
        await crash.pass(.removedTheEntry)
    }
}

private actor CrashingMediaStore: MediaStore {
    private let base: any MediaStore
    private let crash: Crash
    private var copied = 0

    init(base: any MediaStore, crash: Crash) {
        self.base = base
        self.crash = crash
    }

    func add(copying url: URL) async throws -> CaptureMedia {
        let media = try await base.add(copying: url)
        copied += 1
        await crash.pass(.copiedFile(copied))
        return media
    }

    func claim(_ media: [CaptureMedia]) async {
        await base.claim(media)
    }

    func fileURL(for media: CaptureMedia) async -> URL? {
        await base.fileURL(for: media)
    }

    func thumbnail(for media: CaptureMedia) async -> Data? {
        await base.thumbnail(for: media)
    }

    func claimedFileNames() async throws -> Set<String> {
        try await base.claimedFileNames()
    }

    func remove(_ fileNames: Set<String>) async throws {
        try await base.remove(fileNames)
    }
}

private struct CrashingCaptureStore: CaptureStore {
    let base: any CaptureStore
    let crash: Crash

    func all() async throws -> [Capture] {
        try await base.all()
    }

    func add(_ captures: [Capture]) async throws {
        await crash.pass(.aboutToSave)
        try await base.add(captures)
        await crash.pass(.saved)
    }

    func delete(id: Capture.ID) async throws {
        try await base.delete(id: id)
    }

    func deleteSubmitted() async throws {
        try await base.deleteSubmitted()
    }

    func setStatus(_ status: Capture.Status, failure: Capture.Failure?, ids: Set<Capture.ID>) async throws {
        try await base.setStatus(status, failure: failure, ids: ids)
    }

    func assignBatches(_ batchIDs: [Capture.ID: Capture.BatchID]) async throws {
        try await base.assignBatches(batchIDs)
    }

    func record(_ change: UploadChange) async throws -> Bool {
        try await base.record(change)
    }
}
