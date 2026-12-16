import BufferSnapCore
import Foundation
import Testing

/// `URLSession`'s part of it, on a session that a test can answer instead of the network.
struct URLSessionUploadsTests {
    private let folder = UploadRecordsFolder()

    /// Sends a small file to `address` with the real session code.
    private func send(to address: String) async throws -> UploadResponse {
        let fixtures = try MediaFixtures()
        defer {
            fixtures.remove()
            folder.remove()
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubbedUploads.self]
        let session = URLSessionUploads(configuration: configuration)
        let transport = BackgroundUploadTransport(session: session, records: folder.records)
        var request = URLRequest(url: try #require(URL(string: address)))
        request.httpMethod = "POST"
        request.setValue("1.0.0", forHTTPHeaderField: "Tus-Resumable")
        let upload = UploadRequest(id: UUID(), request: request, file: try fixtures.broken("media.jpg"))

        try await transport.start(upload)
        return try await transport.response(to: upload.id)
    }

    @Test func theFileIsSentAndTheWholeAnswerComesBack() async throws {
        let response = try await send(to: "https://uploads.example.com/uploads")

        #expect(response.status == 403)
        #expect(response.header("www-authenticate") == "Bearer scope")
        #expect(response.body == Data("POST 1.0.0 not a picture".utf8))
    }

    @Test func noConnectionIsAnError() async throws {
        await #expect(throws: URLError(.notConnectedToInternet)) {
            try await send(to: "https://offline.example.com/uploads")
        }
    }

    /// A background session follows redirects without asking, so an answer from anywhere else is no answer.
    @Test func anAnswerFromAnotherAddressCountsAsARedirect() async throws {
        let response = try await send(to: "https://redirected.example.com/uploads")

        #expect(response == UploadResponse(status: 307))
    }

    /// By its ID alone, as after a relaunch that's all there is.
    @Test func discardingStopsTheTask() async throws {
        let fixtures = try MediaFixtures()
        defer {
            fixtures.remove()
            folder.remove()
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubbedUploads.self]
        let session = URLSessionUploads(configuration: configuration)
        let transport = BackgroundUploadTransport(session: session, records: folder.records)
        let request = URLRequest(url: try #require(URL(string: "https://silent.example.com/uploads")))
        let upload = UploadRequest(id: UUID(), request: request, file: try fixtures.broken("media.jpg"))
        try await transport.start(upload)
        #expect(await session.uploadsUnderWay() == [upload.id])

        await transport.discard(upload.id)

        #expect(await eventually { await session.uploadsUnderWay().isEmpty })
    }

    /// `URLSession` would end the app over it.
    @Test func aFileThatsGoneIsAnErrorAndLeavesNoRecord() async throws {
        defer { folder.remove() }
        let session = URLSessionUploads(configuration: .ephemeral)
        let transport = BackgroundUploadTransport(session: session, records: folder.records)
        let request = URLRequest(url: URL(filePath: "/"))

        await #expect(throws: URLError(.cannotOpenFile)) {
            try await transport.start(UploadRequest(id: UUID(), request: request, file: URL(filePath: "/gone.jpg")))
        }
        #expect(folder.names.isEmpty)
    }

    @Test func theBackgroundSessionSendsNowWakesTheAppAndKeepsNothing() {
        let configuration = URLSessionConfiguration.backgroundUploads()

        #expect(configuration.identifier == URLSessionConfiguration.uploadsIdentifier)
        #expect(!configuration.isDiscretionary)
        #expect(configuration.sessionSendsLaunchEvents)
        #expect(configuration.httpCookieStorage == nil)
        #expect(!configuration.httpShouldSetCookies)
        #expect(configuration.urlCache == nil)
    }
}

/// Answers every request with what was in it, except on hosts that stand for trouble.
private final class StubbedUploads: URLProtocol {
    override static func canInit(with request: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        let host = request.url?.host()
        if host == "offline.example.com" {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        if host == "silent.example.com" {
            return
        }
        let address = host == "redirected.example.com" ? URL(string: "https://elsewhere.example.com/") : request.url
        guard let address,
            let response = HTTPURLResponse(
                url: address, statusCode: 403, httpVersion: nil, headerFields: ["WWW-Authenticate": "Bearer scope"])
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
