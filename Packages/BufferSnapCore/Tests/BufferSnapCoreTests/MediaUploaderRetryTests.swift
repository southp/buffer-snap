import BufferSnapCore
import Foundation
import Testing

/// How often one file goes again, and what counts: `docs/decisions/161-uploads-apart-from-the-queue.md`.
struct MediaUploaderRetryTests {
    private let fixture = UploaderFixture()
    private var server: FakeUploadServer {
        fixture.server
    }

    private func upload(_ uploader: BufferMediaUploader) async {
        await uploader.upload([fixture.batch], organizationID: "org-1")
        await uploader.waitUntilIdle()
    }

    private static let serverTrouble: [FakeUploadServer.Answer] = [
        .response(UploadResponse(status: 408)), .response(UploadResponse(status: 500)),
        .response(UploadResponse(status: 503)),
        .response(UploadResponse(status: 201, body: Data("not JSON".utf8))),
    ]

    /// Ends the latest wait, and returns once the file called "a.jpg" went for the `count`th time.
    private func letItGoAgain(_ uploader: BufferMediaUploader, count: Int) async {
        fixture.clock.finishLatestSleep()
        #expect(await eventually { await server.names.count == count })
        await uploader.waitUntilIdle()
    }

    /// Offline can last for days, and nothing was sent.
    @Test func withoutAConnectionAFileWaitsHoweverOftenItFails() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let uploader = fixture.makeUploader(store: store)
        for _ in 0..<7 {
            await server.answer("a.jpg", with: .noConnection)
        }

        await upload(uploader)
        for (index, delay) in [5.0, 10, 20, 40, 80, 160, 320].enumerated() {
            #expect(await store.all().map(\.status) == [.pending])
            #expect(await fixture.clock.waitForSleep(number: index + 1) == delay)
            await letItGoAgain(uploader, count: index + 2)
        }

        #expect(try await store.assetIDs() == ["a.jpg/8"])
    }

    @Test(arguments: serverTrouble)
    func fourServerFailuresBackOffAndTheFifthTryCanStillWork(answer: FakeUploadServer.Answer) async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let uploader = fixture.makeUploader(store: store)
        await server.answer("a.jpg", with: answer, answer, answer, answer)

        await upload(uploader)
        for (index, delay) in [5.0, 10, 20, 40].enumerated() {
            #expect(await store.all().map(\.status) == [.pending])
            #expect(await fixture.clock.waitForSleep(number: index + 1) == delay)
            await letItGoAgain(uploader, count: index + 2)
        }

        #expect(try await store.assetIDs() == ["a.jpg/5"])
    }

    /// Like text. Each try can be a 100 MB video on someone's mobile data, so it can't go on for ever.
    @Test(arguments: serverTrouble)
    func theFifthServerFailureFailsTheIdeaAndResendStartsOver(answer: FakeUploadServer.Answer) async throws {
        let capture = try await fixture.capture("a.jpg")
        let store = InMemoryCaptureStore(seed: [capture])
        let uploader = fixture.makeUploader(store: store)
        await server.answer("a.jpg", with: answer, answer, answer, answer, answer)

        // Asking again ends each wait, and doesn't get it more tries.
        for _ in 0..<8 {
            await upload(uploader)
        }
        #expect(await server.names.count == SubmissionQueue.maxServerFailures)
        #expect(await store.all().map(\.failure) == [.serverTrouble])

        try await store.setStatus(.pending, ids: [capture.id])
        await server.answer("a.jpg", with: answer, answer, answer, answer)
        for _ in 0..<5 {
            await upload(uploader)
        }
        #expect(try await store.assetIDs() == ["a.jpg/10"])
    }

    /// Each file has tries of its own, or a batch of ten would use them up in one bad moment.
    @Test func serverFailuresCountPerFile() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg", "b.jpg")])
        let uploader = fixture.makeUploader(store: store)
        let error = FakeUploadServer.Answer.response(UploadResponse(status: 500))
        await server.answer("a.jpg", with: error, error, error)
        await server.answer("b.jpg", with: error, error, error)

        for _ in 0..<4 {
            await upload(uploader)
        }

        #expect(try await store.assetIDs() == ["a.jpg/4", "b.jpg/4"])
    }

    /// None of these is Buffer failing at this file.
    @Test func onlyAServerInTroubleCounts() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let uploader = fixture.makeUploader(store: store)
        let error = FakeUploadServer.Answer.response(UploadResponse(status: 500))
        await server.answer("a.jpg", with: error, .noConnection, error, .response(UploadResponse(status: 401)))
        await server.answer("a.jpg", with: error, .response(UploadResponse(status: 429)), error)
        await fixture.preparer.fail(with: .interrupted)
        await upload(uploader)
        await fixture.preparer.fail(with: nil)

        for _ in 0..<8 {
            fixture.clock.advance(by: 3600)
            await upload(uploader)
            #expect(await store.all().map(\.status) == [.pending])
        }

        #expect(try await store.assetIDs() == ["a.jpg/8"])
    }
}
