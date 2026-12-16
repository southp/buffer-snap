import Foundation
import OSLog

/// The `MediaUploader` for Buffer. It prepares each file, hands it to an `UploadTransport`, and saves the asset ID as
/// soon as the answer is there.
///
/// Everything it does starts in `startWhatsNext()`, which compares the store, the transport and its own jobs. So one
/// place decides, whether a file is new, failed a moment ago, or was sent before a relaunch.
///
/// There's one of these, in the app's process, because it asks `AuthService` for tokens: see `AuthService`.
public actor BufferMediaUploader: MediaUploader {
    /// Files on their way at the same time: as many as one idea has, so that a whole idea can be with iOS before it
    /// freezes the app. They're prepared one by one, as that can take a lot of memory.
    public static let maxJobs = CaptureBatch.maxAttachments
    /// Rejected tokens in a row before it backs off. Buffer rejecting a brand new token won't change in a moment.
    private static let maxTokenRejections = 2

    private let store: any CaptureStore
    private let transport: any UploadTransport
    private let auth: any AuthService
    private let clock: any SubmissionClock

    /// What the queue asked for and isn't done, in that order.
    private var batchIDs: [Capture.BatchID] = []
    /// The one the ideas go to. Never stored, like the queue's.
    private var organizationID: String?
    private var jobs: [UUID: UploadJob] = [:]
    private let copies: PreparedCopies
    private var waits: UploadWaits
    private var tokenRejections = 0
    private var wakeTask: Task<Void, Never>?

    public private(set) var progress: [Capture.BatchID: UploadProgress] = [:]
    public private(set) var needsNewSignIn = false

    private var lookTask: Task<Void, Never>?
    private var isLookRequested = false
    /// Changes whenever a job ends or everything is cancelled, so a look can tell that what it read is out of date.
    private var revision = 0
    private let subscribers = EventSubscribers<MediaUploadEvent>()
    private let idleSubscribers = EventSubscribers<Void>()

    public init(
        store: any CaptureStore,
        media: any MediaStore,
        preparer: any MediaPreparer,
        transport: any UploadTransport,
        auth: any AuthService,
        clock: any SubmissionClock = SystemSubmissionClock(),
        backoff: SubmissionBackoff = SubmissionBackoff(),
        jitter: @escaping @Sendable () -> TimeInterval = { .random(in: 0...5) }
    ) {
        self.store = store
        copies = PreparedCopies(media: media, preparer: preparer)
        self.transport = transport
        self.auth = auth
        self.clock = clock
        waits = UploadWaits(backoff: backoff, jitter: jitter)
    }

    // MARK: - What's asked of it

    public func canStart(_ batchIDs: [Capture.BatchID]) -> Bool {
        !needsNewSignIn && (!batchIDs.allSatisfy(self.batchIDs.contains) || waits.hasBackoffs(at: clock.now))
    }

    public func upload(_ batchIDs: [Capture.BatchID], organizationID: String) {
        self.organizationID = organizationID
        self.batchIDs += batchIDs.filter { !self.batchIDs.contains($0) }
        waits.endBackoffs()
        look()
    }

    public func recheck() {
        look()
    }

    public func cancelAll() async {
        batchIDs = []
        organizationID = nil
        waits.stop()
        for id in jobs.keys {
            cancel(id)
        }
        revision += 1
        look()
        // Including those from an earlier run of the app, which have no job yet.
        for id in await transport.knownUploads() where !isInUse(id) {
            await transport.discard(id)
        }
    }

    public func sessionChanged() async {
        waits.reset()
        tokenRejections = 0
        if needsNewSignIn {
            needsNewSignIn = false
            subscribers.publish(.signInNeedChanged)
        }
        await cancelAll()
    }

    public func waitUntilIdle() async {
        let changes = idleSubscribers.subscribe()
        guard !isIdle else {
            return
        }
        // Ends when the caller is cancelled too.
        for await _ in changes where isIdle {
            return
        }
    }

    public nonisolated func events() -> AsyncStream<MediaUploadEvent> {
        subscribers.subscribe()
    }

    private var isIdle: Bool {
        jobs.isEmpty && lookTask == nil
    }

    // MARK: - Deciding what's next

    /// Looks at what there is to do, once more if it's already looking.
    private func look() {
        isLookRequested = true
        guard lookTask == nil else {
            return
        }
        lookTask = Task {
            while isLookRequested {
                isLookRequested = false
                await startWhatsNext()
            }
            lookTask = nil
            if jobs.isEmpty {
                idleSubscribers.publish(())
            }
        }
    }

    private func startWhatsNext() async {
        let revision = revision
        let known = await transport.knownUploads()
        let pending: [Capture]
        do {
            pending = try await store.pendingCaptures()
        } catch {
            Logger.submission.report(error, "Can't read what to upload")
            if !batchIDs.isEmpty {
                waits.pauseAfterFailure(at: clock.now)
                scheduleWake()
            }
            return
        }
        guard revision == self.revision else {
            isLookRequested = true
            return
        }
        // Grouped by what's stored with each capture, so the window doesn't matter: these are all closed.
        let batches = CaptureBatch.batches(of: pending, window: 0).filter { batchIDs.contains($0.id) }
        let missing = batches.flatMap { batch in batch.mediaToUpload.map { (file: $0, batchID: batch.id) } }
        let missingNames = Set(missing.map(\.file.fileName))
        batchIDs = batchIDs.filter { id in batches.contains { $0.id == id && !$0.mediaToUpload.isEmpty } }
        waits.keepOnly(missingNames)
        for (id, job) in jobs where !missingNames.contains(job.file.fileName) {
            // Deleted, held, or its batch failed for another file.
            cancel(id)
        }
        if !needsNewSignIn, !waits.isPaused(at: clock.now), let organizationID {
            start(missing.filter { isReady($0.file) }, known: known, organizationID: organizationID)
        }
        updateProgress(of: batches)
        scheduleWake()
        if batches.contains(where: \.mediaToUpload.isEmpty) {
            subscribers.publish(.batchReady)
        }
        await cleanUp(known: known, pending: pending, missingNames: missingNames)
    }

    private func isReady(_ file: CaptureMedia) -> Bool {
        let isUnderWay = jobs.values.contains { !$0.isCancelled && $0.file.fileName == file.fileName }
        return !isUnderWay && !waits.isWaiting(file.fileName, at: clock.now)
    }

    private func start(
        _ files: [(file: CaptureMedia, batchID: Capture.BatchID)],
        known: Set<UUID>,
        organizationID: String
    ) {
        let room = Self.maxJobs - jobs.values.count { !$0.isCancelled }
        for (file, batchID) in files.prefix(max(room, 0)) {
            let id = UUID()
            // Sent before a relaunch, or its answer couldn't be saved. Sending it again would be for nothing.
            let sent = file.uploadID.flatMap { known.contains($0) ? $0 : nil }
            jobs[id] = UploadJob(file: file, batchID: batchID, uploadID: sent)
            jobs[id]?.task = Task {
                await work(on: file, as: id, sent: sent, organizationID: organizationID)
                jobs[id] = nil
                self.revision += 1
                look()
            }
        }
    }

    private func updateProgress(of batches: [CaptureBatch]) {
        let active = Set(jobs.values.filter { !$0.isCancelled }.map(\.batchID))
        var new: [Capture.BatchID: UploadProgress] = [:]
        for batch in batches where active.contains(batch.id) {
            new[batch.id] = UploadProgress(of: batch)
        }
        if new != progress {
            progress = new
            subscribers.publish(.progressChanged)
        }
    }

    /// Drops what nothing needs: uploads no file waits for, and copies of files that are in or gone.
    private func cleanUp(known: Set<UUID>, pending: [Capture], missingNames: Set<String>) async {
        let awaited = Set(pending.flatMap { $0.media ?? [] }.compactMap(\.uploadID))
        for id in known.subtracting(awaited) where !isInUse(id) {
            await transport.discard(id)
        }
        await copies.keepOnly(missingNames)
        // Only a look starts jobs, and this is one, so nothing can begin to need a copy meanwhile. An upload that went
        // on without the app may still be reading its copy.
        if jobs.isEmpty, known.isDisjoint(with: awaited) {
            await copies.deleteLeftOvers()
        }
    }

    private func isInUse(_ uploadID: UUID) -> Bool {
        jobs.values.contains { !$0.isCancelled && $0.uploadID == uploadID }
    }

    private func cancel(_ id: UUID) {
        guard let job = jobs[id], !job.isCancelled else {
            return
        }
        jobs[id]?.isCancelled = true
        job.task?.cancel()
        if let uploadID = job.uploadID {
            // Ends the wait for its answer.
            Task {
                await transport.discard(uploadID)
            }
        }
    }

    /// Looks again when the next wait is over.
    private func scheduleWake() {
        wakeTask?.cancel()
        wakeTask = nil
        let now = clock.now
        guard !batchIDs.isEmpty, !needsNewSignIn, let end = waits.nextEnd(after: now) else {
            return
        }
        wakeTask = Task {
            do {
                try await clock.sleep(for: end.timeIntervalSince(now))
            } catch {
                return
            }
            look()
        }
    }
}

// MARK: - One file

extension BufferMediaUploader {
    private func work(on file: CaptureMedia, as job: UUID, sent: UUID?, organizationID: String) async {
        var uploadID = sent
        do {
            var token: String?
            if uploadID == nil {
                let copy = try await copies.copy(of: file)
                let accessToken = try await auth.validAccessToken()
                try Task.checkCancellation()
                let new = UUID()
                jobs[job]?.uploadID = new
                uploadID = new
                token = accessToken
                // Saved first, so that even after a crash there's no upload the app can't recognize.
                let change = UploadChange.sending(fileName: file.fileName, uploadID: new, kind: copy.kind)
                guard try await store.record(change) else {
                    return
                }
                try Task.checkCancellation()
                let request = BufferUpload.request(for: copy, organizationID: organizationID, accessToken: accessToken)
                try await transport.start(UploadRequest(id: new, request: request, file: copy.url))
                // A cancel that came just before it started had nothing to stop.
                try Task.checkCancellation()
            }
            guard let uploadID else {
                return
            }
            let response = try await transport.response(to: uploadID)
            try Task.checkCancellation()
            guard await settle(UploadAnswer(response), to: uploadID, for: file, token: token) else {
                // The transport keeps the answer, and the next try asks for it again.
                return
            }
        } catch {
            if !Task.isCancelled {
                await recover(from: error, for: file)
            }
        }
        if let uploadID {
            await transport.discard(uploadID)
        }
    }

    /// Does what `answer` asks for, and says whether that's done: not if it couldn't be saved.
    private func settle(
        _ answer: UploadAnswer,
        to uploadID: UUID,
        for file: CaptureMedia,
        token: String?
    ) async -> Bool {
        switch answer {
        case .uploaded(let assetID):
            return await save(.finished(uploadID: uploadID, assetID: assetID))
        case .refused(let failure):
            Logger.submission.error("Buffer refused a file: \(failure.rawValue, privacy: .public)")
            return await save(.failed(fileName: file.fileName, uploadID: uploadID, failure: failure))
        case .needsNewSignIn:
            if !needsNewSignIn {
                Logger.submission.notice("This sign-in can't upload")
                needsNewSignIn = true
                subscribers.publish(.signInNeedChanged)
            }
        case .unauthorized:
            await countRejection(of: token)
        case .rateLimited(let retryAfter):
            let delay = waits.startRateLimit(retryAfter: retryAfter, at: clock.now)
            Logger.submission.notice("Uploads are rate limited for \(delay, privacy: .public)s")
        case .serverTrouble:
            // This file's alone: the others may well work.
            guard waits.serverFailed(file.fileName, at: clock.now) else {
                return await save(.failed(fileName: file.fileName, uploadID: uploadID, failure: .serverTrouble))
            }
        }
        return true
    }

    private func save(_ change: UploadChange) async -> Bool {
        do {
            let isSaved = try await store.record(change)
            waits.succeeded()
            tokenRejections = 0
            if case .failed(let fileName, _, _) = change {
                waits.forget(fileName)
                if isSaved {
                    subscribers.publish(.batchFailed)
                }
            }
            return true
        } catch {
            Logger.submission.report(error, "Can't save an upload")
            waits.pauseAfterFailure(at: clock.now)
            return false
        }
    }

    private func countRejection(of token: String?) async {
        tokenRejections += 1
        if tokenRejections >= Self.maxTokenRejections {
            tokenRejections = 0
            waits.pauseAfterFailure(at: clock.now)
        }
        // Unknown if it went before a relaunch. The next try finds out about the token there is now.
        if let token {
            await auth.accessTokenRejected(token)
        }
    }

    private func recover(from error: any Error, for file: CaptureMedia) async {
        switch error {
        case MediaPreparationError.failed(let failure):
            // With the upload ID the file had, so this can't fail a capture that was held and resent meanwhile.
            if await !save(.failed(fileName: file.fileName, uploadID: file.uploadID, failure: failure)) {
                waits.wait(for: file.fileName, endsEarly: true, at: clock.now)
            }
        case MediaPreparationError.interrupted:
            // May be for lack of memory, so nothing makes this come sooner.
            waits.wait(for: file.fileName, endsEarly: false, at: clock.now)
        case let error as AuthError where error.requiresSignIn:
            // Nothing can go, and the queue asks again once there's a session.
            batchIDs = []
            if error == .sessionExpired {
                subscribers.publish(.sessionLost)
            }
        default:
            // No connection, no token for now, or a store that can't be written. Nothing there is about the file.
            Logger.submission.report(error, "Can't upload for now")
            waits.pauseAfterFailure(at: clock.now)
        }
    }
}
