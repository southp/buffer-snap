import BufferSnapCore
import Testing

struct CaptureMediaTests {
    @Test(arguments: [
        ("jpg", CaptureMedia.Kind.picture),
        ("HEIC", .picture),
        ("png", .picture),
        ("webp", .picture),
        ("dng", .picture),
        ("gif", .gif),
        ("mov", .video),
        ("MP4", .video),
        ("m4v", .video),
    ])
    func theKindComesFromTheFileExtension(fileExtension: String, kind: CaptureMedia.Kind) {
        #expect(CaptureMedia.Kind(fileExtension: fileExtension) == kind)
    }

    @Test(arguments: ["pdf", "txt", "m4a", "nonsense", ""])
    func anythingElseHasNoKind(fileExtension: String) {
        #expect(CaptureMedia.Kind(fileExtension: fileExtension) == nil)
    }

    @Test func theThumbnailsNameIsntTheFiles() {
        let media = CaptureMedia(fileName: "a.heic", kind: .picture, byteCount: 1)

        #expect(media.thumbnailFileName != media.fileName)
        #expect(media.id == media.fileName)
    }
}
