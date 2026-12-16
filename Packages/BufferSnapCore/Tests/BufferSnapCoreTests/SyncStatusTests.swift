import BufferSnapCore
import Foundation
import Testing

/// The one-line answer to "did everything reach Buffer?". Timestamps are seconds after a fixed date.
struct SyncStatusTests {
    private let window: TimeInterval = 300
    private let now = Date(timeIntervalSinceReferenceDate: 100)

    private func status(
        _ captures: [Capture],
        isOffline: Bool = false,
        rateLimitedUntil: Date? = nil,
        needsSignInForMedia: Bool = false,
        at now: Date? = nil
    ) -> SyncStatus {
        SyncStatus(
            batches: CaptureBatch.batches(of: captures, window: window),
            isOffline: isOffline,
            rateLimitedUntil: rateLimitedUntil,
            needsSignInForMedia: needsSignInForMedia,
            now: now ?? self.now
        )
    }

    private func picture(assetID: String? = nil, at seconds: TimeInterval = 0, batch: UUID? = UUID()) -> Capture {
        var file = CaptureMedia(fileName: "a.jpg", kind: .picture, byteCount: 1)
        file.assetID = assetID
        return Capture(
            kind: .photo,
            createdAt: Date(timeIntervalSinceReferenceDate: seconds),
            batchID: batch,
            media: [file]
        )
    }

    private func capture(_ status: Capture.Status, at seconds: TimeInterval = 0, batch: UUID? = nil) -> Capture {
        Capture(
            kind: .text,
            createdAt: Date(timeIntervalSinceReferenceDate: seconds),
            status: status,
            text: "An idea",
            batchID: batch
        )
    }

    @Test func noCapturesIsNothingYet() {
        #expect(status([]) == .nothingYet)
    }

    @Test func everythingSubmittedIsAllSent() {
        #expect(status([capture(.submitted, batch: UUID()), capture(.submitted, batch: UUID())]) == .allSent)
    }

    @Test func anOpenBatchSaysWhenItGoes() {
        let captures = [capture(.pending, at: 0), capture(.pending, at: 60)]

        #expect(status(captures) == .waiting(count: 2, nextSendAt: Date(timeIntervalSinceReferenceDate: 360)))
    }

    /// Closed, or its window is over: it goes as soon as it can, so there's no time to show.
    @Test func aClosedBatchWaitsWithNoTime() {
        #expect(status([capture(.pending, batch: UUID())]) == .waiting(count: 1, nextSendAt: nil))
    }

    @Test func waitingWhileOfflineIsOffline() {
        #expect(status([capture(.pending, batch: UUID())], isOffline: true) == .offline(count: 1))
    }

    /// Pointing at Resend is only right when it's all that any of them needs.
    @Test(
        arguments: [
            ([nil], true),
            ([Capture.Failure.serverTrouble, .heldAtSignIn], true),
            ([.refused], false),
            ([.serverTrouble, .refused], false),
            // About a file that isn't there any more.
            ([.videoTooLong], true),
        ] as [([Capture.Failure?], Bool)])
    func failuresSayWhetherResendIsEnough(failures: [Capture.Failure?], isFixedByResend: Bool) {
        let captures = failures.map { failure in
            var capture = capture(.failed, batch: UUID())
            capture.failure = failure
            return capture
        }

        #expect(
            status(captures)
                == .failed(count: failures.count, waiting: 0, isFixedByResend: isFixedByResend)
        )
    }

    @Test func aFileThatCantBeSentNeedsMoreThanResend() {
        var picture = Capture.pictures(1, at: 0, status: .failed, batch: UUID())
        picture.failure = .refusedMedia

        #expect(
            status([picture, capture(.pending, batch: UUID())])
                == .failed(count: 1, waiting: 1, isFixedByResend: false)
        )
    }

    /// Being offline with nothing to send isn't worth a word.
    @Test func offlineWithNothingWaitingIsAllSent() {
        #expect(status([capture(.submitted, batch: UUID())], isOffline: true) == .allSent)
    }

    /// What needs a tap comes first, and still says how many go by themselves.
    @Test func aFailureOutranksEverythingElse() {
        let failedBatch = UUID()
        let captures = [
            capture(.failed, batch: failedBatch),
            capture(.failed, batch: failedBatch),
            capture(.pending, at: 50),
            capture(.submitted, batch: UUID()),
        ]

        #expect(status(captures, isOffline: true) == .failed(count: 2, waiting: 1))
    }

    // MARK: - Rate limits

    @Test func waitingWhileRateLimitedSaysUntilWhen() {
        let until = now.addingTimeInterval(120)
        let waiting = [capture(.pending, batch: UUID())]

        #expect(status(waiting, rateLimitedUntil: until) == .rateLimited(count: 1, until: until))
    }

    /// Nothing moves until the wait ends, a Resend included, so that's what the top of the list says.
    @Test func aRateLimitWithSomethingWaitingOutranksAFailure() {
        let until = now.addingTimeInterval(120)
        let captures = [capture(.failed, batch: UUID()), capture(.pending, at: 50)]

        #expect(status(captures, isOffline: true, rateLimitedUntil: until) == .rateLimited(count: 1, until: until))
    }

    @Test func aRateLimitWithNothingWaitingIsntWorthAWord() {
        let until = now.addingTimeInterval(120)

        #expect(status([capture(.submitted, batch: UUID())], rateLimitedUntil: until) == .allSent)
        #expect(status([capture(.failed, batch: UUID())], rateLimitedUntil: until) == .failed(count: 1, waiting: 0))
    }

    @Test func aRateLimitThatHasPassedIsWaiting() {
        let until = now.addingTimeInterval(120)
        let waiting = [capture(.pending, batch: UUID())]

        #expect(status(waiting, rateLimitedUntil: until, at: until) == .waiting(count: 1, nextSendAt: nil))
    }

    // MARK: - A sign-in that can't upload

    /// The words that go with a picture wait too, as they're one idea.
    @Test func onlyPicturesWaitingNeedsASignIn() {
        let batch = UUID()
        let captures = [picture(batch: batch), capture(.pending, at: 1, batch: batch)]

        #expect(status(captures, needsSignInForMedia: true) == .needsSignIn(count: 2))
        #expect(status(captures) == .waiting(count: 2, nextSendAt: nil))
    }

    /// What goes by itself is what's counted and timed, so Sync now has something to do.
    @Test func textCountsWithoutThePictures() {
        let captures = [picture(at: 0, batch: nil), capture(.pending, at: 1000)]
        let sendsAt = Date(timeIntervalSinceReferenceDate: 1300)

        #expect(status(captures, needsSignInForMedia: true) == .waiting(count: 1, nextSendAt: sendsAt))
        #expect(status(captures, isOffline: true, needsSignInForMedia: true) == .offline(count: 1))
    }

    /// No connection and no rate limit is what holds those up.
    @Test func aSignInIsNeededWhateverElseIsWrong() {
        let until = now.addingTimeInterval(120)
        let waiting = status(
            [picture()], isOffline: true, rateLimitedUntil: until, needsSignInForMedia: true)

        #expect(waiting == .needsSignIn(count: 1))
    }

    /// Resend comes first, and doesn't say that the pictures go by themselves.
    @Test func aFailureDoesntPromiseThePictures() {
        let captures = [capture(.failed, batch: UUID()), picture()]

        #expect(status(captures, needsSignInForMedia: true) == .failed(count: 1, waiting: 0))
    }

    /// Its files are in, so its idea needs no more uploads.
    @Test func anUploadedPictureGoesByItself() {
        #expect(status([picture(assetID: "asset")], needsSignInForMedia: true) == .waiting(count: 1, nextSendAt: nil))
    }

    /// A `.photo` without media has nothing to send, so it isn't waiting for anything.
    @Test func whatCantBecomeAnIdeaIsntWaiting() {
        let photo = Capture(kind: .photo, createdAt: Date(timeIntervalSinceReferenceDate: 0))

        #expect(status([photo, capture(.submitted, batch: UUID())]) == .allSent)
        #expect(status([photo]) == .allSent)
    }

    @Test func theWaitingCountLeavesOutFailedAndSent() {
        let captures = [capture(.pending, at: 0), capture(.pending, at: 1000), capture(.failed), capture(.submitted)]

        #expect(status(captures) == .failed(count: 1, waiting: 2))
    }

    @Test(arguments: [
        (SyncStatus.nothingYet, false),
        (.allSent, false),
        (.waiting(count: 1, nextSendAt: nil), true),
        (.offline(count: 1), true),
        (.rateLimited(count: 1, until: Date(timeIntervalSinceReferenceDate: 200)), false),
        (.needsSignIn(count: 1), false),
        (.failed(count: 1, waiting: 0), false),
        (.failed(count: 1, waiting: 2), true),
    ])
    func syncNowIsOnlyOfferedWithSomethingToSend(status: SyncStatus, canSync: Bool) {
        #expect(status.canSyncNow == canSync)
    }
}
