import BufferSnapCore
import Foundation
import Testing

/// Holding the shutter to record a clip: how a hold differs from a tap, the microphone, and keeping a clip however it
/// ends (`docs/decisions/190-record-clips-in-snap.md`).
@MainActor
struct SnapIdeaRecordingTests {
    @Test func holdingTheShutterRecordsAClip() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()

            await fixture.holdShutter(in: session)
            #expect(await fixture.camera.isRecording)
            #expect(session.shots.isEmpty)
            session.releaseShutter()
            await waitFor { session.shots.allSatisfy(\.isSaved) && !session.shots.isEmpty }

            #expect(session.shots.map(\.kind) == [.clip(duration: 3)])
            #expect(await fixture.camera.clipsWithSound == [true])
            #expect(await fixture.camera.flashes.isEmpty)
            await fixture.model.done()
            await fixture.settle()
            #expect(try await fixture.captured() == [["clip 1"]])
        }
    }

    /// Nothing waits for the hold to be ruled out: the picture is taken as the finger comes up.
    @Test func aTapTakesAPictureAndRecordsNothing() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()

            session.pressShutter()
            session.releaseShutter()
            #expect(session.shots.map(\.state) == [.saving])
            await waitFor { session.shots.allSatisfy(\.isSaved) }

            #expect(session.shots.map(\.kind) == [.picture])
            #expect(await fixture.camera.clipsWithSound.isEmpty)
        }
    }

    @Test func picturesAndClipsBecomeOneIdeaInTheOrderTheyWereTaken() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(1, in: session)
            await fixture.record(in: session)
            await fixture.take(1, in: session)

            await fixture.model.done()
            await fixture.settle()

            #expect(try await fixture.captured() == [["1", "clip 1", "2"]])
        }
    }

    /// The camera took too long to tell it from a tap, so it's a picture, and the clip's file goes.
    @Test func aClipUnderHalfASecondBecomesAPicture() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.shutter.setDuration(0.4, ofClip: 1)

            await fixture.holdShutter(in: session)
            session.releaseShutter()
            await waitFor { session.recording == nil && !session.shots.isEmpty }
            await waitFor { session.shots.allSatisfy(\.isSaved) }

            #expect(session.shots.map(\.kind) == [.picture])
            let clip = try #require(await fixture.shutter.clipURLs[1])
            #expect(!FileManager.default.fileExists(atPath: clip.path(percentEncoded: false)))
            await fixture.model.done()
            await fixture.settle()
            #expect(try await fixture.captured() == [["1"]])
        }
    }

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

    /// One question at a time: the camera's when it opens, the microphone's only when someone first wants a clip.
    @Test func theFirstHoldOnlyAsksForTheMicrophone() async throws {
        let fixture = try SnapIdeaFixture(microphone: .undetermined)
        defer {
            fixture.files.remove()
        }
        let session = try await fixture.open()
        #expect(await fixture.camera.microphoneRequestCount == 0)

        session.pressShutter()
        await waitFor { session.recording == nil && session.canTakePicture }
        await waitForMicrophoneQuestions(1, in: fixture)
        session.releaseShutter()

        #expect(await fixture.camera.clipsWithSound.isEmpty)
        #expect(session.shots.isEmpty)
        await fixture.record(in: session)
        #expect(await fixture.camera.clipsWithSound == [true])
        #expect(await fixture.camera.microphoneRequestCount == 1)
    }

    @Test func withoutTheMicrophoneAClipHasNoSoundAndSaysSoOnce() async throws {
        let fixture = try SnapIdeaFixture(microphone: .denied)
        defer {
            fixture.files.remove()
        }
        let session = try await fixture.open()

        await fixture.holdShutter(in: session)
        #expect(session.notice == .noSound)
        session.releaseShutter()
        await waitFor { session.recording == nil && session.shots.allSatisfy(\.isSaved) }
        await fixture.holdShutter(in: session)
        #expect(session.notice == nil)
        session.releaseShutter()
        await waitFor { session.recording == nil && session.shots.allSatisfy(\.isSaved) }

        #expect(await fixture.camera.clipsWithSound == [false, false])
        #expect(await fixture.camera.microphoneRequestCount == 0)
        #expect(session.shots.count == 2)
    }

    /// VoiceOver can't hold, so it has an action of its own.
    @Test func aClipCanStartAndStopWithoutAHold() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()

            session.startRecording()
            await waitFor { session.recording.isRecording }
            session.stopRecording()
            await waitFor { session.recording == nil && session.shots.allSatisfy(\.isSaved) }

            #expect(session.shots.map(\.kind) == [.clip(duration: 3)])
        }
    }

    @Test func whileRecordingTheCameraNeitherTurnsNorTakesPictures() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.holdShutter(in: session)

            #expect(!session.canTakePicture)
            #expect(!session.canTurnCamera)
            #expect(session.canUseShutter)
            session.takePicture()
            session.turnCamera()
            session.releaseShutter()
            await waitFor { session.recording == nil && session.shots.allSatisfy(\.isSaved) }

            #expect(await fixture.camera.flashes.isEmpty)
            #expect(session.position == .back)
        }
    }

    @Test func aClipCountsAsOneOfTheTen() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(CaptureBatch.maxAttachments - 1, in: session)
            await fixture.record(in: session)

            #expect(session.isFull)
            #expect(!session.canUseShutter)
            session.pressShutter()
            #expect(!session.isShutterPressed)
        }
    }

    /// The inbox has a copy, made in no time on the same disk, so the camera's own file goes.
    @Test func theCamerasFileIsDeletedOnceTheClipIsInTheInbox() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.record(in: session)

            let clip = try #require(await fixture.shutter.clipURLs[1])
            #expect(!FileManager.default.fileExists(atPath: clip.path(percentEncoded: false)))
            let folder = try #require(fixture.inboxFolders().first)
            let file = fixture.files.folder.appending(path: "Inbox/\(folder)/1.mov")
            #expect(try Data(contentsOf: file) == Data("clip 1".utf8))
        }
    }

    @Test func aClipTheCameraDidntGiveIsSaid() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.shutter.failClip(1)

            await fixture.holdShutter(in: session)
            session.releaseShutter()
            await waitFor { session.notice == .clipNotRecorded }

            #expect(session.shots.isEmpty)
            #expect(session.canTakePicture)
        }
    }

    @Test func aClipThatCantBeSavedIsSaid() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            fixture.disk.fail([.add])

            await fixture.holdShutter(in: session)
            session.releaseShutter()
            await waitFor { session.notice == .clipNotSaved }

            #expect(session.shots.isEmpty)
            let clip = try #require(await fixture.shutter.clipURLs[1])
            #expect(!FileManager.default.fileExists(atPath: clip.path(percentEncoded: false)))
        }
    }

    // MARK: Helpers

    private func waitForMicrophoneQuestions(_ count: Int, in fixture: SnapIdeaFixture) async {
        let deadline = ContinuousClock.now + patience
        while await fixture.camera.microphoneRequestCount < count, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(1))
        }
        #expect(await fixture.camera.microphoneRequestCount == count)
    }
}
