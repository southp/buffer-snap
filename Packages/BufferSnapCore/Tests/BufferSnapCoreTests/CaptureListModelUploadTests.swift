import BufferSnapCore
import Foundation
import Testing

/// How far uploads are, as the list shows it while the queue sends.
@MainActor
struct CaptureListModelUploadTests {
    private let fixture = UploaderFixture()

    /// It counts up file by file without the list asking, and a batch that's done isn't in it any more.
    @Test func followsAnUploadUntilItsSent() async throws {
        let capture = try await fixture.capture("a.jpg", "b.jpg")
        let store = InMemoryCaptureStore(seed: [capture])
        let queue = SubmissionQueue(
            store: store,
            auth: StubAuthService(hasSavedSession: true),
            client: MockBufferClient(),
            uploader: fixture.makeUploader(store: store)
        )
        let model = CaptureListModel(store: store, submissions: queue)
        await fixture.server.hold("a.jpg")
        await fixture.server.hold("b.jpg")
        let following = Task {
            await model.loadAndFollowChanges()
        }
        defer {
            following.cancel()
        }

        await queue.run()
        #expect(await eventually { await model.uploadProgress == [fixture.batch: UploadProgress(done: 0, total: 2)] })

        await fixture.server.waitForHeld("a.jpg")
        await fixture.server.release("a.jpg")
        #expect(await eventually { await model.uploadProgress == [fixture.batch: UploadProgress(done: 1, total: 2)] })

        await fixture.server.waitForHeld("b.jpg")
        await fixture.server.release("b.jpg")
        #expect(await eventually { await model.captures.map(\.status) == [.submitted] })
        #expect(await eventually { await model.uploadProgress.isEmpty })
    }
}
