import BufferSnapCore
import Foundation
import Synchronization
import Testing
import UniformTypeIdentifiers

/// What ends up in a real inbox, from a real `NSItemProvider`.
@MainActor
struct ProvidedItemTests {
    private let fixtures: MediaFixtures
    private let inbox: FileMediaInbox

    init() throws {
        fixtures = try MediaFixtures()
        inbox = FileMediaInbox(directory: fixtures.folder.appending(path: "Inbox"))
    }

    private func writer() async throws -> any MediaInboxWriter {
        try await inbox.start(from: .share, at: .now)
    }

    /// An app that answers with `url` or `error` when it's asked for a file of `type`.
    private func provider(_ type: UTType, _ url: URL?, error: (any Error)? = nil) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.registerFileRepresentation(
            forTypeIdentifier: type.identifier, fileOptions: [], visibility: .all
        ) { completion in
            completion(url, false, error)
            return nil
        }
        return provider
    }

    private func item(
        _ provider: NSItemProvider, encodeImage: @escaping SharedFile.ImageEncoder = { _ in nil }
    ) throws -> ProvidedItem {
        try #require(ProvidedItem(provider, encodeImage: encodeImage))
    }

    @Test func aPictureAndAVideoAreCopiedWhole() async throws {
        defer { fixtures.remove() }
        let writer = try await writer()
        for original in [try fixtures.picture(), try await fixtures.video()] {
            let item = try item(try #require(NSItemProvider(contentsOf: original)))

            let file = try await item.save(to: writer)

            #expect(try Data(contentsOf: file.url) == Data(contentsOf: original))
        }
    }

    /// The inbox goes by the name, and an app may not give the file a good one.
    @Test(arguments: ["picture", "picture.tmp", "picture.mov"])
    func aPictureWithTheWrongNameGetsTheRightOne(name: String) async throws {
        defer { fixtures.remove() }
        let picture = try fixtures.picture("picture.png", type: .png)
        let misnamed = fixtures.folder.appending(path: name)
        try FileManager.default.moveItem(at: picture, to: misnamed)

        let file = try await item(provider(.image, misnamed)).save(to: writer())

        #expect(file.id == "1.png")
        #expect(try Data(contentsOf: file.url) == Data(contentsOf: misnamed))
    }

    @Test func aVideoWithoutAnExtensionGetsOne() async throws {
        defer { fixtures.remove() }
        let unnamed = fixtures.folder.appending(path: "video")
        try FileManager.default.moveItem(at: try await fixtures.video(), to: unnamed)

        #expect(try await item(provider(.mpeg4Movie, unnamed)).save(to: writer()).id == "1.mp4")
        #expect(try await item(provider(.movie, unnamed)).save(to: writer()).id == "1.mov")
    }

    /// A screenshot that's shared while it's being edited comes as a `UIImage`, which the extension can encode.
    @Test func aPictureInMemoryIsEncoded() async throws {
        defer { fixtures.remove() }
        let png = try Data(contentsOf: fixtures.picture("picture.png", type: .png))
        let image = NSItemProvider(item: ["a": "UIImage"] as NSDictionary, typeIdentifier: UTType.image.identifier)

        let file = try await item(image) { $0 is NSDictionary ? png : nil }.save(to: writer())

        #expect(file.id == "1.png")
        #expect(try Data(contentsOf: file.url) == png)
    }

    @Test func aPictureAsDataIsSavedAsWhatItIs() async throws {
        defer { fixtures.remove() }
        let heic = try Data(contentsOf: fixtures.picture("picture.heic", type: .heic))
        let data = NSItemProvider(item: heic as NSData, typeIdentifier: UTType.image.identifier)

        let file = try await item(data).save(to: writer())

        #expect(file.id == "1.heic")
        #expect(try Data(contentsOf: file.url) == heic)
    }

    @Test func aLinkToAFileIsFollowed() async throws {
        defer { fixtures.remove() }
        let picture = try fixtures.picture()
        let link = NSItemProvider(item: picture as NSURL, typeIdentifier: UTType.jpeg.identifier)

        let file = try await item(link).save(to: writer())

        #expect(try Data(contentsOf: file.url) == Data(contentsOf: picture))
    }

    /// The extension never goes online for what's shared.
    @Test func aLinkToAWebsiteIsNotDownloaded() async throws {
        defer { fixtures.remove() }
        let url = try #require(NSURL(string: "https://example.com/picture.jpg"))
        let link = NSItemProvider(item: url, typeIdentifier: UTType.jpeg.identifier)
        let item = try item(link)
        let writer = try await writer()

        await #expect(throws: ShareProblem.self) {
            try await item.save(to: writer)
        }
    }

    @Test(arguments: ["broken.jpg", "empty.jpg", "empty.mov"])
    func aFileThatCantBeAPictureOrAVideoIsNotSaved(name: String) async throws {
        defer { fixtures.remove() }
        let file = try fixtures.broken(name)
        if name.hasPrefix("empty") {
            try Data().write(to: file)
        }
        let item = try item(provider(name.hasSuffix("mov") ? .quickTimeMovie : .jpeg, file))
        let writer = try await writer()

        await #expect(throws: ShareProblem.unreadable) {
            try await item.save(to: writer)
        }

        try writer.complete(at: .now)
        #expect(try await inbox.closeReady(at: .now).first?.files.isEmpty == true)
    }

    /// Such as a picture that's only in iCloud, without a connection.
    @Test func aFileThatTheAppCantGetIsNotAvailable() async throws {
        defer { fixtures.remove() }
        let item = try item(provider(.jpeg, nil, error: URLError(.notConnectedToInternet)))
        let writer = try await writer()

        await #expect(throws: ShareProblem.notAvailable) {
            try await item.save(to: writer)
        }
    }

    /// The other app writes the file first, so it can be the one to find out, and what it says comes wrapped.
    @Test(arguments: [
        CocoaError(.fileWriteOutOfSpace) as NSError,
        POSIXError(.ENOSPC) as NSError,
        NSError(domain: "Other", code: 1, userInfo: [NSUnderlyingErrorKey: POSIXError(.ENOSPC)]),
    ])
    func aFullIPhoneIsRecognized(error: NSError) async throws {
        defer { fixtures.remove() }
        let item = try item(provider(.jpeg, nil, error: error))
        let writer = try await writer()

        await #expect(throws: ShareProblem.iPhoneFull) {
            try await item.save(to: writer)
        }
    }

    /// A download that never ends. Cancelling doesn't wait for it, and an answer after that is ignored.
    @Test func cancellingDoesntWaitForTheOtherApp() async throws {
        defer { fixtures.remove() }
        let picture = try fixtures.picture()
        let answer = Mutex<(@Sendable () -> Void)?>(nil)
        let (asked, isAsked) = AsyncStream<Void>.makeStream()
        let provider = NSItemProvider()
        provider.registerFileRepresentation(
            forTypeIdentifier: UTType.jpeg.identifier, fileOptions: [], visibility: .all
        ) { completion in
            answer.withLock { $0 = { completion(picture, false, nil) } }
            isAsked.yield()
            return Progress(totalUnitCount: 1)
        }
        let item = try item(provider)
        let writer = try await writer()
        let save = Task { try await item.save(to: writer) }
        for await _ in asked {
            break
        }

        save.cancel()

        await #expect(throws: CancellationError.self) {
            try await save.value
        }
        answer.withLock { $0 }?()
        try writer.complete(at: .now)
        #expect(try await inbox.closeReady(at: .now).first?.files.isEmpty == true)
    }
}
