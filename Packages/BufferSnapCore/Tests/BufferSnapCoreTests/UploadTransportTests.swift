import BufferSnapCore
import Foundation
import Testing

/// The promises every `UploadTransport` makes, on the one that ends with the app.
struct UploadTransportTests {
    private let upload = UploadRequest(
        id: UUID(), request: URLRequest(url: URL(filePath: "/")), file: URL(filePath: "/picture.jpg"))

    /// It may be needed again, if it couldn't be saved.
    @Test func anAnswerStaysUntilItsDiscarded() async throws {
        let transport = InProcessUploadTransport.mock(answers: [.created(assetID: "asset")])

        await transport.start(upload)

        #expect(try await transport.response(to: upload.id) == .created(assetID: "asset"))
        #expect(try await transport.response(to: upload.id) == .created(assetID: "asset"))
        #expect(await transport.knownUploads() == [upload.id])
        await transport.discard(upload.id)
        #expect(await transport.knownUploads().isEmpty)
        await #expect(throws: UploadTransportError.unknownUpload) {
            try await transport.response(to: upload.id)
        }
    }

    @Test func discardingStopsAnUploadAndWhoeverWaitsForIt() async throws {
        let transport = InProcessUploadTransport.mock(delay: 600)
        await transport.start(upload)
        let waiting = Task { [upload] in
            try await transport.response(to: upload.id)
        }

        await transport.discard(upload.id)

        await #expect(throws: (any Error).self) {
            try await waiting.value
        }
    }

    @Test func noAnswerIsAnError() async {
        let transport = InProcessUploadTransport { _ in
            throw URLError(.networkConnectionLost)
        }

        await transport.start(upload)

        await #expect(throws: URLError.self) {
            try await transport.response(to: upload.id)
        }
    }

    @Test func headersAreFoundHoweverTheyreWritten() {
        let response = UploadResponse(status: 429, headers: ["RETRY-after": "30"])

        #expect(response.header("Retry-After") == "30")
        #expect(response.header("WWW-Authenticate") == nil)
    }
}
