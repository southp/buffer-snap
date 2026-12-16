import Foundation
import OSLog
import Observation

/// One camera session: the pictures taken between a press of Snap an Idea and Done, or leaving the app. They become one
/// capture.
///
/// Each picture goes into the inbox as soon as it's taken, so from then on nothing that happens to the app can lose it
/// (`docs/decisions/165-camera-session.md`). `SnapIdeaModel` starts and ends these.
@Observable
@MainActor
public final class SnapIdeaSession: Identifiable {
    /// One picture in the strip.
    public struct Shot: Identifiable, Sendable, Equatable {
        public let id: Int
        public let state: ShotState

        public init(id: Int, state: ShotState) {
            self.id = id
            self.state = state
        }
    }

    public enum ShotState: Sendable, Equatable {
        /// Being taken or written. If the app is killed now, it's lost, so it must not look saved.
        case saving
        /// Whole in the inbox, with a small picture to show, unless none could be made.
        case saved(thumbnail: Data?)
    }

    /// What went wrong last, until the next picture is taken or removed.
    public enum Notice: Sendable, Equatable {
        /// The camera gave no picture.
        case notTaken
        /// The picture couldn't be written, most likely because the iPhone is full.
        case notSaved
        case notRemoved
        /// Every picture is saved, but the session couldn't be marked complete.
        case notFinished
    }

    /// How many pictures one session takes: what fits in one idea.
    public static let maxShots = CaptureBatch.maxAttachments

    /// `nil` until it's been read.
    public private(set) var permission: CameraPermission?
    public private(set) var status = CameraStatus.starting
    public private(set) var position = CameraPosition.back
    public private(set) var flash = CameraFlash.auto
    /// In the order they were taken. One that couldn't be saved leaves, and `notice` says so.
    public private(set) var shots: [Shot] = []
    public private(set) var notice: Notice?
    /// Waiting for the last pictures to be saved, after Done. Nothing else can be done meanwhile.
    public private(set) var isEnding = false

    private let camera: any Camera
    private let inbox: any MediaInbox
    private let now: @Sendable () -> Date
    private let waitForCamera: @MainActor () async -> Void

    private var starting: Task<AsyncStream<CameraStatus>, Never>?
    /// Saves and removals, one after the other, so the files are in the order the pictures were taken.
    private var lastStep: Task<Void, Never>?
    /// There's none before the first picture, so a session without any leaves nothing behind.
    private var writer: (any MediaInboxWriter)?
    private var files: [Shot.ID: InboxFile] = [:]
    private var lastID = 0
    private var hasLostShot = false

    /// `waitForCamera` returns once the session before this one is done with the camera.
    init(
        camera: any Camera,
        inbox: any MediaInbox,
        now: @escaping @Sendable () -> Date,
        waitForCamera: @escaping @MainActor () async -> Void
    ) {
        self.camera = camera
        self.inbox = inbox
        self.now = now
        self.waitForCamera = waitForCamera
    }

    /// There's no room for another picture. Removing one makes some.
    public var isFull: Bool {
        shots.count >= Self.maxShots
    }

    public var canTakePicture: Bool {
        isReady && !isFull
    }

    public var canTurnCamera: Bool {
        isReady
    }

    private var isReady: Bool {
        guard case .ready = status else {
            return false
        }
        return permission == .granted && !isEnding
    }

    /// Asks for the camera if nobody has been asked yet, turns it on, and follows how it's doing until the session ends
    /// or the caller is cancelled. For when the camera screen appears, as iOS only lets the app ask on screen.
    public func run() async {
        guard starting == nil else {
            return
        }
        await waitForCamera()
        var permission = await camera.permission()
        if permission == .undetermined {
            permission = await camera.requestPermission()
        }
        self.permission = permission
        // They may have left while the question was up.
        guard permission == .granted, !isEnding, starting == nil else {
            return
        }
        let starting = Task { [camera, position] in
            await camera.start(position)
        }
        self.starting = starting
        for await status in await starting.value {
            self.status = status
        }
    }

    public func takePicture() {
        guard canTakePicture else {
            return
        }
        notice = nil
        lastID += 1
        let id = lastID
        shots.append(Shot(id: id, state: .saving))
        let picture = Task { [camera, flash] in
            try await camera.takePicture(flash: flash)
        }
        enqueue {
            await self.save(picture, as: id)
        }
    }

    /// Deletes a saved picture for good. One that's still being saved stays.
    public func remove(_ id: Shot.ID) {
        guard !isEnding else {
            return
        }
        enqueue {
            await self.removeFile(of: id)
        }
    }

    public func changeFlash() {
        flash = flash.next
    }

    /// Turns to the camera on the other side, once the pictures under way are saved: changing over would cut them off.
    public func turnCamera() {
        guard canTurnCamera else {
            return
        }
        position = position.other
        status = .starting
        enqueue { [camera, position] in
            await camera.turn(to: position)
        }
    }

    // MARK: Ending, for `SnapIdeaModel`

    /// Takes no more pictures.
    func stopTaking() {
        isEnding = true
        hasLostShot = false
    }

    /// Waits until the pictures under way are saved. Returns false if any of them wasn't.
    func settle() async -> Bool {
        // So that turning the camera off afterwards can't come before turning it on.
        _ = await starting?.value
        await lastStep?.value
        return !hasLostShot
    }

    /// Hands the pictures over to the app, as taken at `date`, and returns whether there are any. If it throws, they're
    /// still safe, and it can be called again.
    func complete(at date: Date) throws -> Bool {
        guard let writer else {
            return false
        }
        do {
            try writer.complete(at: date)
        } catch {
            log(error, "Can't complete a camera session")
            throw error
        }
        return !shots.isEmpty
    }

    /// Goes on after all, as ending didn't work out, and the person is still here to be told.
    func resume(saying notice: Notice? = nil) {
        isEnding = false
        if let notice {
            self.notice = notice
        }
    }

    // MARK: The inbox

    private func enqueue(_ step: @escaping @MainActor () async -> Void) {
        let previous = lastStep
        lastStep = Task {
            await previous?.value
            await step()
        }
    }

    private func save(_ picture: Task<CameraPicture, any Error>, as id: Shot.ID) async {
        let taken: CameraPicture
        do {
            taken = try await picture.value
        } catch {
            log(error, "The camera gave no picture")
            lose(id, saying: .notTaken)
            return
        }
        do {
            let file = try await Self.add(taken, to: try await startedWriter())
            files[id] = file
            // Made from the file, so it can't show a picture that isn't there.
            let thumbnail = await MediaThumbnail.data(for: file.url, kind: .picture)
            if let index = shots.firstIndex(where: { $0.id == id }) {
                shots[index] = Shot(id: id, state: .saved(thumbnail: thumbnail))
            }
        } catch {
            log(error, "Can't save a picture")
            lose(id, saying: .notSaved)
        }
    }

    private func lose(_ id: Shot.ID, saying notice: Notice) {
        shots.removeAll { $0.id == id }
        hasLostShot = true
        self.notice = notice
    }

    private func removeFile(of id: Shot.ID) async {
        guard let file = files[id], let writer else {
            return
        }
        do {
            try await Self.remove(file, from: writer)
            files[id] = nil
            shots.removeAll { $0.id == id }
            notice = nil
        } catch {
            log(error, "Can't remove a picture")
            notice = .notRemoved
        }
    }

    private func startedWriter() async throws -> any MediaInboxWriter {
        if let writer {
            return writer
        }
        let writer = try await inbox.start(from: .camera, at: now())
        self.writer = writer
        return writer
    }

    /// Off the main actor, as these wait for the disk.
    private nonisolated static func add(
        _ picture: CameraPicture, to writer: any MediaInboxWriter
    ) async throws -> InboxFile {
        try writer.add(picture.data, fileExtension: picture.fileExtension)
    }

    private nonisolated static func remove(_ file: InboxFile, from writer: any MediaInboxWriter) async throws {
        try writer.remove(file)
    }

    private func log(_ error: any Error, _ what: String) {
        Logger.media.error("\(what, privacy: .public): \(String(describing: type(of: error)), privacy: .public)")
    }
}
