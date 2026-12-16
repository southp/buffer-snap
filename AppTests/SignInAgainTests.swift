import BufferSnapCore
import SwiftUI
import Testing

@testable import BufferSnap

/// The capture list while a picture waits that this sign-in can't upload, rendered full-screen to
/// AppTests/__Snapshots__/SignInAgainTests/.
@MainActor
struct SignInAgainTests {
    private let now = Capture.samplesReferenceDate

    /// Only a picture and the words that go with it: neither goes by itself, so there's no Sync now to tap.
    @Test func onlyAPictureWaits() {
        let batch = UUID()
        let captures = [
            picture(minutesAgo: 12, batch: batch),
            text("The flower by the station", minutesAgo: 11, batch: batch),
        ]
        assertScreenSnapshot(of: list(captures), named: "onlyAPicture")
        assertScreenSnapshot(of: list(captures), named: "onlyAPicture-dark", appearance: .dark)
    }

    /// The note still says when it goes, and the picture, whose window is still open, doesn't.
    @Test func textGoesOnAsUsual() {
        let captures = [picture(minutesAgo: 3, batch: nil), text("Friday's post", minutesAgo: 12, batch: UUID())]
        assertScreenSnapshot(of: list(captures), named: "pictureAndText")
        assertScreenSnapshot(of: list(captures), named: "pictureAndText-dark", appearance: .dark)
    }

    /// With Buffer's page open, what waits is held and nothing leaves, so nothing here offers to send it.
    @Test func signingIn() {
        let captures = [
            picture(minutesAgo: 12, batch: UUID(), status: .failed, failure: .heldAtSignIn),
            text("Friday's post", minutesAgo: 30, status: .failed, failure: .heldAtSignIn),
        ]
        assertScreenSnapshot(of: list(captures, isSigningIn: true), named: "signingIn")
    }

    /// How the last try went. Each says that they're still signed in, if that could be in doubt.
    @Test(arguments: [
        (AppModel.SignInNotice.cancelled, "cancelled"),
        (.denied, "denied"),
        (.unreachable, "unreachable"),
        (.failed, "failed"),
    ])
    func notices(notice: AppModel.SignInNotice, name: String) {
        assertScreenSnapshot(of: list([picture(minutesAgo: 12)], notice: notice), named: name)
    }

    @Test func largeText() {
        let screen = list([picture(minutesAgo: 12)], notice: .failed).dynamicTypeSize(.xxxLarge)
        assertScreenSnapshot(of: screen, named: "xxxLarge")
    }

    // MARK: - Fixtures

    private func picture(
        minutesAgo: Double,
        batch: UUID? = UUID(),
        status: Capture.Status = .pending,
        failure: Capture.Failure? = nil
    ) -> Capture {
        Capture(
            kind: .photo,
            createdAt: now.addingTimeInterval(-minutesAgo * 60),
            status: status,
            batchID: batch,
            media: [CaptureMedia(fileName: "flower.jpg", kind: .picture, byteCount: 1)],
            failure: failure
        )
    }

    private func text(
        _ text: String,
        minutesAgo: Double,
        batch: UUID? = UUID(),
        status: Capture.Status = .pending,
        failure: Capture.Failure? = nil
    ) -> Capture {
        Capture(
            kind: .text,
            createdAt: now.addingTimeInterval(-minutesAgo * 60),
            status: status,
            text: text,
            batchID: batch,
            failure: failure
        )
    }

    private func list(
        _ captures: [Capture],
        notice: AppModel.SignInNotice? = nil,
        isSigningIn: Bool = false
    ) -> some View {
        listScreen(
            captures,
            signInAgainPrompt: AppModel.SignInPrompt(notice: notice, isSigningIn: isSigningIn),
            account: .mock
        )
    }
}
