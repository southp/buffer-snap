import Foundation
import Observation

/// Whether the app shows the camera, for Snap an Idea: opened by a press of the control, and closed by Done or by
/// leaving the app, so opening BufSnap again later shows the list.
///
/// There's one of these, in the app's process. It owns the session on screen, and sees each one through to its end:
/// waits for the last picture, hands the pictures over to the app, and sends them on their way.
@Observable
@MainActor
public final class SnapIdeaModel {
    /// The session on screen, or `nil` while the app shows the list.
    public private(set) var session: SnapIdeaSession?
    /// The last picture of a session that ended by leaving the app couldn't be saved, and nobody was there to be told.
    public private(set) var hasLostPicture = false

    private let camera: any Camera
    private let inbox: any MediaInbox
    private let keepAlive: any KeepAlive
    private let now: @Sendable () -> Date
    private let takeIn: @MainActor () async -> Void
    private let onSaved: @MainActor () async -> Void
    private let holdToRecord: Duration

    private var isOnScreen = false
    private var lastClosing: Task<Void, Never>?
    /// Off screen with every picture saved, but not marked complete, such as on a full iPhone. The inbox leaves those
    /// alone for as long as this process runs, so they have to be tried again.
    private var unfinished: [(session: SnapIdeaSession, endedAt: Date)] = []
    /// Sessions being closed and sends under way: each is a reason for the process to stay awake.
    private var keepAliveHolds = 0

    /// - Parameters:
    ///   - inbox: The app's one inbox. It leaves a session alone for as long as the app that started it runs.
    ///   - takeIn: Makes a capture of what a session left in the inbox. The list shows only once it returns, as it
    ///     would look empty before that.
    ///   - onSaved: Runs after that, which is when the capture can start on its way to Buffer. The process is kept
    ///     awake until it returns.
    ///   - holdToRecord: How long the shutter is held before it records a clip.
    public init(
        camera: any Camera,
        inbox: any MediaInbox,
        keepAlive: any KeepAlive,
        now: @escaping @Sendable () -> Date = { .now },
        holdToRecord: Duration = SnapIdeaSession.holdToRecord,
        takeIn: @escaping @MainActor () async -> Void,
        onSaved: @escaping @MainActor () async -> Void = {}
    ) {
        self.camera = camera
        self.inbox = inbox
        self.keepAlive = keepAlive
        self.now = now
        self.takeIn = takeIn
        self.onSaved = onSaved
        self.holdToRecord = holdToRecord
    }

    /// A press of Snap an Idea: shows the camera. During a session it changes nothing, so the pictures stay together.
    public func open() {
        if let session, !session.isEnding {
            return
        }
        let previous = lastClosing
        session = SnapIdeaSession(camera: camera, inbox: inbox, now: now, holdToRecord: holdToRecord) {
            await previous?.value
        }
    }

    /// Ends the session and shows the list, once every picture is saved. If one can't be, the camera stays, and the
    /// session says why.
    public func done() async {
        guard let session, !session.isEnding else {
            return
        }
        await close(session, endedAt: now()).value
    }

    /// The app came to the foreground.
    public func appBecameActive() {
        isOnScreen = true
        guard completeUnfinished() else {
            return
        }
        hold()
        Task {
            await takeIn()
            sendOnItsWay()
            release()
        }
    }

    /// Hands over what earlier sessions still have, for before a sign-in. That holds everything that's waiting, as it
    /// may be another account. Handed over later, these pictures would go to that account by themselves.
    public func finishEarlierSessions() async {
        await lastClosing?.value
        if completeUnfinished() {
            await takeIn()
        }
    }

    /// The app went to the background, also because the iPhone was locked or a call was answered: ends the session, as
    /// the camera can't go on there, and nobody knows when or whether the app comes back.
    ///
    /// Not for an app that merely starts there, which is how a press of the control can launch it.
    public func appLeftTheScreen() {
        guard isOnScreen else {
            return
        }
        isOnScreen = false
        guard let leaving = session else {
            return
        }
        session = nil
        // After Done it's being closed already.
        if !leaving.isEnding {
            close(leaving, endedAt: now())
        }
    }

    public func dismissLostPicture() {
        hasLostPicture = false
    }

    @discardableResult
    private func close(_ closing: SnapIdeaSession, endedAt: Date) -> Task<Void, Never> {
        // Now, not in the task: an app that leaves the screen may be frozen before that runs.
        hold()
        closing.stopTaking()
        let previous = lastClosing
        let task = Task {
            await previous?.value
            if await finish(closing, endedAt: endedAt) {
                sendOnItsWay()
            }
            release()
        }
        lastClosing = task
        return task
    }

    /// Returns whether there's a new capture.
    private func finish(_ closing: SnapIdeaSession, endedAt: Date) async -> Bool {
        let isEverythingSaved = await closing.settle()
        // Checked each time after waiting: they may have left, or pressed Snap an Idea again, after Done.
        if !isEverythingSaved {
            guard session !== closing else {
                closing.resume()
                return false
            }
            hasLostPicture = true
        }
        let hasPictures: Bool
        do {
            hasPictures = try closing.complete(at: endedAt)
        } catch {
            guard session !== closing else {
                closing.resume(saying: .notFinished)
                return false
            }
            unfinished.append((closing, endedAt))
            hasPictures = false
        }
        if hasPictures {
            await takeIn()
        }
        if session === closing {
            session = nil
        }
        await camera.stop()
        return hasPictures
    }

    /// Returns whether there are pictures to take in now.
    private func completeUnfinished() -> Bool {
        let waiting = unfinished
        unfinished = []
        var hasPictures = false
        for (session, endedAt) in waiting {
            do {
                hasPictures = try session.complete(at: endedAt) || hasPictures
            } catch {
                unfinished.append((session, endedAt))
            }
        }
        return hasPictures
    }

    /// Nobody waits for this, as it can take as long as the network does.
    private func sendOnItsWay() {
        hold()
        Task {
            await onSaved()
            release()
        }
    }

    private func hold() {
        // Each time, as a long upload can still hold on to time that iOS has ended since.
        keepAlive.begin()
        keepAliveHolds += 1
    }

    private func release() {
        keepAliveHolds -= 1
        if keepAliveHolds == 0 {
            keepAlive.end()
        }
    }
}
