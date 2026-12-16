import BufferSnapCore
import Foundation
import Testing

/// What happens on the camera screen: taking, removing, the limit, and what it says when something fails.
@MainActor
struct SnapIdeaSessionTests {
    /// Before the thumbnail says so, the file has to be there, whole.
    @Test func aPictureIsInTheInboxBeforeItLooksSaved() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.shutter.hold(1)

            session.takePicture()
            #expect(session.shots.map(\.state) == [.saving])
            #expect(fixture.inboxFolders().isEmpty)

            await fixture.shutter.release(1)
            await waitFor { session.shots.allSatisfy(\.isSaved) }
            let folder = try #require(fixture.inboxFolders().first)
            let file = fixture.files.folder.appending(path: "Inbox/\(folder)/1.jpg")
            #expect(try Data(contentsOf: file) == Data("1".utf8))
        }
    }

    @Test func aSavedPictureHasAThumbnail() async throws {
        let files = try MediaFixtures()
        defer {
            files.remove()
        }
        let picture = try Data(contentsOf: files.picture())
        let model = SnapIdeaModel(
            camera: MockCamera { _, _ in CameraPicture(data: picture, fileExtension: "jpg") },
            inbox: FileMediaInbox(directory: files.folder.appending(path: "Inbox")),
            keepAlive: MockKeepAlive(),
            takeIn: {}
        )
        model.open()
        let session = try #require(model.session)
        Task {
            await session.run()
        }
        await waitFor { session.canTakePicture }

        session.takePicture()
        await waitFor { session.shots.allSatisfy(\.isSaved) }

        guard case .saved(let thumbnail?) = session.shots.first?.state else {
            Issue.record("No thumbnail")
            return
        }
        #expect(try PictureProperties(thumbnail).width == 320)
    }

    /// The second one is ready first, but the idea keeps them as they were taken.
    @Test func picturesStayInTheOrderTheyWereTaken() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.shutter.hold(1)
            session.takePicture()
            await waitForFlashes(1, in: fixture)
            session.takePicture()
            await waitForFlashes(2, in: fixture)

            await fixture.shutter.release(1)
            await fixture.model.done()
            await fixture.settle()

            #expect(try await fixture.captured() == [["1", "2"]])
        }
    }

    @Test func aRemovedPictureIsNotInTheIdea() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(3, in: session)

            session.remove(try #require(session.shots.dropFirst().first).id)
            await waitFor { session.shots.count == 2 }
            await fixture.model.done()
            await fixture.settle()

            #expect(try await fixture.captured() == [["1", "3"]])
        }
    }

    @Test func removingEveryPictureSavesNothing() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(1, in: session)

            session.remove(try #require(session.shots.first).id)
            await fixture.model.done()
            await fixture.environment.takeInMedia()

            #expect(try await fixture.captured().isEmpty)
            #expect(fixture.inboxFolders().isEmpty)
        }
    }

    @Test func itStopsAtTheMostOneIdeaHolds() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(CaptureBatch.maxAttachments, in: session)
            #expect(session.isFull)
            #expect(!session.canTakePicture)

            session.takePicture()
            #expect(session.shots.count == CaptureBatch.maxAttachments)

            session.remove(try #require(session.shots.first).id)
            await waitFor { session.canTakePicture }
            await fixture.take(1, in: session)
            #expect(session.isFull)
        }
    }

    /// Pictures still being saved count too, or quick taps would go past the limit.
    @Test func picturesBeingSavedCountTowardTheLimit() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.shutter.hold(1)

            for _ in 0...CaptureBatch.maxAttachments {
                session.takePicture()
            }

            #expect(session.shots.count == CaptureBatch.maxAttachments)
            await fixture.shutter.release(1)
        }
    }

    /// The thumbnail goes, as the picture isn't there, and the next one that works clears the message.
    @Test(arguments: [Disk.Write.start, .add])
    func aFullIPhoneIsSaidAndThePictureDoesntLookSaved(write: Disk.Write) async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            fixture.disk.fail([write])

            session.takePicture()
            await waitFor { session.notice == .notSaved }
            #expect(session.shots.isEmpty)

            fixture.disk.fail([])
            await fixture.take(1, in: session)
            #expect(session.shots.count == 1)
            #expect(session.notice == nil)
        }
    }

    @Test func aPictureTheCameraDidntGiveIsSaid() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.shutter.fail(1)

            session.takePicture()
            await waitFor { session.notice == .notTaken }

            #expect(session.shots.isEmpty)
            #expect(session.canTakePicture)
        }
    }

    /// It's still in the idea, so it has to stay in the strip.
    @Test func aPictureThatCantBeRemovedStays() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(1, in: session)
            fixture.disk.fail([.remove])

            session.remove(try #require(session.shots.first).id)
            await waitFor { session.notice == .notRemoved }

            #expect(session.shots.count == 1)
        }
    }

    @Test func theFlashAndTheSideApplyToTheNextPicture() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            session.changeFlash()
            await fixture.take(1, in: session)
            session.changeFlash()

            session.turnCamera()
            #expect(!session.canTakePicture)
            await waitFor { session.canTakePicture }
            await fixture.take(1, in: session)

            #expect(await fixture.camera.flashes == [.always, .never])
            #expect(await fixture.camera.position == .front)
            #expect(session.status == .ready(hasFlash: false))
        }
    }

    /// Changing over in the middle of a picture would cut it off.
    @Test func turningTheCameraWaitsForThePictureUnderWay() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.shutter.hold(1)
            session.takePicture()
            await waitForFlashes(1, in: fixture)

            session.turnCamera()
            try await Task.sleep(for: .milliseconds(20))
            #expect(await fixture.camera.position == .back)

            await fixture.shutter.release(1)
            await waitFor { session.canTakePicture }
            #expect(await fixture.camera.position == .front)
            #expect(session.shots.map(\.isSaved) == [true])
        }
    }

    /// Such as a video call: what's taken stays, and the shutter waits for the camera to come back.
    @Test func anInterruptedCameraTakesNoPictures() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(1, in: session)

            await fixture.camera.report(.interrupted)
            await waitFor { session.status == .interrupted }
            session.takePicture()
            #expect(session.shots.count == 1)

            await fixture.camera.report(.ready(hasFlash: true))
            await waitFor { session.canTakePicture }
        }
    }

    // MARK: Permission

    @Test func itAsksForTheCameraTheFirstTime() async throws {
        let fixture = try SnapIdeaFixture(permission: .undetermined)
        defer {
            fixture.files.remove()
        }

        let session = try await fixture.open()

        #expect(session.permission == .granted)
        #expect(await fixture.camera.requestCount == 1)
    }

    @Test(arguments: [CameraPermission.denied, .restricted])
    func withoutPermissionTheCameraStaysOff(permission: CameraPermission) async throws {
        let fixture = try SnapIdeaFixture(permission: permission)
        defer {
            fixture.files.remove()
        }
        fixture.model.open()
        let session = try #require(fixture.model.session)

        await session.run()

        #expect(session.permission == permission)
        #expect(!session.canTakePicture)
        #expect(await fixture.camera.requestCount == 0)
        #expect(await fixture.camera.position == nil)
    }

    private func waitForFlashes(_ count: Int, in fixture: SnapIdeaFixture) async {
        let deadline = ContinuousClock.now + .seconds(5)
        while await fixture.camera.flashes.count < count, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(1))
        }
        #expect(await fixture.camera.flashes.count == count)
    }
}
