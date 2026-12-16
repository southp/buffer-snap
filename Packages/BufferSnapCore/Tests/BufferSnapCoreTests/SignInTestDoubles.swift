import BufferSnapCore
import Synchronization

/// An `AuthService` whose `signIn()` a test can fail once or hold open.
actor ControllableSignInAuthService: AuthService {
    private(set) var signInCount = 0
    private var nextError: (any Error)?
    private var tokenError: (any Error)?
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

    /// What `validAccessToken()` throws from now on, or `nil` for a token.
    func setTokenError(_ error: (any Error)?) {
        tokenError = error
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

    func validAccessToken() throws -> String {
        if let tokenError {
            throw tokenError
        }
        return "stub-access-token"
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
    /// What's asked of it for a sign-in while signed in, in order.
    private(set) var pauseCalls: [PauseCall] = []

    enum PauseCall: Sendable {
        case pause
        case hold
        case releaseHeldWhilePaused
        case resume
    }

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
        pauseCalls.append(.hold)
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

    func pauseSending() {
        pauseCalls.append(.pause)
    }

    func releaseCapturesHeldWhilePaused() {
        pauseCalls.append(.releaseHeldWhilePaused)
    }

    func resumeSending() {
        pauseCalls.append(.resume)
    }
}
