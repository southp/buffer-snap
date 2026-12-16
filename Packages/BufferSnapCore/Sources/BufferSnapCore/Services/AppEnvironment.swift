/// Every service the app needs, built once at the composition root (`BufferSnapApp`) and handed down.
public struct AppEnvironment: Sendable {
    /// The captures. Removing one through this also deletes its files from `mediaStore`.
    public let captureStore: any CaptureStore
    /// The files behind the captures' pictures and videos.
    public let mediaStore: any MediaStore
    public let auth: any AuthService
    /// The one queue, on the one `AuthService`: everything that sends goes through this.
    public let submissions: SubmissionQueue
    public let connectivity: any ConnectivityMonitor
    public let batchWindow: any BatchWindowSetting
    /// The signed-in account between launches. It's asked for through `submissions`, which keeps Buffer's rate limit.
    public let accountStore: any AccountStore
    /// Downloads the account's picture from Buffer's bucket on S3: not Buffer's API, so not through `submissions`.
    public let avatarDownloader: any AvatarDownloader
    /// The account's picture between launches.
    public let avatarStore: any AvatarImageStore
    private let mediaCleaner: MediaCleaningCaptureStore

    /// `captureStore` and `mediaStore` belong together: a file that no capture in `captureStore` names gets deleted.
    public init(
        captureStore: any CaptureStore,
        mediaStore: any MediaStore = InMemoryMediaStore(),
        auth: any AuthService,
        bufferClient: any BufferClient,
        connectivity: any ConnectivityMonitor,
        batchWindow: any BatchWindowSetting,
        accountStore: any AccountStore = InMemoryAccountStore(),
        avatarDownloader: any AvatarDownloader = NoAvatarDownloader(),
        avatarStore: any AvatarImageStore = InMemoryAvatarImageStore()
    ) {
        let mediaCleaner = MediaCleaningCaptureStore(base: captureStore, media: mediaStore)
        self.mediaCleaner = mediaCleaner
        self.captureStore = mediaCleaner
        self.mediaStore = mediaStore
        self.auth = auth
        submissions = SubmissionQueue(
            store: mediaCleaner,
            auth: auth,
            client: bufferClient,
            planner: SubmissionPlanner { batchWindow.window }
        )
        self.connectivity = connectivity
        self.batchWindow = batchWindow
        self.accountStore = accountStore
        self.avatarDownloader = avatarDownloader
        self.avatarStore = avatarStore
    }

    /// Deletes the files no capture needs, for launch: a crash can leave some behind.
    public func cleanUpMedia() async {
        await mediaCleaner.cleanUp()
    }

    /// An environment of mocks: an in-memory store that starts with `seed`, a sign-in that always succeeds, a
    /// Buffer that accepts everything, a connection that never changes, no batching, and no saved account or picture.
    public static func mock(seed: [Capture]) -> AppEnvironment {
        AppEnvironment(
            captureStore: InMemoryCaptureStore(seed: seed),
            auth: MockAuthService(),
            bufferClient: MockBufferClient(),
            connectivity: MockConnectivityMonitor(),
            batchWindow: InMemoryBatchWindowSetting(window: BatchWindow.off)
        )
    }
}
