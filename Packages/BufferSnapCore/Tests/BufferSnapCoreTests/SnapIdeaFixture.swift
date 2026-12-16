import BufferSnapCore
import Foundation
import Synchronization
import Testing

/// Snap an Idea on real folders, which outlive the app, with a camera whose pictures a test can hold back.
@MainActor
struct SnapIdeaFixture {
    let files: MediaFixtures
    let shutter = Shutter()
    let camera: MockCamera
    let disk = Disk()
    let keepAlive = MockKeepAlive()
    let clock = ManualDictationClock()
    /// The app as it's built, so a session goes the same way to a capture as it does there.
    let environment: AppEnvironment
    let model: SnapIdeaModel

    /// `reusing` starts the app again on what an earlier one left behind.
    init(
        reusing earlier: SnapIdeaFixture? = nil,
        permission: CameraPermission = .granted,
        answer: CameraPermission = .granted
    ) throws {
        let files = try earlier?.files ?? MediaFixtures()
        self.files = files
        let shutter = shutter
        let camera = MockCamera(permission: permission, answer: answer) { number, _ in
            try await shutter.picture(number)
        }
        self.camera = camera
        let environment = AppEnvironment(
            captureStore: JSONFileCaptureStore(fileURL: files.folder.appending(path: "captures.json")),
            mediaStore: FileMediaStore(directory: files.folder.appending(path: "Media", directoryHint: .isDirectory)),
            mediaInbox: FullDiskInbox(
                base: FileMediaInbox(directory: files.folder.appending(path: "Inbox", directoryHint: .isDirectory)),
                disk: disk
            ),
            auth: MockAuthService(),
            bufferClient: MockBufferClient(),
            connectivity: MockConnectivityMonitor(),
            batchWindow: InMemoryBatchWindowSetting(window: 300)
        )
        self.environment = environment
        // The queue goes by the real time, and would send pictures from long ago at once.
        clock.advance(by: Date.now.timeIntervalSince(clock.now))
        let clock = clock
        model = SnapIdeaModel(
            camera: camera,
            inbox: environment.mediaInbox,
            keepAlive: keepAlive,
            now: { clock.now },
            takeIn: { await environment.takeInMedia() }
        )
        model.appBecameActive()
    }

    /// Runs `test` on a fixture of its own, and cleans up after it.
    static func run(_ test: (SnapIdeaFixture) async throws -> Void) async throws {
        let fixture = try SnapIdeaFixture()
        defer {
            fixture.files.remove()
        }
        try await test(fixture)
    }

    /// Presses Snap an Idea, and waits until the camera is ready.
    func open() async throws -> SnapIdeaSession {
        try await open(in: model)
    }

    /// The same, in a model that a test made itself.
    func open(in model: SnapIdeaModel) async throws -> SnapIdeaSession {
        model.open()
        let session = try #require(model.session)
        Task {
            await session.run()
        }
        await waitFor { session.canTakePicture }
        return session
    }

    /// Takes `count` pictures, and waits until they're saved.
    func take(_ count: Int, in session: SnapIdeaSession) async {
        for _ in 0..<count {
            session.takePicture()
        }
        await waitFor { session.shots.allSatisfy(\.isSaved) }
    }

    /// Waits until nothing is closing or being sent any more.
    func settle() async {
        await waitFor { !keepAlive.isHolding }
    }

    /// What's in each capture's files, oldest capture first.
    func captured() async throws -> [[String]] {
        var contents: [[String]] = []
        for capture in try await environment.captureStore.all().sorted(by: { $0.createdAt < $1.createdAt }) {
            var ofCapture: [String] = []
            for file in capture.media ?? [] {
                let url = try #require(await environment.mediaStore.fileURL(for: file))
                ofCapture.append(try #require(String(data: try Data(contentsOf: url), encoding: .utf8)))
            }
            contents.append(ofCapture)
        }
        return contents
    }

    /// The folders in the inbox, one per session that's not a capture yet.
    func inboxFolders() -> [String] {
        let inbox = files.folder.appending(path: "Inbox").path(percentEncoded: false)
        return (try? FileManager.default.contentsOfDirectory(atPath: inbox)) ?? []
    }
}

extension SnapIdeaSession.Shot {
    var isSaved: Bool {
        if case .saved = state {
            return true
        }
        return false
    }
}

/// Gives picture 1 the content `1`, and so on, at once unless a test holds it back.
actor Shutter {
    private var heldNumbers: Set<Int> = []
    private var failingNumbers: Set<Int> = []

    func hold(_ number: Int) {
        heldNumbers.insert(number)
    }

    func release(_ number: Int) {
        heldNumbers.remove(number)
    }

    func fail(_ number: Int) {
        failingNumbers.insert(number)
    }

    func picture(_ number: Int) async throws -> CameraPicture {
        while heldNumbers.contains(number) {
            try await Task.sleep(for: .milliseconds(1))
        }
        if failingNumbers.contains(number) {
            throw CameraError.noPicture
        }
        return CameraPicture(data: Data("\(number)".utf8), fileExtension: "jpg")
    }
}

/// Which writes fail, as on an iPhone with no room left.
final class Disk: Sendable {
    enum Write: Sendable {
        case start
        case add
        case remove
        case complete
    }

    private let failing = Mutex<Set<Write>>([])

    func fail(_ writes: Set<Write>) {
        failing.withLock { $0 = writes }
    }

    func check(_ write: Write) throws {
        if failing.withLock({ $0.contains(write) }) {
            throw CocoaError(.fileWriteOutOfSpace)
        }
    }
}

private struct FullDiskInbox: MediaInbox {
    let base: FileMediaInbox
    let disk: Disk

    func start(from source: MediaSource, at date: Date) async throws -> any MediaInboxWriter {
        try disk.check(.start)
        return FullDiskWriter(base: try await base.start(from: source, at: date), disk: disk)
    }

    func closeReady(at now: Date) async throws -> [InboxEntry] {
        try await base.closeReady(at: now)
    }

    func remove(_ id: InboxEntry.ID) async throws {
        try await base.remove(id)
    }
}

private struct FullDiskWriter: MediaInboxWriter {
    let base: any MediaInboxWriter
    let disk: Disk

    func add(copying url: URL) throws -> InboxFile {
        try disk.check(.add)
        return try base.add(copying: url)
    }

    func add(_ data: Data, fileExtension: String) throws -> InboxFile {
        try disk.check(.add)
        return try base.add(data, fileExtension: fileExtension)
    }

    func remove(_ file: InboxFile) throws {
        try disk.check(.remove)
        try base.remove(file)
    }

    func complete(at date: Date) throws {
        try disk.check(.complete)
        try base.complete(at: date)
    }
}
