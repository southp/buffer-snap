import BufferSnapCore
import OSLog
import SwiftUI

@main
struct BufferSnapApp: App {
    // Composition root: every service is built here, once, and handed down to the views.
    private let environment: AppEnvironment
    @State private var appModel: AppModel
    /// Dictation from the control and the widget, with the app closed. The intents run in this process and call it.
    private let handsFreeDictation: HandsFreeDictationSession
    /// The camera for Snap an Idea, which the control's intent opens.
    @State private var snapIdea: SnapIdeaModel
    private let viewfinder: () -> AnyView
    @Environment(\.scenePhase) private var scenePhase
    /// The account menu's appearance choice, kept on this iPhone (`docs/decisions/144-appearance-setting.md`).
    @AppStorage(Appearance.storageKey) private var storedAppearance: String?

    init() {
        let stores = Self.makeStores()
        let environment = AppEnvironment(
            captureStore: stores.captures,
            mediaStore: stores.media,
            mediaInbox: stores.inbox,
            mediaPreparer: FileMediaPreparer(),
            uploadTransport: Self.makeUploadTransport(),
            auth: Self.makeAuthService(),
            bufferClient: Self.makeBufferClient(),
            connectivity: NetworkPathConnectivityMonitor(),
            batchWindow: UserDefaultsBatchWindowSetting(),
            accountStore: Self.makeAccountStore(),
            avatarDownloader: Self.makeAvatarDownloader(),
            avatarStore: Self.makeAvatarStore()
        )
        self.environment = environment
        // One for the app's model, which only reads its permission, and for the session, which listens.
        let speech = AppleSpeechTranscriber()
        // Whoever signs in next may not be whoever made what's pending.
        let appModel = AppModel(
            auth: environment.auth,
            ideas: environment.submissions,
            speech: speech,
            accounts: environment.submissions,
            accountStore: environment.accountStore,
            avatars: environment.avatarDownloader,
            avatarStore: environment.avatarStore
        )
        _appModel = State(initialValue: appModel)
        handsFreeDictation = Self.makeHandsFreeDictation(
            speech: speech,
            store: environment.captureStore,
            submissions: environment.submissions,
            appModel: appModel
        )
        let snapCamera = SnapCamera.make()
        viewfinder = snapCamera.viewfinder
        let snapIdea = Self.makeSnapIdea(camera: snapCamera.camera, environment: environment, appModel: appModel)
        _snapIdea = State(initialValue: snapIdea)
    }

    var body: some Scene {
        WindowGroup {
            RootView(appModel: appModel, environment: environment, snapIdea: snapIdea, viewfinder: viewfinder)
                .coveredOffScreen()
                .dictationNotice(appModel.dictationNotice, onDismiss: appModel.dismissDictationNotice)
                // On the window's content, so the sheets and alerts it presents follow it too. Not on `RootView`,
                // whose snapshot test sets its own appearance.
                .preferredColorScheme(Appearance(storedValue: storedAppearance).colorScheme)
                // A tap on the Snap an Idea widget that only opened the app: it opens the camera, as the intent would.
                .onContinueUserActivity(SnapWidgetActivity.activityType) { activity in
                    SnapWidgetActivity.handle(activity) {
                        SnapIdeaIntent.onRun?()
                    }
                }
                .task {
                    await removeMockCaptures()
                    await environment.cleanUpMedia()
                    #if DEBUG
                        if UserDefaults.standard.bool(forKey: "samplePicture") {
                            await SamplePicture.capture(in: environment)
                        }
                    #endif
                }
        }
        // Runs in this process and on this environment's queue, so there's still only one `AuthService`.
        .backgroundTask(.appRefresh(BackgroundSubmission.taskIdentifier)) { [environment] in
            BackgroundSubmission.scheduleWakeUp()
            await environment.takeInMedia()
            await BackgroundSubmission.send(on: environment.submissions)
        }
        // An upload ended with the app suspended or gone. `init` has already connected to the session, so what's left
        // is to hear everything, and to use the time for the ideas that were waiting. iOS may freeze the app once this
        // returns.
        .backgroundTask(.urlSession(URLSessionConfiguration.uploadsIdentifier)) { [environment] in
            BackgroundSubmission.scheduleWakeUp()
            await environment.uploadTransport.collectAnswers()
            await BackgroundSubmission.send(on: environment.submissions)
        }
        // The download that a share starts has ended (`docs/decisions/164-wake-the-app-with-a-download.md`).
        .backgroundTask(.urlSession(matching: WakeUpDownload.matches)) { [environment] identifier in
            await BackgroundSubmission.takeInShare(to: environment) {
                await WakeUpDownload.finish(identifier)
            }
        }
        // `initial`, as the scene is already active the first time this reads it: without it, a first launch won't ask.
        .onChange(of: scenePhase, initial: true) { _, phase in
            if phase == .background {
                snapIdea.appLeftTheScreen()
            }
            guard phase == .active else {
                return
            }
            snapIdea.appBecameActive()
            Task {
                // A press can't ask for the mic with the app closed, so opening the app does. Then the first press
                // works. Not over the camera, which asks for itself.
                if Self.asksForPermission, await !isOpeningTheCamera() {
                    await handsFreeDictation.askForPermissionIfNeeded()
                }
                // It may have changed in Settings while the app was away, or just now, in the prompts.
                await appModel.refreshSpeechPermission()
            }
        }
    }

    /// The one session the intents reach, set before any of them can run: an intent's `perform()` is main-actor, so it
    /// waits for this `init`, even when the intent is what launched the app.
    private static func makeHandsFreeDictation(
        speech: any SpeechTranscriber,
        store: any CaptureStore,
        submissions: SubmissionQueue,
        appModel: AppModel
    ) -> HandsFreeDictationSession {
        let session = HandsFreeDictationSession(
            speech: speech,
            store: store,
            display: LiveActivityDictationDisplay(),
            keepAlive: BackgroundTaskKeepAlive(name: "Dictation"),
            // Sends it if its batch is due, or asks iOS to wake the app when it will be, since the app may never come
            // to the foreground. The session keeps the process awake until this returns, uploads included: a dictation
            // can be what gets pictures going whose window ended with the app closed.
            onSaved: {
                await BackgroundSubmission.send(on: submissions)
            }
        )
        DictateIdeaIntent.onRun = {
            let result = await session.press()
            if case .needsTheApp(let reason) = result {
                appModel.showDictationNotice(for: reason)
            }
            return result
        }
        StopDictationIntent.onRun = {
            await session.stop()
        }
        return session
    }

    /// Whether the app is on screen for Snap an Idea. Before iOS 26 the app opens first, and only then hears why
    /// (`SnapIdeaIntent`), so this gives it a moment.
    private func isOpeningTheCamera() async -> Bool {
        if #unavailable(iOS 26.0) {
            try? await Task.sleep(for: .seconds(1))
        }
        return snapIdea.session != nil
    }

    /// The system's prompts would wait forever in a test host and cover a screenshot, so those launch with
    /// `-skipPermissionPrompt YES`. Not in Release (`docs/decisions/77-ask-for-permissions-at-launch.md`).
    private static var asksForPermission: Bool {
        #if DEBUG
            return !UserDefaults.standard.bool(forKey: "skipPermissionPrompt")
        #else
            return true
        #endif
    }

    /// Mock captures from before the widget's buttons opened the capture screen must not reach Buffer.
    private func removeMockCaptures() async {
        do {
            try await environment.captureStore.removeMockCaptures()
        } catch {
            // The list can't read this file either, so this can wait for the next launch.
            Logger().error("Can't remove the mock captures: \(error)")
        }
    }

    /// Real Buffer OAuth, with the session in the Keychain. There must only ever be one of these: see `AuthService`.
    private static func makeAuthService() -> any AuthService {
        #if DEBUG
            // A way past sign-in on the simulator, not in Release (`docs/decisions/43-mock-auth-launch-argument.md`).
            if let mockAuth = UserDefaults.standard.string(forKey: "mockAuth") {
                // `-mockSignIn cancelFirst` is someone closing Buffer's page once.
                let failures: [AuthError] =
                    UserDefaults.standard.string(forKey: "mockSignIn") == "cancelFirst" ? [.cancelled] : []
                return MockAuthService(hasSavedSession: mockAuth == "signedIn", signInFailures: failures)
            }
        #endif
        return OAuthAuthService(
            web: SystemWebAuthenticator(),
            transport: URLSession.forOAuth(),
            store: KeychainSessionStore()
        )
    }

    /// The signed-in account's name and email, in their own Keychain item (`docs/decisions/92-account-cache.md`). A
    /// mocked sign-in gets a made-up account, already saved when it starts signed in, so screenshots show it at once.
    private static func makeAccountStore() -> any AccountStore {
        #if DEBUG
            if let mockAuth = UserDefaults.standard.string(forKey: "mockAuth") {
                let saved = SavedAccount(account: .mock, fetchedAt: Date())
                return InMemoryAccountStore(account: mockAuth == "signedIn" ? saved : nil)
            }
        #endif
        return KeychainAccountStore()
    }

    /// The account's picture, from Buffer's bucket on S3 and nowhere else. A mocked sign-in gets a made-up picture
    /// drawn on the iPhone, so nothing reaches the network (`docs/decisions/108-avatar-from-buffers-s3.md`).
    private static func makeAvatarDownloader() -> any AvatarDownloader {
        #if DEBUG
            if UserDefaults.standard.string(forKey: "mockAuth") != nil {
                return MockAvatarDownloader(picture: MockAvatarPicture.png)
            }
        #endif
        return HTTPAvatarDownloader(transport: URLSession.forAvatars())
    }

    /// The account's picture between launches, in the app's own Application Support. A mocked sign-in that starts
    /// signed in has its made-up picture already saved, so screenshots show it at once.
    private static func makeAvatarStore() -> any AvatarImageStore {
        #if DEBUG
            if let mockAuth = UserDefaults.standard.string(forKey: "mockAuth") {
                guard mockAuth == "signedIn", let url = BufferAccount.mock.avatarURL else {
                    return InMemoryAvatarImageStore()
                }
                return InMemoryAvatarImageStore(image: MockAvatarPicture.png, from: url)
            }
        #endif
        return FileAvatarImageStore()
    }

    /// Buffer's API. A mocked sign-in has no token to send, so it gets a mocked Buffer too, and nothing reaches the
    /// real one (`docs/decisions/44-mock-buffer-launch-argument.md`).
    private static func makeBufferClient() -> any BufferClient {
        #if DEBUG
            if UserDefaults.standard.string(forKey: "mockAuth") != nil {
                let failures: [BufferError] =
                    switch UserDefaults.standard.string(forKey: "mockBuffer") {
                    case "rejectFirst":
                        [.rejected(reason: "Mock")]
                    case "rateLimitFirst":
                        [.rateLimited(retryAfter: 120)]
                    default:
                        []
                    }
                return MockBufferClient(failures: failures)
            }
        #endif
        return GraphQLBufferClient(transport: URLSession.forBufferAPI())
    }

    /// Moves pictures and videos to Buffer, also without the app. There must only ever be one of these, made at every
    /// launch: see `URLSessionUploads`. A mocked sign-in has no token for that either, so those uploads go nowhere,
    /// slowly enough to watch (`docs/decisions/44-mock-buffer-launch-argument.md`).
    private static func makeUploadTransport() -> any UploadTransport {
        #if DEBUG
            if UserDefaults.standard.string(forKey: "mockAuth") != nil {
                let answers: [UploadResponse] =
                    switch UserDefaults.standard.string(forKey: "mockUpload") {
                    case "refuseFirst":
                        [UploadResponse(status: 422)]
                    case "missingScope":
                        [.missingScope]
                    default:
                        []
                    }
                return InProcessUploadTransport.mock(answers: answers, delay: 3)
            }
        #endif
        return BackgroundUploadTransport(session: URLSessionUploads(configuration: .backgroundUploads()))
    }

    /// What's kept on this iPhone. All of it's on disk or none of it is, as each names what's in another.
    private struct Stores {
        let captures: any CaptureStore
        let media: any MediaStore
        let inbox: any MediaInbox
    }

    /// The captures in the App Group container, capped so they can't grow forever, the files behind their pictures and
    /// videos in the app's own, and the inbox for new ones, in the App Group as the share extension writes there.
    private static func makeStores() -> Stores {
        do {
            try SharedStorage.removeLegacyCaptures()
        } catch {
            // It's only mock captures that nothing reads any more, so this can wait for the next launch.
            Logger().error("Can't remove the old capture file: \(error)")
        }
        do {
            let captures = JSONFileCaptureStore(fileURL: try SharedStorage.capturesFileURL())
            let inbox = FileMediaInbox(directory: try SharedStorage.mediaInboxURL())
            return Stores(captures: CappedCaptureStore(base: captures), media: FileMediaStore(), inbox: inbox)
        } catch {
            // Still usable, but nothing persists. Only a build without the App Group entitlement gets here,
            // so it's logged, not shown: `docs/decisions/46-in-memory-fallback-stays-silent.md`.
            Logger().error("Can't open the shared capture store: \(error)")
            // The media is in memory too: next to captures that start out empty, every saved file would look unneeded
            // and be deleted.
            return Stores(
                captures: CappedCaptureStore(base: InMemoryCaptureStore()),
                media: InMemoryMediaStore(),
                inbox: InMemoryMediaInbox()
            )
        }
    }
}
