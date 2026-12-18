import BufferSnapCore
import Foundation
import Testing

/// How a clip ends: let go, by itself at its limit, Done, leaving the app, or a touch taken away. What's recorded is
/// kept each time, and a clip too short to keep is a picture only if the shutter was let go
/// (`docs/decisions/190-record-clips-in-snap.md`).
@MainActor
struct SnapIdeaClipEndingTests {
    /// As at the limit, or when a call comes in. Letting go afterwards takes no picture.
    @Test func aClipThatStopsByItselfIsKept() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()

            await fixture.holdShutter(in: session)
            await fixture.camera.endRecording()
            await waitFor { session.recording == nil && session.shots.count == 1 }
            session.releaseShutter()
            await waitFor { session.shots.allSatisfy(\.isSaved) }

            #expect(session.shots.map(\.kind) == [.clip(duration: 3)])
            #expect(await fixture.camera.flashes.isEmpty)
        }
    }

    @Test func aClipStopsAtTheLimitAndIsKept() async throws {
        let fixture = try SnapIdeaFixture(clipLimit: .milliseconds(50))
        defer {
            fixture.files.remove()
        }
        let session = try await fixture.open()
        await fixture.shutter.setDuration(CameraClip.maxDuration, ofClip: 1)

        await fixture.holdShutter(in: session)
        await waitFor { session.recording == nil && session.shots.count == 1 }
        await waitFor { session.shots.allSatisfy(\.isSaved) }

        #expect(session.shots.map(\.kind) == [.clip(duration: CameraClip.maxDuration)])
        #expect(session.isShutterPressed)
        session.releaseShutter()
        #expect(session.shots.count == 1)
    }

    /// Locking the iPhone, answering a call or going to the Home Screen.
    @Test func leavingTheAppMidClipKeepsIt() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(1, in: session)
            await fixture.holdShutter(in: session)

            fixture.model.appLeftTheScreen()
            #expect(fixture.keepAlive.isHolding)
            await fixture.settle()

            #expect(await !fixture.camera.isRecording)
            #expect(try await fixture.captured() == [["1", "clip 1"]])
        }
    }

    @Test func doneMidClipKeepsIt() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.holdShutter(in: session)

            await fixture.model.done()
            await fixture.settle()

            #expect(fixture.model.session == nil)
            #expect(try await fixture.captured() == [["clip 1"]])
        }
    }

    /// A call or an alert took the touch: the clip so far is kept, and no picture comes of it.
    @Test func aTouchTakenAwayEndsTheClipWithoutAPicture() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.holdShutter(in: session)

            session.cancelShutter()
            await waitFor { session.recording == nil && session.shots.allSatisfy(\.isSaved) }

            #expect(session.shots.map(\.kind) == [.clip(duration: 3)])
            #expect(await fixture.camera.flashes.isEmpty)
        }
    }

    @Test func aShortClipWhoseTouchWasTakenAwayLeavesNothing() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.shutter.setDuration(0.2, ofClip: 1)
            await fixture.holdShutter(in: session)

            session.cancelShutter()
            await waitFor { session.recording == nil }

            #expect(session.shots.isEmpty)
            #expect(await fixture.camera.flashes.isEmpty)
        }
    }

    /// On an iPhone, a camera let go of at once can end the clip before it records anything, and with no file.
    @Test func aHoldLetGoBeforeTheCameraRecordsIsATap() async throws {
        let files = try MediaFixtures()
        defer {
            files.remove()
        }
        let camera = SlowClipCamera(failsAtOnce: false)
        let model = SnapIdeaModel(
            camera: camera, inbox: FileMediaInbox(directory: files.folder.appending(path: "Inbox")),
            keepAlive: MockKeepAlive(), holdToRecord: .zero, takeIn: {})
        let session = try await open(model)

        session.pressShutter()
        await camera.waitForTheClip()
        #expect(session.recording == .starting)
        session.releaseShutter()
        await waitFor { session.recording == nil && session.shots.allSatisfy(\.isSaved) && !session.shots.isEmpty }

        #expect(session.shots.map(\.kind) == [.picture])
        #expect(session.notice == nil)
    }

    /// While the finger is still down, a camera that can't record says so, rather than taking a picture.
    @Test func aCameraThatCantRecordSaysSo() async throws {
        let files = try MediaFixtures()
        defer {
            files.remove()
        }
        let camera = SlowClipCamera(failsAtOnce: true)
        let model = SnapIdeaModel(
            camera: camera, inbox: FileMediaInbox(directory: files.folder.appending(path: "Inbox")),
            keepAlive: MockKeepAlive(), holdToRecord: .zero, takeIn: {})
        let session = try await open(model)

        session.pressShutter()
        await waitFor { session.notice == .clipNotRecorded }
        session.releaseShutter()

        #expect(session.shots.isEmpty)
    }

    // MARK: Helpers

    private func open(_ model: SnapIdeaModel) async throws -> SnapIdeaSession {
        model.open()
        let session = try #require(model.session)
        Task {
            await session.run()
        }
        await waitFor { session.canTakePicture }
        return session
    }
}

/// A camera whose clip never starts recording: it ends with no file when it's stopped, or at once.
private actor SlowClipCamera: Camera {
    private let base = MockCamera()
    private let failsAtOnce: Bool
    private var clip: AsyncThrowingStream<CameraRecording, any Error>.Continuation?

    init(failsAtOnce: Bool) {
        self.failsAtOnce = failsAtOnce
    }

    func waitForTheClip() async {
        while clip == nil {
            await Task.yield()
        }
    }

    func permission() async -> CameraPermission {
        await base.permission()
    }

    func requestPermission() async -> CameraPermission {
        await base.requestPermission()
    }

    func start(_ position: CameraPosition) async -> AsyncStream<CameraStatus> {
        await base.start(position)
    }

    func turn(to position: CameraPosition) async {
        await base.turn(to: position)
    }

    func takePicture(flash: CameraFlash) async throws -> CameraPicture {
        try await base.takePicture(flash: flash)
    }

    func record(withSound: Bool) -> AsyncThrowingStream<CameraRecording, any Error> {
        let (stream, continuation) = AsyncThrowingStream<CameraRecording, any Error>.makeStream()
        if failsAtOnce {
            continuation.finish(throwing: CameraError.noClip)
        } else {
            clip = continuation
        }
        return stream
    }

    func stopRecording() {
        clip?.finish(throwing: CameraError.noClip)
    }

    func microphonePermission() -> CameraPermission {
        .granted
    }

    func requestMicrophonePermission() -> CameraPermission {
        .granted
    }

    func stop() async {
        await base.stop()
    }
}
