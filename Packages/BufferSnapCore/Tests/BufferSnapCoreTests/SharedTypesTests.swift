import BufferSnapCore
import Foundation
import Testing

/// Which of an item's formats a share asks for, seen from what ends up in the inbox.
@MainActor
struct SharedTypesTests {
    private let fixtures: MediaFixtures
    private let inbox = InMemoryMediaInbox()

    init() throws {
        fixtures = try MediaFixtures()
    }

    /// An item that offers `files`, each as the type next to it, in this order. A type with no file can't be loaded.
    private func item(_ files: [(type: String, url: URL?)]) -> ProvidedItem? {
        let provider = NSItemProvider()
        for (type, url) in files {
            provider.registerFileRepresentation(
                forTypeIdentifier: type, fileOptions: [], visibility: .all
            ) { completion in
                completion(url, false, url == nil ? CocoaError(.fileReadUnknown) : nil)
                return nil
            }
        }
        return ProvidedItem(provider) { _ in nil }
    }

    private func savedName(_ files: [(type: String, url: URL?)]) async throws -> String {
        let item = try #require(item(files))
        return try await item.save(to: inbox.start(from: .share, at: .now)).id
    }

    @Test func theFormatTheAppOffersFirstIsTaken() async throws {
        defer { fixtures.remove() }
        let heic = try fixtures.picture("1.heic", type: .heic)
        let jpeg = try fixtures.picture("2.jpg")

        #expect(try await savedName([("public.heic", heic), ("public.jpeg", jpeg)]) == "1.heic")
        #expect(try await savedName([("public.jpeg", jpeg), ("public.heic", heic)]) == "1.jpg")
    }

    @Test func ifThatFormatCantBeHadTheNextOneIsTaken() async throws {
        defer { fixtures.remove() }
        let jpeg = try fixtures.picture("2.jpg")

        #expect(try await savedName([("public.heic", nil), ("public.jpeg", jpeg)]) == "1.jpg")
    }

    /// Any other format would only have its first frame.
    @Test func aGIFStaysAGIF() async throws {
        defer { fixtures.remove() }
        let png = try fixtures.picture("1.png", type: .png)
        let gif = try fixtures.picture("2.gif", type: .gif, frames: 2)

        #expect(try await savedName([("public.png", png), ("com.compuserve.gif", gif)]) == "1.gif")
    }

    /// Buffer doesn't take a raw picture, so the app would have to make a JPEG of it anyway.
    @Test func theJPEGNextToARawPictureIsTaken() async throws {
        defer { fixtures.remove() }
        let jpeg = try fixtures.picture("2.jpg")

        #expect(try await savedName([("com.adobe.raw-image", nil), ("public.jpeg", jpeg)]) == "1.jpg")
    }

    /// Whichever comes first, and however the app calls the pair.
    @Test(arguments: ["com.apple.live-photo", "com.apple.live-photo-bundle"])
    func aLivePhotoIsAPicture(type: String) async throws {
        defer { fixtures.remove() }
        let picture = try fixtures.picture("1.heic", type: .heic)
        let video = try await fixtures.video("2.mov")

        #expect(
            try await savedName([(type, nil), ("com.apple.quicktime-movie", video), ("public.heic", picture)])
                == "1.heic")
        #expect(
            try await savedName([("public.heic", picture), ("com.apple.quicktime-movie", video), (type, nil)])
                == "1.heic")
    }

    /// Some apps offer a still next to a video.
    @Test func aVideoWithAStillIsAVideo() async throws {
        defer { fixtures.remove() }
        let video = try await fixtures.video("1.mp4")
        let still = try fixtures.picture("2.jpg")

        #expect(try await savedName([("public.mpeg-4", video), ("public.jpeg", still)]) == "1.mp4")
    }

    @Test(arguments: ["public.url", "public.plain-text", "com.adobe.pdf", "public.mp3"])
    func anythingElseIsNoItem(type: String) {
        defer { fixtures.remove() }

        #expect(item([(type, nil)]) == nil)
    }

    @Test func aLinkNextToAPictureIsLeftOut() throws {
        defer { fixtures.remove() }
        let picture = try #require(NSItemProvider(contentsOf: try fixtures.picture()))
        let link = NSItemProvider(object: try #require(NSURL(string: "https://example.com")))

        let both = SharedContents([picture, link]) { _ in nil }
        let onlyThePicture = SharedContents([picture]) { _ in nil }

        #expect(both.items.count == 1)
        #expect(both.leavesSomethingOut)
        #expect(!onlyThePicture.leavesSomethingOut)
    }
}
