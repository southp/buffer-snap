import BufferSnapCore
import Foundation
import Synchronization
import Testing

struct TestError: Error {}

/// An `AuthService` that fails as a test says, for testing how models react.
actor StubAuthService: AuthService {
    private let savedSession: Mutex<Bool>
    private var signInError: (any Error)?
    private var signOutError: (any Error)?
    private var tokenError: (any Error)?
    private var onValidAccessToken: (@Sendable () async -> Void)?

    init(
        hasSavedSession: Bool = false,
        signInError: (any Error)? = nil,
        signOutError: (any Error)? = nil,
        tokenError: (any Error)? = nil
    ) {
        savedSession = Mutex(hasSavedSession)
        self.signInError = signInError
        self.signOutError = signOutError
        self.tokenError = tokenError
    }

    nonisolated func hasSavedSession() -> Bool {
        savedSession.withLock { $0 }
    }

    /// What `hasSavedSession()` answers from now on, as when a Keychain that couldn't be read at launch can be.
    nonisolated func setHasSavedSession(_ hasSavedSession: Bool) {
        savedSession.withLock { $0 = hasSavedSession }
    }

    func setTokenError(_ error: (any Error)?) {
        tokenError = error
    }

    /// Runs `action` in the middle of each `validAccessToken()`, so a test can act while one is in flight.
    func setOnValidAccessToken(_ action: @escaping @Sendable () async -> Void) {
        onValidAccessToken = action
    }

    func signIn() async throws {
        if let signInError {
            throw signInError
        }
    }

    func signOut() async throws {
        if let signOutError {
            throw signOutError
        }
    }

    func validAccessToken() async throws -> String {
        await onValidAccessToken?()
        if let tokenError {
            throw tokenError
        }
        return "stub-access-token"
    }

    func accessTokenRejected(_ token: String) {}
}

/// A `CaptureStore` that returns `captures` but fails every write.
struct ReadOnlyCaptureStore: CaptureStore {
    let captures: [Capture]

    func all() async throws -> [Capture] {
        captures
    }

    func add(_ captures: [Capture]) async throws {
        throw TestError()
    }

    func delete(id: Capture.ID) async throws {
        throw TestError()
    }

    func deleteSubmitted() async throws {
        throw TestError()
    }

    func setStatus(_ status: Capture.Status, failure: Capture.Failure?, ids: Set<Capture.ID>) async throws {
        throw TestError()
    }

    func assignBatches(_ batchIDs: [Capture.ID: Capture.BatchID]) async throws {
        throw TestError()
    }

    func record(_ change: UploadChange) async throws -> Bool {
        throw TestError()
    }
}

/// A `CaptureStore` that can't be read or written.
struct UnreadableCaptureStore: CaptureStore {
    func all() async throws -> [Capture] {
        throw TestError()
    }

    func add(_ captures: [Capture]) async throws {
        throw TestError()
    }

    func delete(id: Capture.ID) async throws {
        throw TestError()
    }

    func deleteSubmitted() async throws {
        throw TestError()
    }

    func setStatus(_ status: Capture.Status, failure: Capture.Failure?, ids: Set<Capture.ID>) async throws {
        throw TestError()
    }

    func assignBatches(_ batchIDs: [Capture.ID: Capture.BatchID]) async throws {
        throw TestError()
    }

    func record(_ change: UploadChange) async throws -> Bool {
        throw TestError()
    }
}

/// A `CaptureStore` whose reads or deletes fail while a test says so, so one kind of action can fail and another work.
actor SwitchableCaptureStore: CaptureStore {
    let base: InMemoryCaptureStore
    private var isFailingReads = false
    private var isFailingDeletes = false

    init(seed: [Capture] = []) {
        base = InMemoryCaptureStore(seed: seed)
    }

    func failReads(_ isFailing: Bool) {
        isFailingReads = isFailing
    }

    func failDeletes(_ isFailing: Bool) {
        isFailingDeletes = isFailing
    }

    func all() async throws -> [Capture] {
        if isFailingReads {
            throw TestError()
        }
        return await base.all()
    }

    func add(_ captures: [Capture]) async throws {
        await base.add(captures)
    }

    func delete(id: Capture.ID) async throws {
        if isFailingDeletes {
            throw TestError()
        }
        await base.delete(id: id)
    }

    func deleteSubmitted() async throws {
        await base.deleteSubmitted()
    }

    func setStatus(_ status: Capture.Status, failure: Capture.Failure?, ids: Set<Capture.ID>) async throws {
        await base.setStatus(status, failure: failure, ids: ids)
    }

    func assignBatches(_ batchIDs: [Capture.ID: Capture.BatchID]) async throws {
        await base.assignBatches(batchIDs)
    }

    func record(_ change: UploadChange) async throws -> Bool {
        await base.record(change)
    }
}

extension Capture {
    /// A capture made `seconds` after a fixed reference date, so tests can order captures by age.
    static func at(_ seconds: TimeInterval, kind: Kind = .text) -> Capture {
        Capture(kind: kind, createdAt: Date(timeIntervalSinceReferenceDate: seconds))
    }
}

/// A `CaptureStore` that runs `onAdd` in the middle of each `add`, so a test can act while a write is in flight, and
/// `onNextClose` in the middle of the next write that closes a batch.
actor HookedCaptureStore: CaptureStore {
    let base: InMemoryCaptureStore
    private var onAdd: (@Sendable () async -> Void)?
    private var onNextClose: (@Sendable () async -> Void)?

    init(seed: [Capture] = []) {
        base = InMemoryCaptureStore(seed: seed)
    }

    func setOnNextClose(_ onNextClose: @escaping @Sendable () async -> Void) {
        self.onNextClose = onNextClose
    }

    func setOnAdd(_ onAdd: @escaping @Sendable () async -> Void) {
        self.onAdd = onAdd
    }

    func all() async throws -> [Capture] {
        await base.all()
    }

    func add(_ captures: [Capture]) async throws {
        await onAdd?()
        await base.add(captures)
    }

    func delete(id: Capture.ID) async throws {
        await base.delete(id: id)
    }

    func deleteSubmitted() async throws {
        await base.deleteSubmitted()
    }

    func setStatus(_ status: Capture.Status, failure: Capture.Failure?, ids: Set<Capture.ID>) async throws {
        await base.setStatus(status, failure: failure, ids: ids)
    }

    func assignBatches(_ batchIDs: [Capture.ID: Capture.BatchID]) async throws {
        let action = onNextClose
        onNextClose = nil
        await action?()
        await base.assignBatches(batchIDs)
    }

    func record(_ change: UploadChange) async throws -> Bool {
        await base.record(change)
    }
}

/// How long a test waits for something before it gives up. Only a test that fails waits this long, so it's generous:
/// CI's three cores run hundreds of tests at once, and a few seconds weren't enough there.
let patience = Duration.seconds(60)

/// Waits for a model to catch up with something a mock just delivered, and records an issue if it never does.
@MainActor
func waitFor(_ condition: @MainActor () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
    let clock = ContinuousClock()
    let deadline = clock.now + patience
    while !condition() && clock.now < deadline {
        try? await Task.sleep(for: .milliseconds(1))
    }
    #expect(condition(), sourceLocation: sourceLocation)
}

/// A `DictationClock` that only moves when a test says so. A sleep ends once the clock reaches its deadline, at once if
/// it already has, so it doesn't matter whether a sleep begins before or after the advance that passes its deadline.
final class ManualDictationClock: DictationClock {
    private let time = Mutex(Date(timeIntervalSinceReferenceDate: 1_000_000))

    var now: Date {
        time.withLock { $0 }
    }

    func advance(by seconds: TimeInterval) {
        time.withLock { $0 = $0.addingTimeInterval(seconds) }
    }

    func sleep(until deadline: Date) async throws {
        while now < deadline {
            try await Task.sleep(for: .milliseconds(1))
        }
    }
}
