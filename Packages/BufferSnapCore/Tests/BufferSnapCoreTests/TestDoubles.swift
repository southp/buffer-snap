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

/// An `AuthService` whose `signIn()` a test can fail once or hold open.
actor ControllableSignInAuthService: AuthService {
    private(set) var signInCount = 0
    private var nextError: (any Error)?
    private var isHolding = false
    private var held: CheckedContinuation<Void, Never>?
    private let savedSession = Mutex(false)

    nonisolated func hasSavedSession() -> Bool {
        savedSession.withLock { $0 }
    }

    /// What `hasSavedSession()` answers from now on, as when a sign-in has saved its session but not yet returned.
    nonisolated func setHasSavedSession(_ hasSavedSession: Bool) {
        savedSession.withLock { $0 = hasSavedSession }
    }

    func failNextSignIn(with error: any Error) {
        nextError = error
    }

    func holdNextSignIn() {
        isHolding = true
    }

    func releaseSignIn() {
        held?.resume()
        held = nil
    }

    func waitForHeldSignIn() async {
        while held == nil {
            await Task.yield()
        }
    }

    func signIn() async throws {
        signInCount += 1
        if isHolding {
            isHolding = false
            await withCheckedContinuation { held = $0 }
        }
        if let error = nextError {
            nextError = nil
            throw error
        }
    }

    func signOut() {}

    func validAccessToken() -> String {
        "stub-access-token"
    }

    func accessTokenRejected(_ token: String) {}
}

/// An `IdeasAtSignIn` that counts what's asked of it.
actor StubIdeasAtSignIn: IdeasAtSignIn {
    private let heldIdeas: Int
    private let holdError: (any Error)?
    private var onHold: (@Sendable () async -> Void)?
    private(set) var holdCount = 0
    private(set) var sendCount = 0
    private(set) var releaseCount = 0
    private(set) var signInsAtHold: [Int] = []
    private(set) var sessionChangeCount = 0

    init(heldIdeas: Int = 0, holdError: (any Error)? = nil) {
        self.heldIdeas = heldIdeas
        self.holdError = holdError
    }

    func setOnHold(_ onHold: @escaping @Sendable () async -> Void) {
        self.onHold = onHold
    }

    func recordSignInsAtHold(_ count: Int) {
        signInsAtHold.append(count)
    }

    func holdPendingCaptures() async throws {
        await onHold?()
        if let holdError {
            throw holdError
        }
        holdCount += 1
    }

    func sessionChanged() {
        sessionChangeCount += 1
    }

    func heldIdeaCount() -> Int {
        heldIdeas
    }

    func sendHeldIdeas() {
        sendCount += 1
    }

    func releaseHeldCaptures() {
        releaseCount += 1
    }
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

/// A `CaptureStore` that runs `onAdd` in the middle of each `add`, so a test can act while a write is in flight.
actor HookedCaptureStore: CaptureStore {
    let base = InMemoryCaptureStore()
    private var onAdd: (@Sendable () async -> Void)?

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
        await base.assignBatches(batchIDs)
    }

    func record(_ change: UploadChange) async throws -> Bool {
        await base.record(change)
    }
}

/// Waits for a model to catch up with something a mock just delivered, and records an issue if it never does.
@MainActor
func waitFor(_ condition: @MainActor () -> Bool, sourceLocation: SourceLocation = #_sourceLocation) async {
    let clock = ContinuousClock()
    let deadline = clock.now + .seconds(5)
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
