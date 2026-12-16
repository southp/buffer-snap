import BufferSnapCore
import Foundation
import Testing

struct AppEnvironmentTests {
    @Test func mockStoreStartsWithSeed() async throws {
        let seed = [Capture(kind: .photo, text: "Seeded")]
        let environment = AppEnvironment.mock(seed: seed)

        #expect(try await environment.captureStore.all() == seed)
    }

    /// The environment's queue works on its own store and auth: nothing else may build another.
    @Test func theQueueUsesTheEnvironmentsServices() async throws {
        let environment = AppEnvironment.mock(seed: [Capture(kind: .text, text: "An idea")])
        try await environment.auth.signIn()

        await environment.submissions.run()

        #expect(try await environment.captureStore.all().map(\.status) == [.submitted])
    }

    /// The queue must follow the setting the environment was given, or the list and the sends would disagree.
    @Test func theQueueUsesTheEnvironmentsWindow() async throws {
        let environment = AppEnvironment(
            captureStore: InMemoryCaptureStore(seed: [Capture(kind: .text, text: "An idea")]),
            auth: MockAuthService(hasSavedSession: true),
            bufferClient: MockBufferClient(),
            connectivity: MockConnectivityMonitor(),
            batchWindow: InMemoryBatchWindowSetting(window: 300)
        )

        await environment.submissions.run()

        #expect(try await environment.captureStore.all().map(\.status) == [.pending])
    }

    @Test func mockSignInSucceeds() async throws {
        let environment = AppEnvironment.mock(seed: [])

        try await environment.auth.signIn()
    }

    /// The queue and the uploader have to share the store with the clean-up in front, and the session.
    @Test func aSharedPictureBecomesAnIdeaThroughTheEnvironment() async throws {
        let client = MockBufferClient()
        let inbox = InMemoryMediaInbox()
        let environment = AppEnvironment(
            captureStore: InMemoryCaptureStore(),
            mediaInbox: inbox,
            uploadTransport: InProcessUploadTransport { _ in .created(assetID: "asset") },
            auth: MockAuthService(hasSavedSession: true),
            bufferClient: client,
            connectivity: MockConnectivityMonitor(),
            batchWindow: InMemoryBatchWindowSetting(window: BatchWindow.off)
        )
        let writer = await inbox.start(from: .share, at: .now)
        try writer.add(copying: URL(filePath: "/picture.jpg"))
        try writer.complete(at: .now)

        await environment.submissions.runThroughUploads()

        #expect(await client.createdMedia == [[IdeaMedia(assetID: "asset", kind: .picture)]])
        let captures = try await environment.captureStore.all()
        #expect(captures.map(\.status) == [.submitted])
        // Buffer has it now, so only the thumbnail stays.
        let file = try #require(captures.first?.media?.first)
        #expect(await environment.mediaStore.fileURL(for: file) == nil)
    }
}
