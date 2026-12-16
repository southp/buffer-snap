import BufferSnapCore
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

/// Pictures and GIFs on their way to Buffer, with real files, each copy read back from disk.
struct PictureFilePreparationTests {
    private let fixtures: MediaFixtures

    init() throws {
        fixtures = try MediaFixtures()
    }

    private var copies: URL {
        fixtures.folder.appending(path: "Prepared", directoryHint: .isDirectory)
    }

    private func preparer(
        picture: Int = MediaSizeLimits.buffer.picture,
        gif: Int = MediaSizeLimits.buffer.gif
    ) -> FileMediaPreparer {
        FileMediaPreparer(directory: copies, limits: MediaSizeLimits(picture: picture, gif: gif, video: 1))
    }

    private static let formats = [("jpg", UTType.jpeg), ("heic", .heic), ("png", .png)]

    // MARK: Location

    @Test(arguments: formats)
    func aPictureThatFitsLosesItsLocationAndNothingElse(fileExtension: String, type: UTType) async throws {
        defer { fixtures.remove() }
        let original = try fixtures.cameraPicture("IMG_0001.\(fileExtension)", type: type)
        let before = try PictureReading(original)
        try #require(before.hasCoordinates)

        let media = try await preparer().prepare(original)

        let after = try PictureReading(media.url)
        #expect(!after.hasCoordinates)
        #expect(!after.tags.contains { $0.contains("GPS") })
        #expect(media.kind == .picture)
        #expect(after.type == type)
        #expect(after.pixels == before.pixels)
        #expect(after.orientation == 6)
        #expect(after.colorProfile == "Display P3")
    }

    @Test(arguments: formats)
    func thePlacesNameGoesToo(fileExtension: String, type: UTType) async throws {
        defer { fixtures.remove() }
        let original = try fixtures.pictureNamingThePlace("picture.\(fileExtension)", type: type)
        try #require(try Data(contentsOf: original).contains(MediaFixtures.city))

        let media = try await preparer().prepare(original)

        #expect(try !Data(contentsOf: media.url).contains(MediaFixtures.city))
        #expect(try !PictureReading(media.url).hasCoordinates)
        #expect(try PictureReading(media.url).width == 640)
    }

    /// Copying the picture leaves this one in, whatever it's asked, so it has to be encoded again.
    @Test(arguments: [("jpg", UTType.jpeg), ("heic", .heic)])
    func aLocationInTheGainMapGoes(fileExtension: String, type: UTType) async throws {
        defer { fixtures.remove() }
        let original = try fixtures.pictureWithGainMap("picture.\(fileExtension)", type: type, isLocated: true)
        try #require(try PictureReading(original).tags.contains("exif:GPSLatitude"))

        let media = try await preparer().prepare(original)

        let after = try PictureReading(media.url)
        #expect(!after.tags.contains("exif:GPSLatitude"))
        #expect(try !Data(contentsOf: media.url).contains("GPSLatitude"))
        #expect(after.type == .jpeg)
        #expect(after.width == 640)
    }

    @Test(arguments: [("jpg", UTType.jpeg), ("heic", .heic)])
    func aGainMapWithoutALocationStays(fileExtension: String, type: UTType) async throws {
        defer { fixtures.remove() }
        let original = try fixtures.pictureWithGainMap("picture.\(fileExtension)", type: type, isLocated: false)

        let media = try await preparer().prepare(original)

        #expect(try PictureReading(media.url).type == type)
        #expect(try PictureReading(media.url).hasGainMap)
    }

    /// Some phones put a short video after the picture, in the same file.
    @Test func aLocationAfterTheEndOfAPictureGoes() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.cameraPicture("motion.jpg", type: .jpeg)
        let file = try FileHandle(forWritingTo: original)
        try file.seekToEnd()
        try file.write(contentsOf: Data("com.apple.quicktime.location.ISO6709+48.8584+002.2945/".utf8))
        try file.close()

        let media = try await preparer().prepare(original)

        #expect(try !Data(contentsOf: media.url).contains("+48.8584"))
        #expect(try PictureReading(media.url).orientation == 6)
    }

    @Test func aWebPWithoutALocationGoesAsItIs() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.webP(isLocated: false)

        let media = try await preparer().prepare(original)

        #expect(media.url.pathExtension == "webp")
        #expect(try Data(contentsOf: media.url) == Data(contentsOf: original))
    }

    @Test func aWebPWithALocationBecomesAJPEGWithoutIt() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.webP(isLocated: true)
        try #require(try PictureReading(original).type == .webP)

        let media = try await preparer().prepare(original)

        #expect(try PictureReading(media.url).type == .jpeg)
        #expect(try !PictureReading(media.url).hasCoordinates)
    }

    @Test func anAVIFWithALocationBecomesAJPEGWithoutIt() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.cameraPicture("picture.avif", type: try #require(UTType("public.avif")))
        try #require(try PictureReading(original).hasCoordinates)

        let media = try await preparer().prepare(original)

        #expect(try PictureReading(media.url).type == .jpeg)
        #expect(try !PictureReading(media.url).hasCoordinates)
    }

    // MARK: Size and format

    @Test func aPictureOverTheLimitBecomesAJPEGThatFits() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.detailedPicture("large.png", type: .png, orientation: .left)
        let limit = 600_000
        try #require(try Data(contentsOf: original).count > limit)

        let media = try await preparer(picture: limit).prepare(original)

        let after = try PictureReading(media.url)
        #expect(media.byteCount <= limit)
        #expect(try Data(contentsOf: media.url).count == media.byteCount)
        #expect(after.type == .jpeg)
        #expect(after.width == 640)
        #expect(after.orientation == 8)
        #expect(!after.hasCoordinates)
    }

    /// With Buffer's own limit, and noise, which compresses worse than any photo.
    @Test func evenTheMostDetailedPictureIsMadeToFit() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.detailedPicture("huge.png", type: .png, width: 4000, height: 3200)

        let media = try await preparer().prepare(original)

        let after = try PictureReading(media.url)
        #expect(media.byteCount <= 10_485_760)
        #expect(after.width >= 2048)
        #expect(abs(after.width * 4 - after.height * 5) < 5)
    }

    @Test func aFormatBufferDoesNotTakeBecomesAJPEG() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.cameraPicture("scan.tiff", type: .tiff)

        let media = try await preparer().prepare(original)

        let after = try PictureReading(media.url)
        #expect(after.type == .jpeg)
        #expect(!after.hasCoordinates)
        #expect(after.orientation == 6)
        #expect(after.colorProfile == "Display P3")
        // Still red on the left and blue on the right, give or take what a JPEG loses.
        #expect(after.left[0] > 245 && after.left[2] < 10)
        #expect(after.right[0] < 10 && after.right[2] > 245)
    }

    @Test func aClearBackgroundTurnsWhiteInAJPEG() async throws {
        defer { fixtures.remove() }

        let media = try await preparer().prepare(try fixtures.halfClearPicture("logo.tiff", type: .tiff))

        let after = try PictureReading(media.url)
        #expect(after.left[0] > 245 && after.left[1] < 10)
        #expect(after.right.allSatisfy { $0 > 245 })
    }

    /// Buffer goes by the extension, and took a PNG named `.mov` as a video (#158).
    @Test func theExtensionIsTheRealFormats() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.cameraPicture("holiday in Trouville.mov", type: .png)

        let media = try await preparer().prepare(original)

        #expect(media.kind == .picture)
        #expect(media.url.lastPathComponent == "media.png")
    }

    // MARK: GIFs

    @Test func aGIFKeepsItsAnimationAndLosesItsNotes() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.animation()
        var bytes = try Data(contentsOf: original)
        let trailer = bytes.removeLast()
        let xmp = Data("exif:GPSLatitude=48,51.5N".utf8)
        bytes += [0x21, 0xFE, 9] + Data("Trouville".utf8) + [0]
        bytes += [0x21, 0xFF, 11] + Data("XMP DataXMP".utf8) + [UInt8(xmp.count)] + xmp + [0]
        bytes.append(trailer)
        let noted = fixtures.folder.appending(path: "noted.gif")
        try bytes.write(to: noted)

        let media = try await preparer().prepare(noted)

        #expect(media.kind == .gif)
        #expect(media.url.pathExtension == "gif")
        // What ImageIO wrote has no notes of its own, so removing these gives the very same file.
        #expect(try Data(contentsOf: media.url) == Data(contentsOf: original))
        #expect(try PictureReading(media.url).frames == 3)
    }

    @Test func aGIFOverTheLimitFails() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.animation()

        await #expect(throws: MediaPreparationError.failed(.mediaTooLarge)) {
            try await preparer(gif: 100).prepare(original)
        }
    }

    // MARK: Files

    @Test(arguments: ["broken.jpg", "broken.gif", "broken.mov", "broken"])
    func aFileThatCannotBeReadFailsAndLeavesNothing(name: String) async throws {
        defer { fixtures.remove() }
        let original = try fixtures.broken(name)

        await #expect(throws: MediaPreparationError.failed(.unreadableMedia)) {
            try await preparer().prepare(original)
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: copies.path()).isEmpty)
    }

    @Test func aGIFCutOffInTheMiddleFails() async throws {
        defer { fixtures.remove() }
        let whole = try Data(contentsOf: try fixtures.animation())
        let cut = fixtures.folder.appending(path: "cut.gif")
        try whole.prefix(whole.count / 2).write(to: cut)

        await #expect(throws: MediaPreparationError.failed(.unreadableMedia)) {
            try await preparer().prepare(cut)
        }
    }

    @Test func theOriginalStaysAsItIs() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.cameraPicture("picture.jpg", type: .jpeg)
        let before = try Data(contentsOf: original)

        _ = try await preparer().prepare(original)

        #expect(try Data(contentsOf: original) == before)
    }

    /// Each is as large as the original, and can be made again.
    @Test func copiesStayOutOfBackups() async throws {
        defer { fixtures.remove() }

        _ = try await preparer().prepare(try fixtures.cameraPicture("picture.jpg", type: .jpeg))

        let values = try copies.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    @Test func discardingDeletesOneCopyOrAllOfThem() async throws {
        defer { fixtures.remove() }
        let original = try fixtures.cameraPicture("picture.jpg", type: .jpeg)
        let preparer = preparer()
        let first = try await preparer.prepare(original)
        let second = try await preparer.prepare(original)

        preparer.discard(first)
        #expect(!FileManager.default.fileExists(atPath: first.url.path()))
        #expect(FileManager.default.fileExists(atPath: second.url.path()))

        preparer.discardAll()
        #expect(!FileManager.default.fileExists(atPath: copies.path()))
    }
}

extension Data {
    func contains(_ text: String) -> Bool {
        range(of: Data(text.utf8)) != nil
    }
}
