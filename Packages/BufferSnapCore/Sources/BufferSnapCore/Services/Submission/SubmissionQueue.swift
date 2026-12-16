import Foundation
import OSLog

/// Sends pending captures to Buffer, one idea at a time, and keeps their status up to date.
///
/// Anything may call `run()` at any time. Only one send is ever in flight, as two would create the same idea twice.
/// A batch closes just before its first attempt, so every retry sends the same text, and whatever's saved after that
/// goes in the next one: `docs/decisions/45-batch-membership.md`.
/// What each failure leads to, and why: `docs/decisions/44-what-gets-retried.md` and
/// `docs/decisions/44-duplicate-ideas.md`.
///
/// Pictures and videos go up apart from this, through a `MediaUploader`, and a batch's idea goes once they're all in:
/// `docs/decisions/161-uploads-apart-from-the-queue.md`.
///
/// There's one of these, in the app's process, because it asks `AuthService` for tokens: see `AuthService`.
public actor SubmissionQueue {
    /// Server failures one capture gets before it shows as failed. Buffer may have acted on each of them, so without a
    /// limit a server that creates the idea and then answers 500 would fill someone's Buffer.
    public static let maxServerFailures = 5
    /// Rejected tokens in one pass before it stops. Buffer rejecting a brand new token won't change in a moment.
    private static let maxTokenRejections = 2

    let store: any CaptureStore
    let auth: any AuthService
    let client: any BufferClient
    let uploader: any MediaUploader
    let planner: SubmissionPlanner
    let clock: any SubmissionClock
    private let backoff: SubmissionBackoff
    private let jitter: @Sendable () -> TimeInterval
    let takeInMedia: @Sendable () async -> Bool

    private var drainTask: Task<Void, Never>?
    private var isRunRequested = false
    private var wakeTask: Task<Void, Never>?
    /// When the open batch goes, as of the last pass, if that's what the queue is waiting for.
    public private(set) var nextWindowEnd: Date?
    /// Whether the last pass stopped because Buffer couldn't be reached, until a pass gets an answer.
    public private(set) var isOffline = false
    /// When Buffer said it can be asked again, set by a rate-limited answer and cleared when the wait ends.
    private var rateLimitEnd: Date?
    private var failuresInARow = 0
    private var serverFailures: [Capture.ID: Int] = [:]
    /// Buffer has these, but saving that failed. Sending them again would be a sure duplicate, so nothing else goes
    /// until a write works.
    private var sentButUnsaved: Set<Capture.ID> = []
    let subscribers = EventSubscribers<Event>()

    // Looked up for each pass and never kept, so no session can use another's. It costs one request per pass.
    private var organizationID: String?
    private var tokenRejections = 0
    /// Batches this pass has handed to the uploader, so that a pass doesn't end their back-off over and over.
    var handedOver: Set<Capture.BatchID> = []
    /// Changes whenever captures may belong to another account from here on, so a pass can tell that its token doesn't.
    private var sessionGeneration = 0
    /// What was held since `pauseSending()`, or `nil` while nothing is paused.
    var heldWhilePaused: Set<Capture.ID>?
    var uploadEvents: Task<Void, Never>?

    /// `takeInMedia` adds what's waiting in the inbox to `store`, and says whether there was any.
    public init(
        store: any CaptureStore,
        auth: any AuthService,
        client: any BufferClient,
        uploader: any MediaUploader = MockMediaUploader(),
        planner: SubmissionPlanner = .noBatching,
        clock: any SubmissionClock = SystemSubmissionClock(),
        backoff: SubmissionBackoff = SubmissionBackoff(),
        // The guide's "little jitter": clients waiting out the same limit shouldn't all come back at the same instant.
        jitter: @escaping @Sendable () -> TimeInterval = { .random(in: 0...5) },
        takeInMedia: @escaping @Sendable () async -> Bool = { false }
    ) {
        self.store = store
        self.auth = auth
        self.client = client
        self.uploader = uploader
        self.planner = planner
        self.clock = clock
        self.backoff = backoff
        self.jitter = jitter
        self.takeInMedia = takeInMedia
    }

    deinit {
        uploadEvents?.cancel()
    }

    /// Sends what's pending, unless Buffer has asked to wait. A back-off doesn't stop this: only a rate limit does.
    ///
    /// Returns when the pass ends or the caller is cancelled. Uploads may go on after that:
    /// `finishUploads(within:)` waits for them. Cancelling only stops the waiting, not the send, because a request
    /// Buffer may have acted on shouldn't be abandoned just because a background task ran out of time.
    public func run() async {
        guard let task = startDrain() else {
            return
        }
        await task.waitUnlessCancelled()
    }

    /// Makes a failed batch pending again and starts sending it, as one idea and without waiting for any window, and
    /// doesn't wait for that to end. What's already sent stays that way, so a second tap can't send it twice:
    /// `docs/decisions/45-resend-and-delete.md`.
    public func resend(_ batchID: Capture.BatchID) async throws {
        let reopened = try await store.reopen(batchID)
        guard !reopened.isEmpty else {
            return
        }
        for id in reopened {
            serverFailures[id] = nil
        }
        subscribers.publish(.capturesChanged)
        _ = startDrain()
    }

    /// Until when Buffer has asked BufSnap to wait, or `nil` if it hasn't or that time has passed. Nothing goes to
    /// Buffer before then, whatever asks: Sync now, Send now and Resend only queue up for when it ends.
    public var rateLimitedUntil: Date? {
        guard let rateLimitEnd, clock.now < rateLimitEnd else {
            return nil
        }
        return rateLimitEnd
    }

    // MARK: - A pass through the queue

    func startDrain() -> Task<Void, Never>? {
        followUploads()
        guard rateLimitedUntil == nil, heldWhilePaused == nil else {
            return nil
        }
        if let drainTask {
            // It may already have read the store, so a capture saved just now could be missed without this.
            isRunRequested = true
            return drainTask
        }
        // Its own task, so a cancelled caller can't cancel a request in flight.
        let task = Task {
            await drain()
        }
        drainTask = task
        return task
    }

    private func drain() async {
        organizationID = nil
        tokenRejections = 0
        handedOver = []
        await takeInWaitingMedia()
        var step = Step.keepGoing
        while step == .keepGoing {
            step = await sendNextHandlingFailures()
            if step.isDoneForNow, isRunRequested {
                isRunRequested = false
                handedOver = []
                await takeInWaitingMedia()
                step = .keepGoing
            }
        }
        finish(with: step)
    }

    private func sendNextHandlingFailures() async -> Step {
        do {
            return try await sendNext()
        } catch AuthError.notSignedIn {
            // Never having signed in isn't a lost session: nothing to tell anyone, and no call to Buffer.
            return await closeDueBatchesWhileSignedOut().map { .waiting(until: $0) } ?? .nothingLeft
        } catch let error as AuthError where error.requiresSignIn {
            return .sessionLost
        } catch AuthError.network {
            return .offline
        } catch {
            // Offline during a refresh, Buffer's token endpoint having a bad moment, or a store that can't be read or
            // written. Nothing there says anything about the captures.
            Logger.submission.error("Stopping for now: \(String(describing: type(of: error)), privacy: .public)")
            return .retryLater
        }
    }

    private func sendNext() async throws -> Step {
        try await saveWhatWasSent()
        guard heldWhilePaused == nil else {
            return .nothingLeft
        }
        // Nothing to send or upload means no token and no request.
        let uploads = try await nextUploads()
        let upcoming = try await nextPlan()
        guard !uploads.isEmpty || upcoming.submission != nil else {
            return Step(doneFor: upcoming)
        }
        let generation = sessionGeneration
        let token = try await auth.validAccessToken()
        var sending: Submission?
        do {
            let organizationID = try await organizationID(token: token)
            // Read again now that there's a token: a capture held for an earlier sign-in mustn't leave on this one.
            let dueUploads = try await nextUploads()
            guard maySend(since: generation) else {
                return .keepGoing
            }
            await handOver(dueUploads, organizationID: organizationID)
            let plan = try await nextPlan()
            guard maySend(since: generation) else {
                return .keepGoing
            }
            guard let submission = plan.submission else {
                return Step(doneFor: plan)
            }
            sending = submission
            try await client.createIdea(
                text: submission.text,
                media: submission.media,
                organizationID: organizationID,
                accessToken: token
            )
            sentButUnsaved.formUnion(submission.captureIDs)
        } catch let error as BufferError {
            let captures = upcoming.submission?.captureIDs ?? uploads.flatMap { $0.captures.map(\.id) }
            return try await recover(from: error, token: token, sending: sending, upcoming: captures)
        }
        Logger.submission.info("Sent an idea")
        failuresInARow = 0
        tokenRejections = 0
        try await saveWhatWasSent()
        return .keepGoing
    }

    private func organizationID(token: String) async throws -> String {
        if let organizationID {
            return organizationID
        }
        let generation = sessionGeneration
        let fetched = try await client.firstOrganizationID(accessToken: token)
        if generation == sessionGeneration {
            organizationID = fetched
        }
        return fetched
    }

    /// From here on, what's pending may belong to another account: a pass under way starts over.
    func forgetAccount() {
        sessionGeneration += 1
        organizationID = nil
    }

    /// Whether a token from `generation` is still for the account that what's pending goes to, and nothing is paused.
    private func maySend(since generation: Int) -> Bool {
        generation == sessionGeneration && heldWhilePaused == nil
    }

    private func recover(
        from error: BufferError,
        token: String,
        sending: Submission?,
        upcoming: [Capture.ID]
    ) async throws -> Step {
        switch error {
        case .unauthorized:
            await auth.accessTokenRejected(token)
            tokenRejections += 1
            return tokenRejections < Self.maxTokenRejections ? .keepGoing : .retryLater
        case .rateLimited(let retryAfter):
            return .rateLimited(retryAfter: retryAfter)
        case .connection:
            return .offline
        case .serverTrouble:
            // Asking for the organization creates nothing, so only a failed send counts against a capture.
            guard let sending else {
                return .retryLater
            }
            return try await countServerFailure(of: sending)
        case .rejected(let reason):
            try await markFailed(sending?.captureIDs ?? upcoming, because: .refused, reason: reason)
            return .keepGoing
        }
    }

    private func countServerFailure(of submission: Submission) async throws -> Step {
        var failures = 0
        for id in submission.captureIDs {
            serverFailures[id, default: 0] += 1
            failures = max(failures, serverFailures[id, default: 0])
        }
        guard failures >= Self.maxServerFailures else {
            return .retryLater
        }
        try await markFailed(submission.captureIDs, because: .serverTrouble, reason: "Too many server failures")
        return .keepGoing
    }

    private func markFailed(_ ids: [Capture.ID], because failure: Capture.Failure, reason: String) async throws {
        Logger.submission.error("Marking a capture failed: \(reason, privacy: .public)")
        try await store.setStatus(.failed, failure: failure, ids: Set(ids))
        for id in ids {
            serverFailures[id] = nil
        }
        subscribers.publish(.capturesChanged)
    }

    private func saveWhatWasSent() async throws {
        guard !sentButUnsaved.isEmpty else {
            return
        }
        try await store.setStatus(.submitted, ids: sentButUnsaved)
        for id in sentButUnsaved {
            serverFailures[id] = nil
        }
        sentButUnsaved.removeAll()
        subscribers.publish(.capturesChanged)
    }

    /// Reads the store every time, so a capture deleted or held since the last send doesn't go. What's about to be sent
    /// is closed first, and if that can't be written, it doesn't go.
    private func nextPlan() async throws -> SubmissionPlan {
        let pending = try await store.pendingCaptures()
        let plan = planner.plan(pending: pending, now: clock.now)
        if case .send(let submission) = plan {
            try await store.close(submission, among: pending)
        }
        return plan
    }
}

// MARK: - Ending a pass

extension SubmissionQueue {
    /// Doesn't suspend, so no `run()` can slip in between the last read of the store and `drainTask` being cleared.
    private func finish(with step: Step) {
        drainTask = nil
        isRunRequested = false
        nextWindowEnd = nil
        if isOffline != (step == .offline) {
            isOffline = step == .offline
            subscribers.publish(.reachabilityChanged)
        }
        switch step {
        case .keepGoing, .nothingLeft:
            failuresInARow = 0
            wakeTask?.cancel()
            wakeTask = nil
        case .waiting(let date):
            failuresInARow = 0
            nextWindowEnd = date
            scheduleWake(after: max(date.timeIntervalSince(clock.now), 0))
        case .retryLater, .offline:
            failuresInARow += 1
            scheduleWake(after: backoff.delay(afterFailures: failuresInARow) + jitter())
        case .rateLimited(let retryAfter):
            startRateLimit(retryAfter: retryAfter)
        case .sessionLost:
            failuresInARow = 0
            wakeTask?.cancel()
            wakeTask = nil
            subscribers.publish(.sessionLost)
        }
    }

    /// Buffer asked to wait, whatever was asking: nothing goes to Buffer until the wait ends, and then a pass starts.
    func startRateLimit(retryAfter: TimeInterval?) {
        failuresInARow += 1
        let wait = (retryAfter ?? backoff.delay(afterFailures: failuresInARow)) + jitter()
        Logger.submission.notice("Rate limited for \(wait, privacy: .public)s")
        rateLimitEnd = clock.now.addingTimeInterval(wait)
        scheduleWake(after: wait)
        subscribers.publish(.rateLimitChanged)
    }

    private func scheduleWake(after delay: TimeInterval) {
        wakeTask?.cancel()
        wakeTask = Task {
            do {
                try await clock.sleep(for: delay)
            } catch {
                return
            }
            wake()
        }
    }

    private func wake() {
        if rateLimitEnd != nil {
            rateLimitEnd = nil
            subscribers.publish(.rateLimitChanged)
        }
        _ = startDrain()
    }
}
