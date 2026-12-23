import BufferSnapCore
import SwiftUI
import Testing

@testable import BufferSnap

/// The capture list, rendered full-screen to AppTests/__Snapshots__/CaptureListViewTests/.
///
/// Wrapped in a `NavigationStack`, as `CaptureListScreen` shows it, so the title renders. Timestamps count from
/// `Capture.samplesReferenceDate`, the same "now" the samples are dated against.
@MainActor
struct CaptureListViewTests {
    /// The five sample captures: every kind and every status, newest first, with Resend on the failed one.
    @Test func seeded() {
        assertScreenSnapshot(of: listScreen(Capture.samples()), named: "fiveSamples")
        assertScreenSnapshot(of: listScreen(Capture.samples()), named: "fiveSamples-dark", appearance: .dark)
    }

    /// No captures: the empty state.
    @Test func empty() {
        assertScreenSnapshot(of: listScreen([]), named: "noCaptures")
        assertScreenSnapshot(of: listScreen([]), named: "noCaptures-dark", appearance: .dark)
    }

    /// At the largest text sizes it's taller than the screen, so it scrolls under the title instead of floating.
    @Test func emptyLargeText() {
        assertScreenSnapshot(of: listScreen([]).dynamicTypeSize(.xxxLarge), named: "noCaptures-xxxLarge")
        assertScreenSnapshot(of: listScreen([]).dynamicTypeSize(.accessibility5), named: "noCaptures-accessibility5")
    }

    /// With batching off, it doesn't say that captures become one idea.
    @Test func emptyBatchingOff() {
        assertScreenSnapshot(of: listScreen([], combinesCaptures: false), named: "noCaptures-batchingOff")
    }

    /// Still reading the captures, as for a moment after launch: it doesn't say that there are none.
    @Test func loading() {
        assertScreenSnapshot(of: listScreen([], hasLoaded: false), named: "loading")
    }

    /// An open batch showing when it goes, with "Send now", above one that failed and one that was sent. Each shows one
    /// status, in its header, and none on its rows.
    @Test func batches() {
        assertScreenSnapshot(of: listScreen(batchesOfSeveral), named: "openFailedAndSent")
        assertScreenSnapshot(of: listScreen(batchesOfSeveral), named: "openFailedAndSent-dark", appearance: .dark)
    }

    /// The largest size without the accessibility ones: the header's text wraps beside Send now or Resend, and the
    /// status.
    @Test func batchesLargeText() {
        let screen = listScreen(batchesOfSeveral).dynamicTypeSize(.xxxLarge)
        assertScreenSnapshot(of: screen, named: "openFailedAndSent-xxxLarge")
    }

    /// Its window has ended, or it's closed: it goes when it can, with nothing left to tap. Several captures say that
    /// they go as one idea.
    @Test func waitingToSend() {
        func closed(_ text: String, secondsAgo: TimeInterval, batch: UUID) -> Capture {
            Capture(
                kind: .text,
                createdAt: Capture.samplesReferenceDate.addingTimeInterval(-secondsAgo),
                text: text,
                batchID: batch
            )
        }
        let one = closed("Sent as soon as there's a connection", secondsAgo: 60, batch: UUID())
        assertScreenSnapshot(of: listScreen([one]), named: "closedBatch")
        let batch = UUID()
        let several = [
            closed("Newsletter intro", secondsAgo: 120, batch: batch),
            closed("Link to the launch", secondsAgo: 60, batch: batch),
        ]
        assertScreenSnapshot(of: listScreen(several), named: "closedBatchOfSeveral")
    }

    /// Each reason a batch didn't go, and what the header says would help: a refused batch of several captures, a
    /// refused single one, one Buffer kept failing on, and one held at sign-in. `seeded` shows one with no reason.
    @Test func failureReasons() {
        let now = Capture.samplesReferenceDate
        func failed(_ texts: [String], hoursAgo: TimeInterval, failure: Capture.Failure?) -> [Capture] {
            let batch = UUID()
            return texts.enumerated().map { index, text in
                Capture(
                    kind: .text,
                    createdAt: now.addingTimeInterval(-hoursAgo * 3600 + Double(index) * 60),
                    status: .failed,
                    text: text,
                    batchID: batch,
                    failure: failure
                )
            }
        }
        let captures =
            failed(["Launch recap", "Quote from the team", "Next steps"], hoursAgo: 1, failure: .refused)
            + failed(["Poll idea"], hoursAgo: 2, failure: .refused)
            + failed(["Behind the scenes"], hoursAgo: 3, failure: .serverTrouble)
            + failed(["Someone else's idea"], hoursAgo: 4, failure: .heldAtSignIn)
        assertScreenSnapshot(of: listScreen(captures), named: "failureReasons")
    }

    /// A long dictation shows in full, so it can be checked before it reaches Buffer.
    @Test func longCapture() {
        let long = Capture(
            kind: .text,
            createdAt: Capture.samplesReferenceDate.addingTimeInterval(-60),
            text: "週五的Post要提到Buffer的新功能: the Ideas board now takes ideas straight from your phone, "
                + "so mention the Action button, the Lock Screen and how batching joins a few thoughts into one idea."
        )
        assertScreenSnapshot(of: listScreen([long]), named: "longCapture")
    }

    // MARK: - Sync status

    @Test func allSent() {
        let sent = Capture(
            kind: .text,
            createdAt: Capture.samplesReferenceDate.addingTimeInterval(-600),
            status: .submitted,
            text: "Thread hook idea",
            batchID: UUID()
        )
        assertScreenSnapshot(of: listScreen([sent]), named: "allSent")
    }

    /// The last try couldn't reach Buffer: it goes once there's a connection, so Sync now stays.
    @Test func offline() {
        assertScreenSnapshot(of: listScreen(waitingCaptures, isOffline: true), named: "offline")
    }

    /// Buffer asked BufSnap to wait: it says roughly how long, and Sync now is off until then.
    @Test func rateLimited() {
        let until = Capture.samplesReferenceDate.addingTimeInterval(110)
        assertScreenSnapshot(of: listScreen(waitingCaptures, rateLimitedUntil: until), named: "rateLimited")
        assertScreenSnapshot(
            of: listScreen(waitingCaptures, rateLimitedUntil: until),
            named: "rateLimited-dark",
            appearance: .dark
        )
    }

    @Test func syncing() {
        assertScreenSnapshot(of: listScreen(waitingCaptures, isSyncing: true), named: "syncing")
    }

    /// A store that couldn't be written shows under the status, instead of nothing happening.
    @Test func couldNotDelete() {
        assertScreenSnapshot(of: listScreen(waitingCaptures, problem: .couldNotDelete), named: "couldNotDelete")
    }

    /// A clear that couldn't be written says so, and the ideas stay listed with the button still there.
    @Test func couldNotClear() {
        assertScreenSnapshot(
            of: listScreen(submittedCaptures, problem: .couldNotClear, clearableIdeaCount: 2),
            named: "couldNotClear"
        )
    }

    // MARK: - Clear Submitted

    /// Something was submitted, so the toolbar offers to clear it.
    @Test func clearSubmittedShown() {
        assertScreenSnapshot(
            of: listScreen(submittedCaptures, clearableIdeaCount: 2),
            named: "clearSubmittedShown"
        )
        assertScreenSnapshot(
            of: listScreen(submittedCaptures, clearableIdeaCount: 2),
            named: "clearSubmittedShown-dark",
            appearance: .dark
        )
    }

    /// Nothing was submitted: what's waiting or failed gets no button.
    @Test func clearSubmittedHidden() {
        let failed = Capture(
            kind: .text,
            createdAt: Capture.samplesReferenceDate.addingTimeInterval(-3600),
            status: .failed,
            text: "Newsletter intro",
            batchID: UUID(),
            failure: .refused
        )
        assertScreenSnapshot(of: listScreen(waitingCaptures + [failed]), named: "clearSubmittedHidden")
    }

    // MARK: - Offline mode

    /// A fresh install: nothing captured yet, and the list says plainly what offline mode means.
    @Test func offlineModeEmpty() {
        assertScreenSnapshot(of: listScreen([], signInPrompt: signedOut), named: "offlineModeEmpty")
        assertScreenSnapshot(
            of: listScreen([], signInPrompt: signedOut), named: "offlineModeEmpty-dark", appearance: .dark)
    }

    /// The handwritten titles and the rest of the text grow with Dynamic Type.
    @Test func largeText() {
        let screen = listScreen(waitingCaptures, signInPrompt: signedOut)
            .dynamicTypeSize(.xxxLarge)
        assertScreenSnapshot(of: screen, named: "xxxLarge")
    }

    /// Ideas stored here say so: no "Sends at", no Send now, no Sync now, and no Resend while signed out.
    @Test func offlineModeWithIdeas() {
        let now = Capture.samplesReferenceDate
        let captures = [
            Capture(kind: .text, createdAt: now.addingTimeInterval(-180), text: "Friday's post"),
            Capture(kind: .text, createdAt: now.addingTimeInterval(-120), text: "Add a photo of the team"),
            Capture(
                kind: .text, createdAt: now.addingTimeInterval(-7200), status: .failed, text: "Refused long ago",
                batchID: UUID(), failure: .refused),
            Capture(
                kind: .text, createdAt: now.addingTimeInterval(-90000), status: .submitted, text: "Sent long ago",
                batchID: UUID()),
        ]
        assertScreenSnapshot(of: listScreen(captures, signInPrompt: signedOut), named: "offlineModeWithIdeas")
    }

    /// Buffer ended the session: the ideas wait and the row says to sign in, with no screen in the way.
    @Test func offlineModeSessionEnded() {
        let prompt = AppModel.SignInPrompt(notice: .sessionEnded, isSigningIn: false)
        assertScreenSnapshot(of: listScreen(waitingCaptures, signInPrompt: prompt), named: "offlineModeSessionEnded")
    }

    /// The button is off while a sign-in is under way.
    @Test func offlineModeSigningIn() {
        let prompt = AppModel.SignInPrompt(notice: nil, isSigningIn: true)
        assertScreenSnapshot(of: listScreen([], signInPrompt: prompt), named: "offlineModeSigningIn")
    }

    /// The other notices, one PNG each, so a message that no longer fits shows up. Cancelled isn't shown as an error.
    @Test(arguments: [
        (AppModel.SignInNotice.cancelled, "cancelled"),
        (.denied, "denied"),
        (.unreachable, "unreachable"),
        (.failed, "failed"),
        (.signOutFailed, "signOutFailed"),
    ])
    func offlineModeNotices(notice: AppModel.SignInNotice, name: String) {
        let prompt = AppModel.SignInPrompt(notice: notice, isSigningIn: false)
        assertScreenSnapshot(of: listScreen([], signInPrompt: prompt), named: name)
    }

    // MARK: - Permission row

    /// Dictate an Idea can't listen: the row says which permission is off, above the sync status, with Open Settings
    /// except when the iPhone doesn't allow it.
    @Test func permissionRow() {
        let notices: [(DictationNotice, String)] = [
            (.microphoneOff, "microphoneOff"),
            (.speechRecognitionOff, "speechRecognitionOff"),
            (.restricted, "restricted"),
        ]
        for (notice, name) in notices {
            let screen = listScreen(waitingCaptures, permissionNotice: notice)
            assertScreenSnapshot(of: screen, named: name)
            assertScreenSnapshot(of: screen, named: "\(name)-dark", appearance: .dark)
        }
    }

    /// Signed in with no captures, the empty state goes under the row rather than floating over it.
    @Test func permissionRowEmpty() {
        let screen = listScreen([], permissionNotice: .microphoneOff)
        assertScreenSnapshot(of: screen, named: "permissionRowEmpty")
        assertScreenSnapshot(of: screen, named: "permissionRowEmpty-dark", appearance: .dark)
    }

    /// Signed out too, it goes under the sign-in row.
    @Test func permissionRowSignedOut() {
        assertScreenSnapshot(
            of: listScreen([], signInPrompt: signedOut, permissionNotice: .microphoneOff),
            named: "permissionRowSignedOut"
        )
    }

    // MARK: - Account chip

    /// Signed in, the chip shows the account's initials, in light and dark.
    @Test func accountInitials() {
        let screen = listScreen(submittedCaptures, account: .mock)
        assertScreenSnapshot(of: screen, named: "accountInitials")
        assertScreenSnapshot(of: screen, named: "accountInitials-dark", appearance: .dark)
    }

    /// An account without a name has no initials, so the chip keeps the `person` glyph.
    @Test func accountWithoutName() {
        let account = BufferAccount(name: nil, email: "ada@example.com")
        assertScreenSnapshot(of: listScreen(submittedCaptures, account: account), named: "accountWithoutName")
    }

    /// With its picture downloaded, the chip shows it inside the same ink ring, in light and dark. The picture is the
    /// mocked app's made-up one, never a real person's.
    @Test func accountPicture() {
        let screen = listScreen(submittedCaptures, account: .mock, avatarImage: MockAvatarPicture.png)
        assertScreenSnapshot(of: screen, named: "accountPicture")
        assertScreenSnapshot(of: screen, named: "accountPicture-dark", appearance: .dark)
    }

    /// Bytes UIKit can't draw fall back to the initials, as if there were no picture.
    @Test func accountPictureUnreadable() {
        let screen = listScreen(submittedCaptures, account: .mock, avatarImage: Data("<html>".utf8))
        assertScreenSnapshot(of: screen, named: "accountPictureUnreadable")
    }

    /// Signed out, a picture left behind never shows: the chip is the `person` glyph.
    @Test func accountPictureSignedOut() {
        let screen = listScreen(
            submittedCaptures,
            signInPrompt: signedOut,
            account: .mock,
            avatarImage: MockAvatarPicture.png
        )
        assertScreenSnapshot(of: screen, named: "accountPictureSignedOut")
    }
}

/// Shared fixtures, out of the struct's body so the tests themselves stay within its length limit.
extension CaptureListViewTests {
    /// An open batch of two notes, a failed one and a sent one.
    /// In Traditional Chinese: ideas in every state, nothing yet, and signed out.
    @Test func traditionalChinese() {
        assertScreenSnapshot(
            of: listScreen(Capture.samples()), named: "fiveSamples-zh-Hant", locale: .traditionalChinese)
        assertScreenSnapshot(
            of: listScreen(Capture.samples()), named: "fiveSamples-dark-zh-Hant", appearance: .dark,
            locale: .traditionalChinese)
        assertScreenSnapshot(
            of: listScreen(batchesOfSeveral), named: "batchesOfSeveral-zh-Hant", locale: .traditionalChinese)
        assertScreenSnapshot(of: listScreen([]), named: "empty-zh-Hant", locale: .traditionalChinese)
        assertScreenSnapshot(
            of: listScreen([], signInPrompt: signedOut), named: "offlineModeEmpty-zh-Hant", locale: .traditionalChinese)
    }

    private var batchesOfSeveral: [Capture] {
        let now = Capture.samplesReferenceDate
        func capture(_ text: String, minutesAgo: TimeInterval, status: Capture.Status, batch: UUID?) -> Capture {
            Capture(
                kind: .text,
                createdAt: now.addingTimeInterval(-minutesAgo * 60),
                status: status,
                text: text,
                batchID: batch
            )
        }
        let failed = UUID()
        let sent = UUID()
        return [
            capture("Friday's post", minutesAgo: 3, status: .pending, batch: nil),
            capture("Add a photo of the team", minutesAgo: 1, status: .pending, batch: nil),
            capture("Newsletter intro", minutesAgo: 90, status: .failed, batch: failed),
            capture("Link to the launch", minutesAgo: 88, status: .failed, batch: failed),
            capture("Thread hook idea", minutesAgo: 600, status: .submitted, batch: sent),
            capture("A second angle on it", minutesAgo: 598, status: .submitted, batch: sent),
        ]
    }

    private var signedOut: AppModel.SignInPrompt {
        AppModel.SignInPrompt(notice: nil, isSigningIn: false)
    }

    private var waitingCaptures: [Capture] {
        ["Friday's post", "Add a photo of the team"].enumerated().map { index, text in
            Capture(
                kind: .text,
                createdAt: Capture.samplesReferenceDate.addingTimeInterval(Double(index - 20) * 60),
                text: text,
                batchID: UUID()
            )
        }
    }

    private var submittedCaptures: [Capture] {
        ["Thread hook idea", "Launch recap"].enumerated().map { index, text in
            Capture(
                kind: .text,
                createdAt: Capture.samplesReferenceDate.addingTimeInterval(Double(index - 20) * 60),
                status: .submitted,
                text: text,
                batchID: UUID()
            )
        }
    }
}
