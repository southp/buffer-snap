import Foundation

// What the queue has to do with uploads: `docs/decisions/161-uploads-apart-from-the-queue.md`.
extension SubmissionQueue {
    /// Waits up to `seconds` for the uploads `run()` started, and then for the ideas that go because they're in. For
    /// when iOS gives the app a little time in the background: a picture's idea still goes, and a long video carries on
    /// without the app. Returns sooner once nothing is uploading, even if a file waits to be tried again, or when the
    /// caller is cancelled.
    public func finishUploads(within seconds: TimeInterval) async {
        await withTaskGroup { [uploader, clock] group in
            group.addTask {
                await uploader.waitUntilIdle()
            }
            group.addTask {
                try? await clock.sleep(for: seconds)
            }
            await group.next()
            group.cancelAll()
        }
        guard !Task.isCancelled else {
            return
        }
        // Joins a pass that the last file started, as an idea that's cut off halfway can end up in Buffer twice.
        await run()
    }

    /// How far each batch is whose files are going to Buffer right now, for "Sending 2 of 5". A batch that waits for
    /// anything isn't in it: its turn, a connection, a rate limit or a new sign-in. `.uploadsChanged` says when to ask
    /// again.
    public var uploadProgress: [Capture.BatchID: UploadProgress] {
        get async {
            await uploader.progress
        }
    }

    /// Whether pictures and videos need a new sign-in, as Buffer said that this one can't upload (#162). They stay
    /// pending, and text still goes. It's `false` again once someone signs in or out, and after a relaunch until the
    /// next upload. `.signInForMediaChanged` says when to ask again.
    public var needsSignInForMedia: Bool {
        get async {
            await uploader.needsNewSignIn
        }
    }

    /// The due batches that miss a file and that this pass can hand over, closed, so that every retry sends the same
    /// idea.
    func nextUploads() async throws -> [CaptureBatch] {
        let batches = try await planner.batchesToUpload(pending: store.pendingCaptures(), now: clock.now)
            .filter { !handedOver.contains($0.id) }
        guard !batches.isEmpty, await uploader.canStart(batches.map(\.id)) else {
            return []
        }
        try await store.closeOpenBatches(batches)
        return batches
    }

    func handOver(_ batches: [CaptureBatch], organizationID: String) async {
        guard !batches.isEmpty else {
            return
        }
        let ids = batches.map(\.id)
        handedOver.formUnion(ids)
        await uploader.upload(ids, organizationID: organizationID)
    }

    /// Listens to the uploader, from the first pass on. Nothing is uploaded before that.
    func followUploads() {
        guard uploadEvents == nil else {
            return
        }
        let events = uploader.events()
        uploadEvents = Task { [weak self] in
            for await event in events {
                await self?.uploaderReported(event)
            }
        }
    }

    private func uploaderReported(_ event: MediaUploadEvent) {
        switch event {
        case .progressChanged:
            subscribers.publish(.uploadsChanged)
        case .batchReady:
            _ = startDrain()
        case .batchFailed:
            subscribers.publish(.capturesChanged)
        case .signInNeedChanged:
            subscribers.publish(.signInForMediaChanged)
        case .sessionLost:
            subscribers.publish(.sessionLost)
        }
    }
}
