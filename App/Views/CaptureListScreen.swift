import BufferSnapCore
import SwiftUI

/// The capture list's container: owns `CaptureListModel`, loads it on appearing, on returning to the foreground and
/// when a send changes something, forwards deletes, resends, "Send now", Sync now and a confirmed Clear Submitted to
/// it, and passes sign-out up to whoever owns the session. It owns the list's `ThumbnailLoader` too, and
/// `BatchingSettingsModel`, so that the empty list and the guide follow the setting.
/// Everything it shows is drawn by the stateless `CaptureListView`.
struct CaptureListScreen: View {
    @State private var model: CaptureListModel
    @State private var batching: BatchingSettingsModel
    @State private var thumbnails: ThumbnailLoader
    @State private var isShowingBatchingSettings = false
    @State private var isShowingCaptureGuide = false
    /// The account menu's appearance choice. `BufferSnapApp` reads the same key and applies it to the window.
    @AppStorage(Appearance.storageKey) private var storedAppearance: String?
    @Environment(\.scenePhase) private var scenePhase

    /// What the sign-in row shows, or `nil` while someone is signed in.
    private let signInPrompt: AppModel.SignInPrompt?
    /// Who's signed in, if Buffer has said.
    private let account: BufferAccount?
    /// The account's picture, if it's been downloaded.
    private let avatarImage: Data?
    private let onSignIn: () -> Void
    private let onSignOut: () -> Void
    /// Read once: the bundle's version doesn't change while the app runs.
    private let appVersion = AppVersion(infoDictionary: Bundle.main.infoDictionary)
    /// What the permission row shows, or `nil` while there's nothing to fix.
    private let permissionNotice: DictationNotice?
    /// What the row that asks to sign in again shows, given whether a picture or video waits for that.
    private let signInAgainPrompt: (Bool) -> AppModel.SignInPrompt?
    private let onSignInAgain: () -> Void

    init(
        store: any CaptureStore,
        mediaStore: any MediaStore,
        submissions: SubmissionQueue,
        batchWindow: any BatchWindowSetting,
        signInPrompt: AppModel.SignInPrompt?,
        account: BufferAccount?,
        avatarImage: Data?,
        onSignIn: @escaping () -> Void,
        onSignOut: @escaping () -> Void,
        permissionNotice: DictationNotice?,
        signInAgainPrompt: @escaping (Bool) -> AppModel.SignInPrompt?,
        onSignInAgain: @escaping () -> Void
    ) {
        _model = State(initialValue: CaptureListModel(store: store, submissions: submissions))
        _batching = State(initialValue: BatchingSettingsModel(setting: batchWindow, submissions: submissions))
        _thumbnails = State(initialValue: ThumbnailLoader(store: mediaStore))
        self.signInPrompt = signInPrompt
        self.account = account
        self.avatarImage = avatarImage
        self.onSignIn = onSignIn
        self.onSignOut = onSignOut
        self.permissionNotice = permissionNotice
        self.signInAgainPrompt = signInAgainPrompt
        self.onSignInAgain = onSignInAgain
    }

    var body: some View {
        // Re-render every minute so "5 minutes ago" keeps up with the clock. Not `.everyMinute`: its entries are
        // dated on the minute boundary, up to 59 seconds behind the clock, so "5 minutes ago" would read "4".
        TimelineView(.periodic(from: .now, by: 60)) { context in
            CaptureListView(
                batches: model.batches,
                hasLoaded: model.hasLoaded,
                now: context.date,
                syncStatus: model.syncStatus(at: context.date),
                isSyncing: model.isSyncing,
                problem: model.problem,
                thumbnail: thumbnails.thumbnail,
                onShowMedia: thumbnails.load,
                uploads: model.uploadProgress,
                onSyncNow: {
                    Task {
                        await model.syncNow()
                    }
                },
                onDelete: { capture in
                    Task {
                        await model.delete(capture)
                    }
                },
                onSendNow: {
                    Task {
                        await model.sendNow()
                    }
                },
                onResend: { batch in
                    Task {
                        await model.resend(batch)
                    }
                },
                clearableIdeaCount: model.clearableIdeaCount,
                onClearSubmitted: {
                    Task {
                        await model.clearSubmitted()
                    }
                },
                onShowBatchingSettings: {
                    isShowingBatchingSettings = true
                },
                appearance: Appearance(storedValue: storedAppearance),
                onChooseAppearance: { appearance in
                    storedAppearance = appearance.rawValue
                },
                onShowCaptureGuide: {
                    isShowingCaptureGuide = true
                },
                combinesCaptures: batching.combinesCaptures,
                appVersion: appVersion,
                reportProblemURL: ProjectLinks.reportProblem,
                sourceCodeURL: ProjectLinks.sourceCode,
                signInPrompt: signInPrompt,
                account: account,
                avatarImage: avatarImage,
                onSignIn: onSignIn,
                onSignOut: onSignOut,
                permissionNotice: permissionNotice,
                signInAgainPrompt: signInAgainPrompt(model.isMediaWaitingForSignIn),
                onSignInAgain: onSignInAgain
            )
        }
        .navigationDestination(isPresented: $isShowingBatchingSettings) {
            BatchingSettingsScreen(model: batching)
        }
        .sheet(isPresented: $isShowingCaptureGuide) {
            CaptureGuideScreen(batchWindow: batching.window)
        }
        .task {
            await model.loadAndFollowChanges()
        }
        // The widget writes to the store while the app is in the background.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task {
                    await model.load()
                }
            }
        }
    }
}
