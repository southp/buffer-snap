import BufferSnapCore
import Foundation
import Testing

/// How a store keeps what's uploaded, the same in memory as on disk: `docs/decisions/161-upload-ids.md`.
struct UploadChangeTests {
    enum StoreKind: CaseIterable {
        case memory
        case file

        func make(_ captures: [Capture]) async throws -> any CaptureStore {
            switch self {
            case .memory:
                return InMemoryCaptureStore(seed: captures)
            case .file:
                let url = FileManager.default.temporaryDirectory.appending(path: "uploads-\(UUID().uuidString).json")
                let store = JSONFileCaptureStore(fileURL: url)
                try await store.add(captures)
                return store
            }
        }
    }

    private let batch = UUID()
    private let upload = UUID()

    private func media(in store: any CaptureStore) async throws -> [CaptureMedia] {
        try await store.all().flatMap { $0.media ?? [] }
    }

    /// Starts `upload` for the first file of `capture`.
    private func startUpload(of capture: Capture, in store: any CaptureStore) async throws {
        let file = try #require(capture.media?.first)
        #expect(try await store.record(.sending(fileName: file.fileName, uploadID: upload, kind: .gif)))
    }

    @Test(arguments: StoreKind.allCases)
    func anAnswerIsSavedWithTheFileItsFor(kind: StoreKind) async throws {
        let capture = Capture.pictures(2, at: 0, batch: batch)
        let store = try await kind.make([capture])

        try await startUpload(of: capture, in: store)
        #expect(try await media(in: store).map(\.uploadID) == [upload, nil])
        #expect(try await store.record(.finished(uploadID: upload, assetID: "asset")))

        let files = try await media(in: store)
        #expect(files.map(\.assetID) == ["asset", nil])
        #expect(files.map(\.uploadID) == [nil, nil])
        #expect(files.map(\.uploadedKind) == [.gif, nil])
    }

    /// Held at a sign-in and then released or resent: it's pending again, but that upload was for the other account.
    @Test(arguments: StoreKind.allCases)
    func anAnswerThatComesAfterAHoldIsNotSaved(kind: StoreKind) async throws {
        let capture = Capture.pictures(1, at: 0, batch: batch)
        let store = try await kind.make([capture])
        try await startUpload(of: capture, in: store)

        try await store.setStatus(.failed, failure: .heldAtSignIn, ids: [capture.id])
        #expect(try await store.record(.finished(uploadID: upload, assetID: "asset")) == false)
        try await store.setStatus(.pending, ids: [capture.id])
        #expect(try await store.record(.finished(uploadID: upload, assetID: "asset")) == false)

        #expect(try await store.all() == [capture])
    }

    @Test(arguments: StoreKind.allCases)
    func aNewStatusForgetsTheAssetIDs(kind: StoreKind) async throws {
        let capture = Capture.pictures(1, at: 0, batch: batch)
        let store = try await kind.make([capture])
        try await startUpload(of: capture, in: store)
        _ = try await store.record(.finished(uploadID: upload, assetID: "asset"))

        // Already pending, as when Resend is tapped twice: what's uploaded is still good.
        try await store.setStatus(.pending, ids: [capture.id])
        #expect(try await media(in: store).map(\.assetID) == ["asset"])
        try await store.setStatus(.failed, failure: .refused, ids: [capture.id])

        #expect(try await media(in: store) == capture.media)
    }

    /// Trying again after a lost answer makes a new upload, and only that one counts.
    @Test func onlyTheLatestUploadOfAFileCounts() async throws {
        let capture = Capture.pictures(1, at: 0, batch: batch)
        let store = InMemoryCaptureStore(seed: [capture])
        let file = try #require(capture.media?.first)
        let retry = UUID()
        try await startUpload(of: capture, in: store)
        _ = await store.record(.sending(fileName: file.fileName, uploadID: retry, kind: .picture))

        #expect(await store.record(.finished(uploadID: upload, assetID: "lost")) == false)
        #expect(await store.record(.finished(uploadID: retry, assetID: "asset")))

        #expect(try await media(in: store).map(\.assetID) == ["asset"])
    }

    @Test func aFileThatsUploadedOrGoneStartsNoOther() async throws {
        let capture = Capture.pictures(1, at: 0, batch: batch)
        let store = InMemoryCaptureStore(seed: [capture])
        let file = try #require(capture.media?.first)
        try await startUpload(of: capture, in: store)
        _ = await store.record(.finished(uploadID: upload, assetID: "asset"))
        let again = UploadChange.sending(fileName: file.fileName, uploadID: UUID(), kind: .picture)

        #expect(await store.record(again) == false)
        await store.delete(id: capture.id)
        #expect(await store.record(again) == false)
    }

    /// An idea goes whole or not at all.
    @Test(arguments: StoreKind.allCases)
    func aFileThatCantBeSentFailsItsWholeBatch(kind: StoreKind) async throws {
        let capture = Capture.pictures(2, at: 0, batch: batch)
        let note = Capture.text("What a flower", at: 1, batch: batch)
        let other = Capture.text("Another idea", at: 2, batch: UUID())
        let store = try await kind.make([capture, note, other])
        let file = try #require(capture.media?.first)
        try await startUpload(of: capture, in: store)

        let failed = UploadChange.failed(fileName: file.fileName, uploadID: upload, failure: .refusedMedia)
        #expect(try await store.record(failed))

        let captures = try await store.all().sorted { $0.createdAt < $1.createdAt }
        #expect(captures.map(\.status) == [.failed, .failed, .pending])
        #expect(captures.map(\.failure) == [.refusedMedia, .refusedMedia, nil])
        #expect(captures.first?.media == capture.media)
    }

    /// Such as Buffer refusing an upload for an organization that the account before was in.
    @Test func aFailureOfAnOldUploadFailsNothing() async throws {
        let capture = Capture.pictures(1, at: 0, batch: batch)
        let store = InMemoryCaptureStore(seed: [capture])
        let file = try #require(capture.media?.first)

        let failed = UploadChange.failed(fileName: file.fileName, uploadID: upload, failure: .refused)
        #expect(await store.record(failed) == false)

        #expect(await store.all() == [capture])
    }

    /// The wrappers hand it on, or nothing would ever be saved in the app.
    @Test func theStoresAroundItHandItOn() async throws {
        let capture = Capture.pictures(1, at: 0, batch: batch)
        let base = InMemoryCaptureStore(seed: [capture])
        let store = MediaCleaningCaptureStore(base: CappedCaptureStore(base: base), media: InMemoryMediaStore())

        try await startUpload(of: capture, in: store)

        #expect(try await media(in: base).map(\.uploadID) == [upload])
    }
}
