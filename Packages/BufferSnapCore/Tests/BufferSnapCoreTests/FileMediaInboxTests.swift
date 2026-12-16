import BufferSnapCore
import Foundation
import Testing

/// The inbox's files, with the share extension and the app as two `FileMediaInbox`es on one folder.
struct FileMediaInboxTests {
    private let fixtures: MediaFixtures
    private let directory: URL
    private let extensionInbox: FileMediaInbox
    private let appInbox: FileMediaInbox
    private let start = Date(timeIntervalSinceReferenceDate: 1_000_000)
    private let anHour: TimeInterval = 60 * 60

    init() throws {
        fixtures = try MediaFixtures()
        // A space, as a path can have one.
        directory = fixtures.folder.appending(path: "Media Inbox", directoryHint: .isDirectory)
        extensionInbox = FileMediaInbox(directory: directory)
        appInbox = FileMediaInbox(directory: directory)
    }

    private func names(in folder: URL) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).sorted()
    }

    private func onlyFolder() throws -> URL {
        directory.appending(path: try #require(try names(in: directory).first), directoryHint: .isDirectory)
    }

    @Test func aFileIsCopiedAndTheOriginalStays() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.picture("IMG_0001.JPG")
        let writer = try await extensionInbox.start(from: .share, at: start)

        let added = try writer.add(copying: original)
        try writer.complete(at: start)

        let file = try #require(try await appInbox.closeReady(at: start).first?.files.first)
        #expect(try Data(contentsOf: file.url) == Data(contentsOf: original))
        #expect(added.id == "1.jpg")
    }

    @Test func anInboxNothingWasAddedToIsEmpty() async throws {
        defer { fixtures.remove() }

        #expect(try await appInbox.closeReady(at: start).isEmpty)
    }

    /// The extension was killed while copying, so the file exists under the name it's written to.
    @Test func aHalfWrittenFileIsNeverTaken() async throws {
        defer { fixtures.remove() }
        let writer = try await extensionInbox.start(from: .share, at: start)
        try writer.add(copying: try fixtures.picture())
        try Data("half".utf8).write(to: onlyFolder().appending(path: "2.jpg.partial"))

        let entry = try #require(try await appInbox.closeReady(at: start + anHour).first)

        #expect(entry.files.map(\.id) == ["1.jpg"])
    }

    @Test func aFileThatCantBeCopiedLeavesNothing() async throws {
        defer { fixtures.remove() }
        let writer = try await extensionInbox.start(from: .share, at: start)

        #expect(throws: (any Error).self) {
            try writer.add(copying: fixtures.folder.appending(path: "gone.jpg"))
        }

        #expect(try names(in: onlyFolder()) == ["entry.json"])
    }

    /// The extension was killed before it could say that it was done.
    @Test func aShareThatNeverCompletedIsReadyAfterAnHour() async throws {
        defer { fixtures.remove() }
        let writer = try await extensionInbox.start(from: .share, at: start)
        try writer.add(copying: try fixtures.picture())

        #expect(try await appInbox.closeReady(at: start + anHour - 1).isEmpty)

        let entry = try #require(try await appInbox.closeReady(at: start + anHour).first)
        #expect(entry.files.count == 1)
        #expect(entry.capturedAt == start)
    }

    /// The iPhone's clock was set back after the share, by a lot. It mustn't wait until that time comes again.
    @Test func aShareFromTheFutureIsReady() async throws {
        defer { fixtures.remove() }
        let writer = try await extensionInbox.start(from: .share, at: start)
        try writer.add(copying: try fixtures.picture())

        #expect(try await appInbox.closeReady(at: start - 24 * anHour).count == 1)
    }

    /// However long someone takes, the app that's running the camera leaves its session alone.
    @Test func aCameraSessionIsReadyOnlyAfterARelaunch() async throws {
        defer { fixtures.remove() }
        let writer = try await appInbox.start(from: .camera, at: start)
        try writer.add(Data("shot".utf8), fileExtension: "heic")

        #expect(try await appInbox.closeReady(at: start + 2 * anHour).isEmpty)

        let relaunched = FileMediaInbox(directory: directory)
        let newSession = try await relaunched.start(from: .camera, at: start + 1)
        try newSession.add(Data("new".utf8), fileExtension: "heic")
        let entries = try await relaunched.closeReady(at: start + 2)
        #expect(entries.map(\.capturedAt) == [start])
    }

    /// An extension that's still there after an hour finds out that its file wasn't saved, rather than losing it.
    @Test func onceTheAppClosesAnEntryAddingToItFails() async throws {
        defer { fixtures.remove() }
        let writer = try await extensionInbox.start(from: .share, at: start)
        try writer.add(copying: try fixtures.picture())
        let closed = try await appInbox.closeReady(at: start + anHour)

        #expect(throws: (any Error).self) {
            try writer.add(copying: try fixtures.picture())
        }
        #expect(throws: (any Error).self) {
            try writer.complete(at: start + anHour)
        }

        #expect(closed.map(\.files.count) == [1])
        #expect(try await appInbox.closeReady(at: start + anHour) == closed)
        #expect(try names(in: directory).count == 1)
    }

    /// The app closes the entry at some moment while files go in. The extension says "Saved" for what was added, so all
    /// of that has to be there. Without the check after each rename, about one try in a hundred lost a file.
    @Test func noFileThatWasAddedIsMissingFromTheClosedEntry() async throws {
        defer { fixtures.remove() }
        for _ in 1...100 {
            let writer = try await extensionInbox.start(from: .share, at: start)
            async let added = Task.detached {
                (1...50).compactMap { _ in try? writer.add(Data("file".utf8), fileExtension: "jpg").id }
            }.value
            try await Task.sleep(for: .microseconds(.random(in: 0...3000)))

            let entry = try #require(try await appInbox.closeReady(at: start + anHour).first)

            #expect(await Set(added).subtracting(entry.files.map(\.id)).isEmpty)
            try await appInbox.remove(entry.id)
        }
    }

    /// A crash while the files were being deleted: what's left mustn't look like a smaller share.
    @Test func anEntryThatWasBeingDeletedIsGone() async throws {
        defer { fixtures.remove() }
        let writer = try await extensionInbox.start(from: .share, at: start)
        try writer.add(copying: try fixtures.picture())
        try writer.complete(at: start)
        let id = try #require(try await appInbox.closeReady(at: start).first?.id)
        try FileManager.default.moveItem(at: onlyFolder(), to: directory.appending(path: "\(id.uuidString).done"))

        #expect(try await FileMediaInbox(directory: directory).closeReady(at: start).isEmpty)
        #expect(try names(in: directory).isEmpty)
    }

    /// Nobody can tell what an entry without its JSON file is, so its files stay, and the others go on.
    @Test func anEntryThatCantBeReadStaysAndDoesntHoldUpTheRest() async throws {
        defer { fixtures.remove() }
        _ = try await extensionInbox.start(from: .share, at: start)
        let unreadable = try onlyFolder()
        try FileManager.default.removeItem(at: unreadable.appending(path: "entry.json"))
        let writer = try await extensionInbox.start(from: .share, at: start)
        try writer.complete(at: start)

        #expect(try await appInbox.closeReady(at: start + anHour).count == 1)
        #expect(FileManager.default.fileExists(atPath: unreadable.path(percentEncoded: false)))
    }

    /// Like the captures file and the media, an unsent picture must survive moving to another iPhone.
    @Test func theInboxStaysInBackups() async throws {
        defer { fixtures.remove() }
        _ = try await extensionInbox.start(from: .share, at: start)

        #expect(try directory.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup != true)
    }
}
