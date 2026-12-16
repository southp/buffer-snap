import BufferSnapCore
import Foundation
import Testing
import UniformTypeIdentifiers

/// The files behind a capture's media, with real pictures and videos. On macOS here, which has no file protection.
struct FileMediaStoreTests {
    private let fixtures: MediaFixtures
    private let store: FileMediaStore

    init() throws {
        fixtures = try MediaFixtures()
        // A space, as in "Application Support".
        store = FileMediaStore(directory: fixtures.folder.appending(path: "Media Store", directoryHint: .isDirectory))
    }

    @Test func aPictureIsCopiedInWithItsSize() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.picture("IMG_0001.JPG")

        let media = try await store.add(copying: original)

        let file = try #require(await store.fileURL(for: media))
        #expect(media.kind == .picture)
        #expect(media.duration == nil)
        #expect(try Data(contentsOf: file) == Data(contentsOf: original))
        #expect(try Data(contentsOf: original).count == media.byteCount)
    }

    /// Two shares of `IMG_0001.JPG` are two files, and the name someone gave a file isn't kept.
    @Test func eachFileGetsANameOfItsOwn() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.picture("IMG_0001.JPG")

        let first = try await store.add(copying: original)
        let second = try await store.add(copying: original)

        #expect(first.fileName != second.fileName)
        #expect(!first.fileName.contains("IMG_0001"))
        #expect(first.fileName.hasSuffix(".jpg"))
    }

    @Test func aVideoKeepsItsLength() async throws {
        defer { fixtures.remove() }

        let media = try await store.add(copying: try await fixtures.video(seconds: 2))

        #expect(media.kind == .video)
        #expect(media.duration == 2)
        #expect(media.byteCount > 0)
    }

    @Test func aGIFIsItsOwnKind() async throws {
        defer { fixtures.remove() }

        let media = try await store.add(copying: try fixtures.picture("loop.gif", type: .gif, frames: 3))

        #expect(media.kind == .gif)
        #expect(await store.thumbnail(for: media) != nil)
    }

    @Test func aThumbnailIsSmallAndHasNoLocation() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.picture(width: 3000, height: 2000)
        #expect(try PictureProperties(Data(contentsOf: original)).hasLocation)

        let media = try await store.add(copying: original)

        let thumbnail = try PictureProperties(try #require(await store.thumbnail(for: media)))
        #expect(thumbnail.width == 320)
        #expect((213...214).contains(thumbnail.height))
        #expect(!thumbnail.hasLocation)
    }

    /// A phone held upright saves a wide picture that says to turn it.
    @Test func aThumbnailIsTheRightWayUp() async throws {
        defer { fixtures.remove() }

        let media = try await store.add(copying: try fixtures.picture(width: 640, height: 480, orientation: .right))

        let thumbnail = try PictureProperties(try #require(await store.thumbnail(for: media)))
        #expect(thumbnail.width < thumbnail.height)
    }

    @Test func aVideosThumbnailIsAFrame() async throws {
        defer { fixtures.remove() }

        let media = try await store.add(copying: try await fixtures.video())

        let thumbnail = try PictureProperties(try #require(await store.thumbnail(for: media)))
        #expect(thumbnail.width == 320)
        #expect(thumbnail.height == 240)
    }

    /// Whether Buffer takes it is for later to find out. Here, turning it down could lose an idea.
    @Test(arguments: ["broken.jpg", "broken.mov"])
    func aFileThatCantBeDrawnIsKeptWithoutAThumbnail(name: String) async throws {
        defer { fixtures.remove() }

        let media = try await store.add(copying: try fixtures.broken(name))

        #expect(await store.fileURL(for: media) != nil)
        #expect(await store.thumbnail(for: media) == nil)
        #expect(media.duration == nil)
    }

    @Test func anythingElseIsTurnedDownAndLeavesNothing() async throws {
        defer { fixtures.remove() }
        let document = try fixtures.broken("notes.pdf")

        await #expect(throws: MediaStoreError.unsupportedType) {
            try await store.add(copying: document)
        }
        #expect(try await store.claimedFileNames().isEmpty)
    }

    @Test func aMissingFileThrowsAndLeavesNothing() async throws {
        defer { fixtures.remove() }

        await #expect(throws: (any Error).self) {
            try await store.add(copying: fixtures.folder.appending(path: "gone.jpg"))
        }
        let path = store.directory.path(percentEncoded: false)
        #expect(try FileManager.default.contentsOfDirectory(atPath: path).isEmpty)
    }

    /// The clean-up deletes what no capture names, so it can't know about a file whose capture is still to be saved.
    @Test func aFileIsOutOfTheCleanUpsReachUntilItsClaimed() async throws {
        defer { fixtures.remove() }
        let media = try await store.add(copying: try fixtures.picture())

        #expect(try await store.claimedFileNames().isEmpty)
        await store.claim([media])

        #expect(try await store.claimedFileNames() == [media.fileName, media.thumbnailFileName])
    }

    /// A crash before the capture was saved: nothing is waiting for one any more.
    @Test func afterARelaunchEveryFileIsWithinReach() async throws {
        defer { fixtures.remove() }
        let media = try await store.add(copying: try fixtures.picture())

        let relaunched = FileMediaStore(directory: store.directory)

        #expect(try await relaunched.claimedFileNames() == [media.fileName, media.thumbnailFileName])
        #expect(await relaunched.fileURL(for: media) != nil)
    }

    @Test func removingTheFileLeavesTheThumbnail() async throws {
        defer { fixtures.remove() }
        let media = try await store.add(copying: try fixtures.picture())

        try await store.remove([media.fileName])
        try await store.remove([media.fileName])

        #expect(await store.fileURL(for: media) == nil)
        #expect(await store.thumbnail(for: media) != nil)
    }

    @Test func aStoreNothingWasAddedToIsEmpty() async throws {
        defer { fixtures.remove() }

        #expect(try await store.claimedFileNames().isEmpty)
    }

    /// An unsent picture exists nowhere else, and the captures file that names it is in backups.
    @Test func theFolderStaysInBackups() async throws {
        defer { fixtures.remove() }
        _ = try await store.add(copying: try fixtures.picture())

        let values = try store.directory.resourceValues(forKeys: [.isExcludedFromBackupKey])

        #expect(values.isExcludedFromBackup != true)
    }

    /// A background refresh runs on a locked phone. Neither macOS nor the simulator reports a file's protection, so
    /// this checks what it's given.
    @Test func theFilesAreReadableAfterFirstUnlock() {
        #expect(FileMediaStore.protection == .completeUntilFirstUserAuthentication)
    }
}
