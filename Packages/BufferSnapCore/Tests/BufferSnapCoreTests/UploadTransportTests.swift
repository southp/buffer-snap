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

    /// The real one, down to what `URLSession` hands to the network.
    @Test func aURLSessionSendsTheFileAndGivesBackTheWholeAnswer() async throws {
        let fixtures = try MediaFixtures()
        defer {
            fixtures.remove()
        }
        let file = try fixtures.broken("media.jpg")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubbedUploads.self]
        let transport = InProcessUploadTransport.urlSession(URLSession(configuration: configuration))
        var request = URLRequest(url: try #require(URL(string: "https://uploads.example.com/uploads")))
        request.httpMethod = "POST"
        request.setValue("1.0.0", forHTTPHeaderField: "Tus-Resumable")

        await transport.start(UploadRequest(id: upload.id, request: request, file: file))
        let response = try await transport.response(to: upload.id)

        #expect(response.status == 403)
        #expect(response.header("www-authenticate") == "Bearer scope")
        #expect(response.body == Data("POST 1.0.0 not a picture".utf8))
    }

    /// A picture mustn't follow a redirect to wherever it points.
    @Test func uploadsFollowNoRedirects() {
        #expect(URLSession.forUploads().delegate is RefusesRedirects)
    }
}

/// Answers every request with what was in it.
private final class StubbedUploads: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let url = request.url,
            let response = HTTPURLResponse(
                url: url, statusCode: 403, httpVersion: nil, headerFields: ["WWW-Authenticate": "Bearer scope"])
        else {
            return
        }
        let version = request.value(forHTTPHeaderField: "Tus-Resumable") ?? ""
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("\(request.httpMethod ?? "") \(version) \(sentBody)".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    private var sentBody: String {
        guard let stream = request.httpBodyStream else {
            return ""
        }
        stream.open()
        defer {
            stream.close()
        }
        var buffer = [UInt8](repeating: 0, count: 1024)
        let count = stream.read(&buffer, maxLength: buffer.count)
        return String(bytes: buffer.prefix(max(count, 0)), encoding: .utf8) ?? ""
    }
}
