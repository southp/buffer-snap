import BufferSnapCore
import Foundation
import Testing

/// A `MediaStore` that only has thumbnails, and says which were asked for.
private actor ThumbnailStore: MediaStore {
    private(set) var requested: [String] = []
    private var thumbnails: [String: Data]
    /// Runs in the middle of each read, so a test can act while a load is under way.
    private var onRead: (@Sendable () async -> Void)?

    init(_ thumbnails: [String: Data]) {
        self.thumbnails = thumbnails
    }

    func set(_ data: Data?, for media: CaptureMedia) {
        thumbnails[media.fileName] = data
    }

    func setOnRead(_ action: (@Sendable () async -> Void)?) {
        onRead = action
    }

    func thumbnail(for media: CaptureMedia) async -> Data? {
        requested.append(media.fileName)
        await onRead?()
        return thumbnails[media.fileName]
    }

    func add(copying url: URL) throws -> CaptureMedia {
        throw TestError()
    }

    func claim(_ media: [CaptureMedia]) {}

    func fileURL(for media: CaptureMedia) -> URL? {
        nil
    }

    func claimedFileNames() -> Set<String> {
        []
    }

    func remove(_ fileNames: Set<String>) {}
}

/// Thumbnails in the list: `docs/decisions/163-thumbnails-load-per-row.md`.
@MainActor
struct ThumbnailLoaderTests {
    private let fixtures: MediaFixtures
    private let picture: Data

    init() throws {
        fixtures = try MediaFixtures()
        picture = try Data(contentsOf: fixtures.picture(width: 32, height: 24))
        fixtures.remove()
    }

    private func media(_ names: String...) -> [CaptureMedia] {
        names.map { CaptureMedia(fileName: $0, kind: .picture, byteCount: 1) }
    }

    private func hasImage(_ loader: ThumbnailLoader, _ media: CaptureMedia) -> Bool {
        guard case .image = loader.thumbnail(for: media) else {
            return false
        }
        return true
    }

    @Test func aRowsThumbnailsLoadWhenAskedFor() async throws {
        let store = ThumbnailStore(["a": picture, "b": picture])
        let loader = ThumbnailLoader(store: store)
        let row = media("a", "b")
        #expect(loader.thumbnail(for: row[0]) == .loading)

        await loader.load(row)

        guard case .image(let image) = loader.thumbnail(for: row[0]) else {
            Issue.record("No image")
            return
        }
        #expect(image.width == 32)
        #expect(image.height == 24)
        #expect(hasImage(loader, row[1]))
    }

    @Test func whatIsntThereOrCantBeReadIsMissing() async {
        let store = ThumbnailStore(["broken": Data("not a picture".utf8)])
        let loader = ThumbnailLoader(store: store)
        let row = media("broken", "gone")

        await loader.load(row)

        #expect(row.map(loader.thumbnail) == [.missing, .missing])
    }

    @Test func whatIsLoadedIsntReadAgain() async {
        let store = ThumbnailStore(["a": picture])
        let loader = ThumbnailLoader(store: store)

        await loader.load(media("a"))
        await loader.load(media("a"))

        #expect(await store.requested == ["a"])
    }

    /// A file that can't be read once, such as before the first unlock, isn't given up on.
    @Test func whatWasMissingIsLookedForAgain() async {
        let store = ThumbnailStore([:])
        let loader = ThumbnailLoader(store: store)
        let row = media("a")
        await loader.load(row)
        #expect(loader.thumbnail(for: row[0]) == .missing)

        await store.set(picture, for: row[0])
        await loader.load(row)

        #expect(hasImage(loader, row[0]))
    }

    /// Scrolling through hundreds of captures keeps only the last ones, and scrolling back reads them again.
    @Test func onlyTheLatestAreKept() async {
        let store = ThumbnailStore(["a": picture, "b": picture, "c": picture])
        let loader = ThumbnailLoader(store: store, capacity: 2)
        let all = media("a", "b", "c")

        await loader.load([all[0]])
        await loader.load([all[1]])
        // Back on screen, so it's now newer than "b".
        await loader.load([all[0]])
        await loader.load([all[2]])

        #expect(all.map { hasImage(loader, $0) } == [true, false, true])
        #expect(loader.thumbnail(for: all[1]) == .loading)
        await loader.load([all[1]])
        #expect(hasImage(loader, all[1]))
        #expect(await store.requested == ["a", "b", "c", "b"])
    }

    /// Rows that fly past don't hold up the ones that stay.
    @Test func aRowThatsGoneStopsLoading() async {
        let store = ThumbnailStore(["a": picture, "b": picture])
        let loader = ThumbnailLoader(store: store)
        let row = media("a", "b")
        await store.setOnRead {
            withUnsafeCurrentTask { $0?.cancel() }
        }

        await Task { await loader.load(row) }.value

        #expect(await store.requested == ["a"])
        #expect(loader.thumbnail(for: row[1]) == .loading)
    }

    /// Newer rows took its place while it loaded, so keeping it would leave it there for good.
    @Test func whatWasPushedOutWhileLoadingIsntKept() async {
        let store = ThumbnailStore(["a": picture, "b": picture])
        let loader = ThumbnailLoader(store: store, capacity: 1)
        let all = media("a", "b")
        await store.setOnRead { [store] in
            await store.setOnRead(nil)
            await loader.load([all[1]])
        }

        await loader.load([all[0]])

        #expect(loader.thumbnail(for: all[0]) == .loading)
        #expect(hasImage(loader, all[1]))
    }
}
