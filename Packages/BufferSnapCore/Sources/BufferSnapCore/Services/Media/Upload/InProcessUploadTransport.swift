import Foundation

/// An `UploadTransport` whose uploads end with the app: after a relaunch it knows none.
///
/// `send` does the sending: `urlSession(_:)` for real, or whatever a test or the mocked app needs.
public actor InProcessUploadTransport: UploadTransport {
    private let send: @Sendable (UploadRequest) async throws -> UploadResponse
    private var uploads: [UUID: Task<UploadResponse, any Error>] = [:]

    public init(send: @escaping @Sendable (UploadRequest) async throws -> UploadResponse) {
        self.send = send
    }

    /// Sends with `session`, straight from the file.
    public static func urlSession(_ session: URLSession) -> InProcessUploadTransport {
        InProcessUploadTransport { upload in
            let (body, response) = try await session.upload(for: upload.request, fromFile: upload.file)
            guard let response = response as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            let headers = response.allHeaderFields.reduce(into: [String: String]()) { headers, field in
                headers["\(field.key)"] = "\(field.value)"
            }
            return UploadResponse(status: response.statusCode, headers: headers, body: body)
        }
    }

    public func start(_ upload: UploadRequest) {
        uploads[upload.id] = Task { [send] in
            try await send(upload)
        }
    }

    public func knownUploads() -> Set<UUID> {
        Set(uploads.keys)
    }

    public func response(to id: UUID) async throws -> UploadResponse {
        guard let upload = uploads[id] else {
            throw UploadTransportError.unknownUpload
        }
        let result = await upload.result
        guard uploads[id] != nil else {
            throw UploadTransportError.unknownUpload
        }
        return try result.get()
    }

    public func discard(_ id: UUID) {
        uploads.removeValue(forKey: id)?.cancel()
    }

    /// Nothing happens while the app is away.
    public func collectAnswers() {}
}

extension InProcessUploadTransport {
    /// Reaches no network, for tests, previews and the mocked app: after `delay` seconds, each upload gets the next of
    /// `answers`, and once they run out it succeeds with a made-up asset.
    public static func mock(answers: [UploadResponse] = [], delay: TimeInterval = 0) -> InProcessUploadTransport {
        let script = MockUploadAnswers(answers)
        return InProcessUploadTransport { _ in
            try await Task.sleep(for: .seconds(delay))
            return await script.next()
        }
    }
}

private actor MockUploadAnswers {
    private var answers: [UploadResponse]

    init(_ answers: [UploadResponse]) {
        self.answers = answers
    }

    func next() -> UploadResponse {
        answers.isEmpty ? .created(assetID: "mock-asset-\(UUID().uuidString)") : answers.removeFirst()
    }
}

extension UploadResponse {
    /// Buffer's answer to an upload that worked.
    public static func created(assetID: String) -> UploadResponse {
        UploadResponse(status: 201, body: Data(#"{"id":"\#(assetID)","status":"ready"}"#.utf8))
    }

    /// Buffer's answer to a sign-in from before BufSnap asked for uploads.
    public static let missingScope = UploadResponse(
        status: 403,
        headers: ["WWW-Authenticate": #"Bearer error="insufficient_scope", scope="assets:write""#]
    )
}

extension URLSession {
    /// For uploads: no cookies, no cache, and no redirects, so a picture can't end up anywhere but at Buffer. It waits
    /// longer than `forBufferAPI()`, as Buffer answers a large video only once it has made its thumbnail.
    public static func forUploads() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 120
        return URLSession(configuration: configuration, delegate: RefusesRedirects(), delegateQueue: nil)
    }
}
