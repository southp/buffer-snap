import BufferSnapCore
import SwiftUI

@testable import BufferSnap

/// The capture list as `CaptureListScreen` shows it, in a `NavigationStack` so its toolbar renders, with `captures` in
/// batches of 5 minutes at `Capture.samplesReferenceDate`. Nothing loads: `thumbnail` says what each tile draws.
@MainActor
func listScreen(
    _ captures: [Capture],
    hasLoaded: Bool = true,
    isOffline: Bool = false,
    rateLimitedUntil: Date? = nil,
    signInAgainPrompt: AppModel.SignInPrompt? = nil,
    isSyncing: Bool = false,
    problem: CaptureListModel.Problem? = nil,
    signInPrompt: AppModel.SignInPrompt? = nil,
    account: BufferAccount? = nil,
    avatarImage: Data? = nil,
    clearableIdeaCount: Int = 0,
    permissionNotice: DictationNotice? = nil,
    combinesCaptures: Bool = true,
    uploads: [CaptureBatch.ID: UploadProgress] = [:],
    thumbnail: @escaping @MainActor (CaptureMedia) -> ThumbnailLoader.Thumbnail = SampleThumbnail.thumbnail
) -> some View {
    let batches = Array(CaptureBatch.batches(of: captures, window: 5 * 60).reversed())
    let now = Capture.samplesReferenceDate
    return NavigationStack {
        CaptureListView(
            batches: batches,
            hasLoaded: hasLoaded,
            now: now,
            syncStatus: SyncStatus(
                batches: batches,
                isOffline: isOffline,
                rateLimitedUntil: rateLimitedUntil,
                needsSignInForMedia: signInAgainPrompt != nil,
                now: now
            ),
            isSyncing: isSyncing,
            problem: problem,
            thumbnail: thumbnail,
            onShowMedia: { _ in },
            uploads: uploads,
            onSyncNow: {},
            onDelete: { _ in },
            onSendNow: {},
            onResend: { _ in },
            clearableIdeaCount: clearableIdeaCount,
            onClearSubmitted: {},
            onShowBatchingSettings: {},
            appearance: .system,
            onChooseAppearance: { _ in },
            onShowCaptureGuide: {},
            combinesCaptures: combinesCaptures,
            appVersion: AppVersion(version: "1.1", build: "42"),
            reportProblemURL: ProjectLinks.reportProblem,
            sourceCodeURL: ProjectLinks.sourceCode,
            signInPrompt: signInPrompt,
            account: account,
            avatarImage: avatarImage,
            onSignIn: {},
            onSignOut: {},
            permissionNotice: permissionNotice,
            signInAgainPrompt: signInAgainPrompt
        )
    }
}
