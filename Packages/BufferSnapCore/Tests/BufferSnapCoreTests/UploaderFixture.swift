import BufferSnapCore
import Foundation

/// Buffer's upload service as the uploader's tests need it. It knows files by the name a test gave them.
actor FakeUploadServer {
    enum Answer: Sendable {
        case response(UploadResponse)
        case noConnection
    }

    /// Every request that arrived, in order.
    private(set) var requests: [UploadRequest] = []
    private var answers: [String: [Answer]] = [:]
    private var held: [String: CheckedContinuation<Void, Never>] = [:]
    private var namesToHold: Set<String> = []

    /// The name of each file that arrived, in order.
    var names: [String] {
        requests.map(\.file.lastPathComponent)
    }

    /// Gives these answers to the next uploads of the file called `name`. After them, an upload works, and its asset is
    /// called after the file and how often it came, such as "a.jpg/1".
    func answer(_ name: String, with answers: Answer...) {
        self.answers[name, default: []] += answers
    }

    /// Holds the next upload of the file called `name` until `release(_:)`, even if it gets cancelled: an answer that's
    /// already on its way can't be stopped.
    func hold(_ name: String) {
        namesToHold.insert(name)
    }

    func release(_ name: String) {
        held.removeValue(forKey: name)?.resume()
    }

    func waitForHeld(_ name: String) async {
        while held[name] == nil {
            await Task.yield()
        }
    }

    func send(_ upload: UploadRequest) async throws -> UploadResponse {
        requests.append(upload)
        let name = upload.file.lastPathComponent
        let count = names.count { $0 == name }
        if namesToHold.remove(name) != nil {
            await withCheckedContinuation { held[name] = $0 }
        }
        guard answers[name]?.isEmpty == false, let answer = answers[name]?.removeFirst() else {
            return .created(assetID: "\(name)/\(count)")
        }
        switch answer {
        case .response(let response):
            return response
        case .noConnection:
            throw URLError(.notConnectedToInternet)
        }
    }
}

/// An uploader on fakes. The jitter is zero, so waits can be checked exactly.
struct UploaderFixture {
    let server = FakeUploadServer()
    let clock = ManualSubmissionClock()
    let media = InMemoryMediaStore()
    let preparer = MockMediaPreparer()
    let batch = UUID()

    /// Outlives an uploader that shares it, as a background session outlives the app.
    func makeTransport() -> InProcessUploadTransport {
        InProcessUploadTransport { [server] in
            try await server.send($0)
        }
    }

    func makeUploader(
        store: any CaptureStore,
        transport: (any UploadTransport)? = nil,
        auth: any AuthService = StubAuthService(hasSavedSession: true),
        preparer: (any MediaPreparer)? = nil
    ) -> BufferMediaUploader {
        BufferMediaUploader(
            store: store,
            media: media,
            preparer: preparer ?? self.preparer,
            transport: transport ?? makeTransport(),
            auth: auth,
            clock: clock,
            jitter: { 0 }
        )
    }

    /// A closed, pending capture of files with these names, such as "a.jpg".
    func capture(
        _ names: String...,
        at seconds: TimeInterval = 0,
        batch: Capture.BatchID? = nil
    ) async throws -> Capture {
        var files: [CaptureMedia] = []
        for name in names {
            files.append(try await media.add(copying: URL(filePath: "/\(name)")))
        }
        return Capture(
            kind: .photo,
            createdAt: Date(timeIntervalSinceReferenceDate: seconds),
            batchID: batch ?? self.batch,
            media: files
        )
    }
}

extension CaptureStore {
    /// The asset ID of every file, oldest capture first.
    func assetIDs() async throws -> [String?] {
        try await all().sorted { $0.createdAt < $1.createdAt }.flatMap { $0.media ?? [] }.map(\.assetID)
    }
}

/// Waits for something that other tasks bring about, and gives up after a while, so that a failing test ends.
func eventually(_ condition: @Sendable () async throws -> Bool) async rethrows -> Bool {
    let clock = ContinuousClock()
    let deadline = clock.now + .seconds(10)
    while try await !condition() {
        guard clock.now < deadline else {
            return false
        }
        try? await Task.sleep(for: .milliseconds(1))
    }
    return true
}
