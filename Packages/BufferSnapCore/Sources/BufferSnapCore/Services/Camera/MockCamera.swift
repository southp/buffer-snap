import Foundation

/// A `Camera` with no camera, for tests, previews, and the simulator, which has none.
public actor MockCamera: Camera {
    /// Makes a clip from its number, the side it was recorded on, and how many seconds it recorded.
    public typealias MakeClip =
        @Sendable (_ number: Int, _ position: CameraPosition, _ seconds: TimeInterval) async throws -> CameraClip

    public private(set) var requestCount = 0
    /// The side it was started on or turned to, or `nil` while it's off.
    public private(set) var position: CameraPosition?
    /// The flash for each picture taken, in order.
    public private(set) var flashes: [CameraFlash] = []
    /// For each clip started, in order, whether it was with sound.
    public private(set) var clipsWithSound: [Bool] = []
    public private(set) var microphoneRequestCount = 0

    private var currentPermission: CameraPermission
    private let answer: CameraPermission
    private let statusOnceStarted: CameraStatus
    private let picture: @Sendable (_ number: Int, _ position: CameraPosition) async throws -> CameraPicture
    private var continuation: AsyncStream<CameraStatus>.Continuation?
    private var currentMicrophone: CameraPermission
    private let microphoneAnswer: CameraPermission
    private let clipLimit: Duration
    private let clip: MakeClip
    private var recording: Recording?

    private struct Recording {
        let continuation: AsyncThrowingStream<CameraRecording, any Error>.Continuation
        let startedAt: ContinuousClock.Instant
        let limit: Task<Void, Never>
    }

    /// - Parameters:
    ///   - permission: What `permission()` reports.
    ///   - answer: What the user answers when asked, which then becomes the permission.
    ///   - statusOnceStarted: What it reports as soon as it's on.
    ///   - microphone: What `microphonePermission()` reports.
    ///   - microphoneAnswer: What the user answers when asked for the microphone.
    ///   - clipLimit: When a clip stops by itself, as the iPhone's does at `CameraClip.maxDuration`.
    ///   - picture: Takes each picture, numbered from 1. It can take its time, or throw.
    ///   - clip: Makes each clip once it's stopped, numbered from 1, from how many seconds it recorded. It can throw.
    public init(
        permission: CameraPermission = .granted,
        answer: CameraPermission = .granted,
        statusOnceStarted: CameraStatus = .ready(hasFlash: true),
        microphone: CameraPermission = .granted,
        microphoneAnswer: CameraPermission = .granted,
        clipLimit: Duration = .seconds(CameraClip.maxDuration),
        picture: @escaping @Sendable (_ number: Int, _ position: CameraPosition) async throws -> CameraPicture =
            MockCamera.picture,
        clip: @escaping MakeClip = MockCamera.clip
    ) {
        currentPermission = permission
        self.answer = answer
        self.statusOnceStarted = statusOnceStarted
        currentMicrophone = microphone
        self.microphoneAnswer = microphoneAnswer
        self.clipLimit = clipLimit
        self.clip = clip
        self.picture = picture
    }

    /// Not a movie any app could play, only a file to tell them apart by, in the temporary folder.
    public static func clip(_ number: Int, _ position: CameraPosition, _ seconds: TimeInterval) throws -> CameraClip {
        let url = FileManager.default.temporaryDirectory.appending(path: "Clip-\(UUID().uuidString).mov")
        try Data("clip \(number)".utf8).write(to: url)
        return CameraClip(url: url, duration: seconds)
    }

    /// Whether a clip is being recorded.
    public var isRecording: Bool {
        recording != nil
    }

    /// Not a picture any app could draw, only something to tell them apart by.
    public static func picture(_ number: Int, _ position: CameraPosition) -> CameraPicture {
        CameraPicture(data: Data("picture \(number)".utf8), fileExtension: "jpg")
    }

    /// Reports `status`, as when something else takes the camera.
    public func report(_ status: CameraStatus) {
        continuation?.yield(status)
    }

    public func permission() -> CameraPermission {
        currentPermission
    }

    public func requestPermission() -> CameraPermission {
        requestCount += 1
        currentPermission = answer
        return currentPermission
    }

    public func start(_ position: CameraPosition) -> AsyncStream<CameraStatus> {
        let (stream, continuation) = AsyncStream<CameraStatus>.makeStream()
        self.continuation?.finish()
        self.continuation = continuation
        self.position = position
        continuation.yield(statusOnceStarted)
        return stream
    }

    public func turn(to position: CameraPosition) {
        self.position = position
        // Only the back has one, as on an iPhone whose screen can't stand in for it.
        continuation?.yield(.ready(hasFlash: position == .back))
    }

    public func takePicture(flash: CameraFlash) async throws -> CameraPicture {
        guard let position else {
            throw CameraError.noPicture
        }
        flashes.append(flash)
        return try await picture(flashes.count, position)
    }

    public func record(withSound: Bool) -> AsyncThrowingStream<CameraRecording, any Error> {
        let (stream, continuation) = AsyncThrowingStream<CameraRecording, any Error>.makeStream()
        guard position != nil, recording == nil else {
            continuation.finish(throwing: CameraError.noClip)
            return stream
        }
        clipsWithSound.append(withSound)
        let limit = Task { [clipLimit] in
            do {
                try await Task.sleep(for: clipLimit)
            } catch {
                return
            }
            self.endRecording()
        }
        recording = Recording(continuation: continuation, startedAt: .now, limit: limit)
        continuation.yield(.started)
        return stream
    }

    public func stopRecording() {
        endRecording()
    }

    /// Ends the clip under way as if by itself, as at its limit, or when a call comes in.
    public func endRecording() {
        guard let recording else {
            return
        }
        self.recording = nil
        recording.limit.cancel()
        let recorded = (ContinuousClock.now - recording.startedAt).components
        let seconds = Double(recorded.seconds) + Double(recorded.attoseconds) / 1e18
        let number = clipsWithSound.count
        let position = position ?? .back
        Task { [clip] in
            do {
                recording.continuation.yield(.finished(try await clip(number, position, seconds)))
                recording.continuation.finish()
            } catch {
                recording.continuation.finish(throwing: error)
            }
        }
    }

    public func microphonePermission() -> CameraPermission {
        currentMicrophone
    }

    public func requestMicrophonePermission() -> CameraPermission {
        microphoneRequestCount += 1
        currentMicrophone = microphoneAnswer
        return currentMicrophone
    }

    public func stop() {
        endRecording()
        position = nil
        continuation?.finish()
        continuation = nil
    }
}
