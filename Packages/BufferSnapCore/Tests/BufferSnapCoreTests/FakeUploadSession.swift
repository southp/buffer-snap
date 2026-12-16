import BufferSnapCore
import Foundation
import Synchronization

/// iOS's side of background uploads: it outlives the app, and tells whoever is connected what happened.
final class FakeUploadSession: UploadSession {
    private struct State {
        var events: (any UploadSessionEvents)?
        var requests: [UploadRequest] = []
        var underWay: Set<UUID> = []
        /// Ended while no app was there to hear it.
        var untold: [(id: UUID, result: Result<UploadResponse, URLError>)] = []
        var cancelled: [UUID] = []
    }

    private let state = Mutex(State())

    /// Every upload it was handed, in order.
    var requests: [UploadRequest] {
        state.withLock { $0.requests }
    }

    var cancelled: [UUID] {
        state.withLock { $0.cancelled }
    }

    func connect(to events: any UploadSessionEvents) {
        state.withLock { $0.events = events }
    }

    func uploadsUnderWay() async -> Set<UUID> {
        state.withLock { $0.underWay }
    }

    func start(_ upload: UploadRequest) throws {
        state.withLock { state in
            state.requests.append(upload)
            state.underWay.insert(upload.id)
        }
    }

    func cancel(_ id: UUID) async {
        let wasUnderWay = state.withLock { state in
            state.cancelled.append(id)
            return state.underWay.contains(id)
        }
        if wasUnderWay {
            end(id, with: .failure(URLError(.cancelled)))
        }
    }

    // MARK: - What a test makes happen

    /// The app is gone, and the uploads aren't.
    func appEnds() {
        state.withLock { $0.events = nil }
    }

    /// Buffer answered, or the upload failed. Without an app, iOS keeps that to itself for now.
    func end(_ id: UUID, with result: Result<UploadResponse, URLError>) {
        let events = state.withLock { state -> (any UploadSessionEvents)? in
            state.underWay.remove(id)
            if state.events == nil {
                state.untold.append((id, result))
            }
            return state.events
        }
        events?.uploadEnded(id, result)
    }

    /// iOS started the app again, and tells it what it missed.
    func tellEverything() {
        let (events, untold) = state.withLock { state in
            defer {
                state.untold = []
            }
            return (state.events, state.untold)
        }
        for (id, result) in untold {
            events?.uploadEnded(id, result)
        }
        events?.everythingWasTold()
    }

    func waitForRequests(_ count: Int) async {
        while requests.count < count {
            await Task.yield()
        }
    }
}

/// A folder for a test's upload records, which outlives the transport on it like the session does.
struct UploadRecordsFolder {
    let records = UploadRecords(
        directory: FileManager.default.temporaryDirectory.appending(path: "upload-records-\(UUID().uuidString)"))

    var names: [String] {
        (try? FileManager.default.contentsOfDirectory(atPath: records.directory.path(percentEncoded: false))) ?? []
    }

    /// Everything that's written there, as text.
    var contents: String {
        names.map { name in
            (try? String(contentsOf: records.directory.appending(path: name), encoding: .utf8)) ?? ""
        }.joined()
    }

    func remove() {
        try? FileManager.default.removeItem(at: records.directory)
    }
}
