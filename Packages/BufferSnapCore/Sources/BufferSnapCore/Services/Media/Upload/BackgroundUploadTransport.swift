import Foundation
import OSLog
import Synchronization

/// An `UploadTransport` whose uploads go on without the app: `docs/decisions/161-background-uploads.md`.
///
/// The session does the sending, and this keeps what comes of it. Each upload has a record on disk from before it
/// starts until it's discarded, and an answer is saved there before iOS hears that it was received. So after a
/// relaunch, every upload is either answered, still under way, or one that iOS has lost. A lost one ends without an
/// answer, and the uploader sends that file again.
public final class BackgroundUploadTransport: UploadTransport {
    /// How long iOS gets, after a launch, to tell about uploads that ended before it. They come at once, if at all.
    private static let longestWait: TimeInterval = 10

    private struct State {
        var records: [UUID: UploadRecords.Record]
        var waiters: [UUID: [CheckedContinuation<Void, Never>]] = [:]
        /// Whether iOS has told everything since `collectAnswers()` last asked.
        var wasToldEverything = false
    }

    private let session: any UploadSession
    private let records: UploadRecords
    private let clock: any SubmissionClock
    private let state: Mutex<State>
    private let told = EventSubscribers<Void>()

    /// Connects to the session right away, so make it at every launch: iOS has nobody else to tell about the uploads of
    /// an earlier run.
    public init(
        session: any UploadSession,
        records: UploadRecords = UploadRecords(),
        clock: any SubmissionClock = SystemSubmissionClock()
    ) {
        self.session = session
        self.records = records
        self.clock = clock
        let found = records.all()
        state = Mutex(State(records: found))
        session.connect(to: self)
        let underWay = Set(found.filter { $0.value == .underWay }.keys)
        Task {
            await settle(underWay)
        }
    }

    // MARK: - UploadTransport

    public func start(_ upload: UploadRequest) async throws {
        // First, or a crash could leave an upload that nobody knows.
        try set(.underWay, for: upload.id)
        do {
            try session.start(upload)
        } catch {
            forget(upload.id)
            throw error
        }
    }

    public func knownUploads() async -> Set<UUID> {
        state.withLock { Set($0.records.keys) }
    }

    public func response(to id: UUID) async throws -> UploadResponse {
        await withCheckedContinuation { continuation in
            let isSettled = state.withLock { state in
                guard state.records[id] == .underWay else {
                    return true
                }
                state.waiters[id, default: []].append(continuation)
                return false
            }
            if isSettled {
                continuation.resume()
            }
        }
        switch state.withLock({ $0.records[id] }) {
        case .answered(let response):
            return response
        case .failed(let code):
            throw URLError(URLError.Code(rawValue: code))
        case .underWay, nil:
            throw UploadTransportError.unknownUpload
        }
    }

    public func discard(_ id: UUID) async {
        // The record first: an upload without one is stopped at the next launch, if the app dies here.
        if forget(id) == .underWay {
            await session.cancel(id)
        }
    }

    public func collectAnswers() async {
        await waitUntilToldEverything()
        state.withLock { $0.wasToldEverything = false }
    }

    // MARK: - What the session doesn't know

    /// Finds out what became of the uploads an earlier run of the app left, `underWay` by their records.
    private func settle(_ underWay: Set<UUID>) async {
        let running = await session.uploadsUnderWay()
        for id in running where state.withLock({ $0.records[id] == nil }) {
            // Its record went just before the app did.
            await session.cancel(id)
        }
        let missing = underWay.subtracting(running)
        guard !missing.isEmpty else {
            return
        }
        // They may have ended while the app was away, and iOS is about to say so.
        await waitUntilToldEverything()
        for id in missing {
            uploadEnded(id, .failure(URLError(.networkConnectionLost)))
        }
    }

    private func waitUntilToldEverything() async {
        let events = told.subscribe()
        guard !state.withLock({ $0.wasToldEverything }) else {
            return
        }
        await withTaskGroup { group in
            group.addTask {
                for await _ in events {
                    return
                }
            }
            group.addTask { [clock] in
                try? await clock.sleep(for: Self.longestWait)
            }
            await group.next()
            group.cancelAll()
        }
    }

    // MARK: - Records

    private func set(_ record: UploadRecords.Record, for id: UUID) throws {
        try state.withLock { state in
            try records.save(record, for: id)
            state.records[id] = record
        }
    }

    @discardableResult
    private func forget(_ id: UUID) -> UploadRecords.Record? {
        let (record, waiters) = state.withLock { state in
            records.remove(id)
            return (state.records.removeValue(forKey: id), state.waiters.removeValue(forKey: id))
        }
        resume(waiters)
        return record
    }

    private func resume(_ waiters: [CheckedContinuation<Void, Never>]?) {
        for waiter in waiters ?? [] {
            waiter.resume()
        }
    }
}

extension BackgroundUploadTransport: UploadSessionEvents {
    public func uploadEnded(_ id: UUID, _ result: Result<UploadResponse, URLError>) {
        let record: UploadRecords.Record =
            switch result {
            case .success(let response): .answered(response)
            case .failure(let error): .failed(code: error.errorCode)
            }
        let waiters = state.withLock { state -> [CheckedContinuation<Void, Never>]? in
            // Not if it was discarded, or ended already.
            guard state.records[id] == .underWay else {
                return nil
            }
            do {
                try records.save(record, for: id)
            } catch {
                // Good for as long as the app runs. After that the upload is a lost one, and the file goes again.
                Logger.submission.report(error, "Can't keep an answer")
            }
            state.records[id] = record
            return state.waiters.removeValue(forKey: id)
        }
        resume(waiters)
    }

    public func everythingWasTold() {
        state.withLock { $0.wasToldEverything = true }
        told.publish(())
    }
}
