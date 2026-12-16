import Foundation

/// A `Camera` with no camera, for tests, previews, and the simulator, which has none.
public actor MockCamera: Camera {
    public private(set) var requestCount = 0
    /// The side it was started on or turned to, or `nil` while it's off.
    public private(set) var position: CameraPosition?
    /// The flash for each picture taken, in order.
    public private(set) var flashes: [CameraFlash] = []

    private var currentPermission: CameraPermission
    private let answer: CameraPermission
    private let statusOnceStarted: CameraStatus
    private let picture: @Sendable (_ number: Int, _ position: CameraPosition) async throws -> CameraPicture
    private var continuation: AsyncStream<CameraStatus>.Continuation?

    /// - Parameters:
    ///   - permission: What `permission()` reports.
    ///   - answer: What the user answers when asked, which then becomes the permission.
    ///   - statusOnceStarted: What it reports as soon as it's on.
    ///   - picture: Takes each picture, numbered from 1. It can take its time, or throw.
    public init(
        permission: CameraPermission = .granted,
        answer: CameraPermission = .granted,
        statusOnceStarted: CameraStatus = .ready(hasFlash: true),
        picture: @escaping @Sendable (_ number: Int, _ position: CameraPosition) async throws -> CameraPicture =
            MockCamera.picture
    ) {
        currentPermission = permission
        self.answer = answer
        self.statusOnceStarted = statusOnceStarted
        self.picture = picture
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

    public func stop() {
        position = nil
        continuation?.finish()
        continuation = nil
    }
}
