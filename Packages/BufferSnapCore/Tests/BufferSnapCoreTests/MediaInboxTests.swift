import BufferSnapCore
import Foundation
import Testing

/// What both inboxes do, so a test on the in-memory one says something about the app.
struct MediaInboxTests {
    enum Kind: CaseIterable {
        case file
        case inMemory
    }

    private let fixtures: MediaFixtures
    private let start = Date(timeIntervalSinceReferenceDate: 1_000_000)

    init() throws {
        fixtures = try MediaFixtures()
    }

    private func makeInbox(_ kind: Kind) -> any MediaInbox {
        switch kind {
        case .file:
            FileMediaInbox(directory: fixtures.folder.appending(path: "Inbox"))
        case .inMemory:
            InMemoryMediaInbox()
        }
    }

    @Test(arguments: Kind.allCases)
    func aCompleteEntryHasItsFilesInOrder(kind: Kind) async throws {
        defer { fixtures.remove() }
        let inbox = makeInbox(kind)
        let writer = try await inbox.start(from: .share, at: start)
        for number in 1...12 {
            try writer.add(Data("\(number)".utf8), fileExtension: number.isMultiple(of: 2) ? "JPG" : "mov")
        }

        try writer.complete(at: start + 5)

        let entry = try #require(try await inbox.closeReady(at: start + 6).first)
        #expect(entry.source == .share)
        #expect(entry.capturedAt == start + 5)
        #expect(entry.files.map { $0.url.deletingPathExtension().lastPathComponent } == (1...12).map(String.init))
    }

    /// The extension may be in the middle of it, and so may the camera.
    @Test(arguments: Kind.allCases, MediaSource.allCases)
    func anEntryThatsStillBeingWrittenIsLeftAlone(kind: Kind, source: MediaSource) async throws {
        defer { fixtures.remove() }
        let inbox = makeInbox(kind)
        let writer = try await inbox.start(from: source, at: start)
        try writer.add(copying: try fixtures.picture())

        #expect(try await inbox.closeReady(at: start + 60).isEmpty)

        try writer.add(copying: try fixtures.picture())
        try writer.complete(at: start + 61)
        #expect(try await inbox.closeReady(at: start + 62).first?.files.count == 2)
    }

    @Test(arguments: Kind.allCases)
    func aRemovedFileIsGoneAndTheRestKeepTheirOrder(kind: Kind) async throws {
        defer { fixtures.remove() }
        let inbox = makeInbox(kind)
        let writer = try await inbox.start(from: .camera, at: start)
        let first = try writer.add(Data("1".utf8), fileExtension: "heic")
        let second = try writer.add(Data("2".utf8), fileExtension: "heic")
        try writer.remove(second)
        try writer.remove(second)
        let third = try writer.add(Data("3".utf8), fileExtension: "heic")

        try writer.complete(at: start)

        #expect(try await inbox.closeReady(at: start).first?.files.map(\.id) == [first.id, third.id])
    }

    @Test(arguments: Kind.allCases)
    func nothingChangesOnceItsComplete(kind: Kind) async throws {
        defer { fixtures.remove() }
        let inbox = makeInbox(kind)
        let writer = try await inbox.start(from: .share, at: start)
        let file = try writer.add(copying: try fixtures.picture())
        try writer.complete(at: start)

        #expect(throws: MediaInboxError.closed) {
            try writer.add(Data(), fileExtension: "jpg")
        }
        #expect(throws: MediaInboxError.closed) {
            try writer.remove(file)
        }
        #expect(throws: MediaInboxError.closed) {
            try writer.complete(at: start + 1)
        }
        #expect(try await inbox.closeReady(at: start).map(\.files.count) == [1])
    }

    @Test(arguments: Kind.allCases)
    func onlyPicturesAndVideosGoIn(kind: Kind) async throws {
        defer { fixtures.remove() }
        let inbox = makeInbox(kind)
        let writer = try await inbox.start(from: .share, at: start)

        #expect(throws: MediaStoreError.unsupportedType) {
            try writer.add(copying: try fixtures.broken("notes.pdf"))
        }
        #expect(throws: MediaStoreError.unsupportedType) {
            try writer.add(Data(), fileExtension: "")
        }

        try writer.complete(at: start)
        #expect(try await inbox.closeReady(at: start).map(\.files.isEmpty) == [true])
    }

    /// Until it's removed, each try gets the same entry.
    @Test(arguments: Kind.allCases)
    func anEntryComesBackUntilItsRemoved(kind: Kind) async throws {
        defer { fixtures.remove() }
        let inbox = makeInbox(kind)
        let older = try await inbox.start(from: .share, at: start)
        try older.add(copying: try fixtures.picture())
        let newer = try await inbox.start(from: .share, at: start)
        try newer.complete(at: start + 2)
        try older.complete(at: start + 1)

        let entries = try await inbox.closeReady(at: start + 3)
        #expect(entries.map(\.capturedAt) == [start + 1, start + 2])
        #expect(try await inbox.closeReady(at: start + 4) == entries)

        try await inbox.remove(entries[0].id)
        try await inbox.remove(entries[0].id)
        #expect(try await inbox.closeReady(at: start + 5) == [entries[1]])
    }
}
