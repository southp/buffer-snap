import BufferSnapCore
import Foundation
import Testing

/// What can get in between a camera session's start and its end: the app being killed, the inbox being taken in,
/// another press of the control, and iOS's question.
@MainActor
struct SnapIdeaInterruptionTests {
    // MARK: Being killed

    /// The acceptance criterion: killing the app mid-session loses no picture. Nothing of the first app runs again.
    @Test func theNextLaunchTakesInWhatAKilledAppLeft() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(2, in: session)
            await fixture.shutter.hold(3)
            session.takePicture()

            let relaunched = try SnapIdeaFixture(reusing: fixture)
            await relaunched.environment.takeInMedia()

            #expect(try await relaunched.captured() == [["1", "2"]])
        }
    }

    @Test func aSessionAfterAKilledOneIsACaptureOfItsOwn() async throws {
        try await SnapIdeaFixture.run { fixture in
            await fixture.take(1, in: try await fixture.open())

            let relaunched = try SnapIdeaFixture(reusing: fixture)
            let session = try await relaunched.open()
            await relaunched.take(2, in: session)
            await relaunched.environment.takeInMedia()
            #expect(try await relaunched.captured() == [["1"]])

            relaunched.clock.advance(by: 1)
            await relaunched.model.done()
            await relaunched.settle()
            #expect(try await relaunched.captured() == [["1"], ["1", "2"]])
        }
    }

    // MARK: The inbox being taken in meanwhile

    /// The app takes in the inbox whenever it becomes active, such as after Control Center, and on each dictation.
    @Test func takingInTheInboxLeavesTheSessionAlone() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(1, in: session)

            await fixture.environment.takeInMedia()
            #expect(try await fixture.captured().isEmpty)

            await fixture.take(1, in: session)
            await fixture.model.done()
            await fixture.settle()
            #expect(try await fixture.captured() == [["1", "2"]])
        }
    }

    // MARK: Pressing again

    @Test func aSecondPressKeepsTheSession() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(1, in: session)

            fixture.model.open()

            #expect(fixture.model.session === session)
            #expect(session.shots.count == 1)
        }
    }

    /// The first one still needs the camera for its last picture, so the second waits its turn.
    @Test func aPressWhileASessionEndsStartsAnother() async throws {
        try await SnapIdeaFixture.run { fixture in
            let first = try await fixture.open()
            await fixture.shutter.hold(1)
            first.takePicture()
            async let done: Void = fixture.model.done()
            await waitFor { first.isEnding }

            fixture.model.open()
            let second = try #require(fixture.model.session)
            #expect(second !== first)
            Task {
                await second.run()
            }
            try await Task.sleep(for: .milliseconds(20))
            #expect(!second.canTakePicture)

            await fixture.shutter.release(1)
            await done
            await waitFor { second.canTakePicture }
            #expect(fixture.model.session === second)
            fixture.clock.advance(by: 1)
            await fixture.take(1, in: second)
            await fixture.model.done()
            await fixture.settle()
            #expect(try await fixture.captured() == [["1"], ["2"]])
        }
    }

    /// The control can launch the app in the background, before it's ever on screen.
    @Test func startingInTheBackgroundDoesntEndTheSession() async throws {
        let model = SnapIdeaModel(
            camera: MockCamera(), inbox: InMemoryMediaInbox(), keepAlive: MockKeepAlive(), takeIn: {})
        model.open()

        model.appLeftTheScreen()
        #expect(model.session != nil)

        model.appBecameActive()
        model.appLeftTheScreen()
        #expect(model.session == nil)
    }

    /// Someone who leaves with the question still up never gets a camera turned on behind their back.
    @Test func answeringThePermissionQuestionAfterLeavingLeavesTheCameraOff() async throws {
        let camera = SlowPermissionCamera()
        let model = SnapIdeaModel(
            camera: camera, inbox: InMemoryMediaInbox(), keepAlive: MockKeepAlive(), takeIn: {})
        model.appBecameActive()
        model.open()
        let session = try #require(model.session)
        let run = Task {
            await session.run()
        }
        await camera.waitForTheQuestion()

        model.appLeftTheScreen()
        await camera.answer()
        await run.value

        #expect(await camera.startCount == 0)
    }

    // MARK: Signing in

    /// They're from before the sign-in, which may be someone else's, so they mustn't go there by themselves.
    @Test func picturesStillToBeHandedOverAreHeldAtASignIn() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(1, in: session)
            fixture.disk.fail([.complete])
            fixture.model.appLeftTheScreen()
            await fixture.settle()
            fixture.disk.fail([])
            let appModel = AppModel(auth: fixture.environment.auth, ideas: fixture.environment.submissions)

            await fixture.model.finishEarlierSessions()
            await appModel.signIn()

            #expect(try await fixture.environment.captureStore.all().map(\.failure) == [.heldAtSignIn])
            #expect(appModel.ideasToConfirm == 1)
        }
    }

    @Test func aSignInWaitsForASessionThatsStillClosing() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.shutter.hold(1)
            session.takePicture()
            fixture.model.appLeftTheScreen()

            async let finished: Void = fixture.model.finishEarlierSessions()
            await fixture.shutter.release(1)
            await finished

            #expect(try await fixture.captured() == [["1"]])
        }
    }

    /// Such as when Snap an Idea is pressed while Buffer is still answering a sign-in. What's shot before Done is
    /// nobody's yet, and from then on it's whoever is signed in.
    @Test func aSignInDuringASessionLeavesItAlone() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(1, in: session)
            let appModel = AppModel(auth: fixture.environment.auth, ideas: fixture.environment.submissions)

            await appModel.signIn()
            await fixture.take(1, in: session)
            await fixture.model.done()
            await fixture.settle()

            #expect(appModel.ideasToConfirm == nil)
            #expect(try await fixture.captured() == [["1", "2"]])
        }
    }

    // MARK: With a dictation

    /// The acceptance criterion: pictures, then a dictation within the window, are one idea.
    @Test func picturesAndADictationSoonAfterAreOneIdea() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(2, in: session)
            await fixture.model.done()
            await fixture.settle()
            try await fixture.environment.captureStore.add(
                Capture(kind: .text, createdAt: fixture.clock.now + 120, text: "What a view"))

            let captures = try await fixture.environment.captureStore.all()
            let batches = fixture.environment.submissions.batches(of: captures)

            #expect(batches.count == 1)
            #expect(batches.first?.media.count == 2)
            #expect(batches.first?.text == "What a view")
        }
    }
}

/// A camera whose permission question stays up until a test answers it.
private actor SlowPermissionCamera: Camera {
    private(set) var startCount = 0
    private var question: CheckedContinuation<Void, Never>?

    func waitForTheQuestion() async {
        while question == nil {
            await Task.yield()
        }
    }

    func answer() {
        question?.resume()
        question = nil
    }

    func permission() -> CameraPermission {
        .undetermined
    }

    func requestPermission() async -> CameraPermission {
        await withCheckedContinuation { question = $0 }
        return .granted
    }

    func start(_ position: CameraPosition) -> AsyncStream<CameraStatus> {
        startCount += 1
        return AsyncStream { $0.finish() }
    }

    func turn(to position: CameraPosition) {}

    func takePicture(flash: CameraFlash) throws -> CameraPicture {
        throw CameraError.noPicture
    }

    func record(withSound: Bool) -> AsyncThrowingStream<CameraRecording, any Error> {
        AsyncThrowingStream { $0.finish(throwing: CameraError.noClip) }
    }

    func stopRecording() {}

    func microphonePermission() -> CameraPermission {
        .granted
    }

    func requestMicrophonePermission() -> CameraPermission {
        .granted
    }

    func stop() {}
}
