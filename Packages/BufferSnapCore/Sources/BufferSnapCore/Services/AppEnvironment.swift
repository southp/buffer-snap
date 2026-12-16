/// Every service the app needs, built once at the composition root (`BufferSnapApp`) and handed down.
public struct AppEnvironment: Sendable {
    /// The captures. Removing one through this also deletes its files from `mediaStore`.
    public let captureStore: any CaptureStore
    /// The files behind the captures' pictures and videos.
    public let mediaStore: any MediaStore
    /// Where the share extension and the camera leave pictures and videos. `takeInMedia()` makes captures of them.
    public let mediaInbox: any MediaInbox
    public let auth: any AuthService
    /// Uploads pictures and videos. `submissions` tells it what to upload, and what it's doing is asked there too.
    public let mediaUploader: any MediaUploader
    /// Moves the files to Buffer. `BufferSnapApp` asks it for what came while the app was away.
    public let uploadTransport: any UploadTransport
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
    private let mediaIntake: MediaIntake

    /// `mediaPreparer` and `uploadTransport` go together too: what the mock prepares still has its location, so it must
    /// never reach a real transport.
    ///
    /// `captureStore` and `mediaStore` belong together: a file that no capture in `captureStore` names gets deleted.
    public init(
        captureStore: any CaptureStore,
        mediaStore: any MediaStore = InMemoryMediaStore(),
        mediaInbox: any MediaInbox = InMemoryMediaInbox(),
        mediaPreparer: any MediaPreparer = MockMediaPreparer(),
        uploadTransport: any UploadTransport = InProcessUploadTransport.mock(),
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
        self.mediaInbox = mediaInbox
        let mediaIntake = MediaIntake(inbox: mediaInbox, captures: mediaCleaner, media: mediaStore)
        self.mediaIntake = mediaIntake
        self.auth = auth
        self.uploadTransport = uploadTransport
        let mediaUploader = BufferMediaUploader(
            store: mediaCleaner,
            media: mediaStore,
            preparer: mediaPreparer,
            transport: uploadTransport,
            auth: auth
        )
        self.mediaUploader = mediaUploader
        submissions = SubmissionQueue(
            store: mediaCleaner,
            auth: auth,
            client: bufferClient,
            uploader: mediaUploader,
            planner: SubmissionPlanner { batchWindow.window },
            takeInMedia: { await mediaIntake.takeIn() }
        )
        self.connectivity = connectivity
        self.batchWindow = batchWindow
        self.accountStore = accountStore
        self.avatarDownloader = avatarDownloader
        self.avatarStore = avatarStore
    }

    /// Makes captures of what's in the inbox, for when the app comes to the foreground or iOS wakes it. The queue does
    /// the same before each pass, but there's none while Buffer has asked to wait, and one that's still sending would
    /// keep the list waiting.
    ///
    /// Returns when that's done or the caller is cancelled, which stops only the waiting.
    public func takeInMedia() async {
        let work = Task {
            if await mediaIntake.takeIn() {
                // The list shows them, and the queue waits for their window.
                await submissions.replan()
            }
        }
        await work.waitUnlessCancelled()
    }

    /// Deletes the files no capture needs, and the copies no upload does, for launch: a crash can leave some behind.
    public func cleanUpMedia() async {
        await mediaCleaner.cleanUp()
        await mediaUploader.recheck()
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
