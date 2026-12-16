import BufferSnapCore
import Foundation
import Testing
import UIKit

@testable import BufferSnap

/// What a saved dictation and an ended camera session run while iOS still gives the app time.
struct BackgroundSubmissionTests {
    /// The queue's own pass returns while uploads go on, and the app could be frozen in the middle of them.
    @Test func sendingReturnsOnceThePicturesIdeaIsSent() async throws {
        let buffer = MockBufferClient()
        let environment = AppEnvironment(
            captureStore: InMemoryCaptureStore(),
            uploadTransport: InProcessUploadTransport.mock(delay: 0.2),
            auth: MockAuthService(hasSavedSession: true),
            bufferClient: buffer,
            connectivity: MockConnectivityMonitor(),
            batchWindow: InMemoryBatchWindowSetting(window: 300)
        )
        let file = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).png")
        defer {
            try? FileManager.default.removeItem(at: file)
        }
        let image = UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8)).image { _ in }
        try #require(image.pngData()).write(to: file)
        let picture = try await environment.mediaStore.add(copying: file)
        try await environment.captureStore.add(Capture(kind: .photo, createdAt: .now - 3600, media: [picture]))

        await BackgroundSubmission.send(on: environment.submissions)

        #expect(await buffer.createdIdeas.count == 1)
    }
}
