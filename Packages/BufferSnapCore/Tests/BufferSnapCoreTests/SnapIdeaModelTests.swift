import BufferSnapCore
import Foundation
import Testing

/// How a camera session ends, by Done or by leaving the app, on real folders. Whatever happens, each picture that was
/// taken ends up in a capture, or someone is told.
@MainActor
struct SnapIdeaModelTests {
    // MARK: Done

    @Test func doneMakesOneCaptureAndShowsTheList() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(2, in: session)
            fixture.clock.advance(by: 60)

            await fixture.model.done()
            #expect(fixture.model.session == nil)
            await fixture.settle()

            #expect(try await fixture.captured() == [["1", "2"]])
            let capture = try #require(try await fixture.environment.captureStore.all().first)
            #expect(capture.createdAt == fixture.clock.now)
            #expect(await fixture.camera.position == nil)
        }
    }

    /// Before that, the list would look as if the pictures were gone.
    @Test func theListShowsOnceThePicturesAreInItAndSendingDoesntKeepItWaiting() async throws {
        try await SnapIdeaFixture.run { fixture in
            var sessionWhileTakingIn: SnapIdeaSession?
            let (sending, finishSending) = AsyncStream<Void>.makeStream()
            let box = ModelBox()
            let model = SnapIdeaModel(
                camera: fixture.camera,
                inbox: fixture.environment.mediaInbox,
                keepAlive: fixture.keepAlive,
                takeIn: {
                    sessionWhileTakingIn = box.model?.session
                    await fixture.environment.takeInMedia()
                },
                onSaved: {
                    for await _ in sending {}
                }
            )
            box.model = model
            let session = try await fixture.open(in: model)
            await fixture.take(1, in: session)

            await model.done()

            #expect(sessionWhileTakingIn === session)
            #expect(model.session == nil)
            #expect(try await fixture.captured() == [["1"]])
            #expect(fixture.keepAlive.isHolding)
            finishSending.finish()
            await fixture.settle()
        }
    }

    @Test func doneWithNoPicturesSavesNothing() async throws {
        try await SnapIdeaFixture.run { fixture in
            _ = try await fixture.open()

            await fixture.model.done()
            await fixture.environment.takeInMedia()

            #expect(fixture.model.session == nil)
            #expect(try await fixture.captured().isEmpty)
            #expect(fixture.inboxFolders().isEmpty)
            #expect(!fixture.keepAlive.isHolding)
        }
    }

    @Test func doneWaitsForThePictureUnderWay() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.shutter.hold(1)
            session.takePicture()

            async let done: Void = fixture.model.done()
            await waitFor { session.isEnding }
            #expect(fixture.model.session != nil)
            #expect(!session.canTakePicture)
            await fixture.shutter.release(1)
            await done
            await fixture.settle()

            #expect(fixture.model.session == nil)
            #expect(try await fixture.captured() == [["1"]])
        }
    }

    /// Closing the camera would look as if the last picture had been saved.
    @Test func doneStaysWhenTheLastPictureCantBeSaved() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(1, in: session)
            fixture.disk.fail([.add])
            session.takePicture()

            await fixture.model.done()
            #expect(fixture.model.session === session)
            #expect(session.notice == .notSaved)
            #expect(session.canTakePicture)
            #expect(!fixture.model.hasLostPicture)

            await fixture.model.done()
            await fixture.settle()
            #expect(fixture.model.session == nil)
            #expect(try await fixture.captured() == [["1"]])
        }
    }

    @Test func doneStaysWhenTheSessionCantBeCompleted() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(1, in: session)
            fixture.disk.fail([.complete])

            await fixture.model.done()
            #expect(fixture.model.session === session)
            #expect(session.notice == .notFinished)

            fixture.disk.fail([])
            await fixture.model.done()
            await fixture.settle()
            #expect(try await fixture.captured() == [["1"]])
        }
    }

    // MARK: Leaving the app, a call, or locking the iPhone

    @Test func leavingTheAppMakesACaptureAndOpeningItLaterShowsTheList() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(2, in: session)

            fixture.model.appLeftTheScreen()
            #expect(fixture.model.session == nil)
            await fixture.settle()

            #expect(try await fixture.captured() == [["1", "2"]])
            #expect(await fixture.camera.position == nil)
            fixture.model.appBecameActive()
            #expect(fixture.model.session == nil)
            #expect(!fixture.model.hasLostPicture)
        }
    }

    /// iOS may freeze the app right after it leaves the screen, so the time has to be asked for at once.
    @Test func leavingInTheMiddleOfAPictureKeepsTheAppAwakeUntilItsSaved() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.shutter.hold(1)
            session.takePicture()

            fixture.model.appLeftTheScreen()
            #expect(fixture.keepAlive.isHolding)
            await fixture.shutter.release(1)
            await fixture.settle()

            #expect(try await fixture.captured() == [["1"]])
        }
    }

    /// A long upload from the session before is still waited for, though iOS has ended the time for it.
    @Test func leavingAsksForTimeAgainOnceIOSHasEndedIt() async throws {
        try await SnapIdeaFixture.run { fixture in
            let (sending, finishSending) = AsyncStream<Void>.makeStream()
            let model = SnapIdeaModel(
                camera: fixture.camera,
                inbox: fixture.environment.mediaInbox,
                keepAlive: fixture.keepAlive,
                takeIn: { await fixture.environment.takeInMedia() },
                onSaved: {
                    for await _ in sending {}
                }
            )
            model.appBecameActive()
            let first = try await fixture.open(in: model)
            await fixture.take(1, in: first)
            await model.done()
            fixture.keepAlive.expire()

            let second = try await fixture.open(in: model)
            await fixture.shutter.hold(2)
            second.takePicture()
            model.appLeftTheScreen()
            #expect(fixture.keepAlive.isHolding)

            await fixture.shutter.release(2)
            finishSending.finish()
            await fixture.settle()
            #expect(try await fixture.environment.captureStore.all().count == 2)
        }
    }

    @Test func leavingRightAfterDoneStillMakesOneCapture() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.shutter.hold(1)
            session.takePicture()
            async let done: Void = fixture.model.done()
            await waitFor { session.isEnding }

            fixture.model.appLeftTheScreen()
            #expect(fixture.model.session == nil)
            await fixture.shutter.release(1)
            await done
            await fixture.settle()

            #expect(try await fixture.captured() == [["1"]])
        }
    }

    /// Nobody is there to see the camera say so, so the app does when it's back.
    @Test func aPictureLostWhileLeavingIsSaidLater() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(1, in: session)
            await fixture.shutter.hold(2)
            await fixture.shutter.fail(2)
            session.takePicture()

            fixture.model.appLeftTheScreen()
            await fixture.shutter.release(2)
            await fixture.settle()

            #expect(fixture.model.hasLostPicture)
            #expect(try await fixture.captured() == [["1"]])
            fixture.model.dismissLostPicture()
            #expect(!fixture.model.hasLostPicture)
        }
    }

    /// The inbox leaves the session alone while this process runs, so it has to be completed sooner or later.
    @Test func aSessionThatCantBeCompletedWhileLeavingIsTriedAgain() async throws {
        try await SnapIdeaFixture.run { fixture in
            let session = try await fixture.open()
            await fixture.take(1, in: session)
            fixture.disk.fail([.complete])
            fixture.model.appLeftTheScreen()
            await fixture.settle()
            #expect(try await fixture.captured().isEmpty)

            fixture.model.appBecameActive()
            await fixture.settle()
            #expect(try await fixture.captured().isEmpty)

            fixture.disk.fail([])
            fixture.model.appLeftTheScreen()
            fixture.model.appBecameActive()
            await fixture.settle()
            #expect(try await fixture.captured() == [["1"]])
        }
    }
}

/// Lets a model's own callback look at the model.
@MainActor
private final class ModelBox {
    weak var model: SnapIdeaModel?
}
