import Foundation

/// The iPhone's camera, for pictures only. The app's is on AVFoundation, which neither Core's tests nor the
/// simulator can use.
///
/// There's one of these, and one session at a time uses it: `start(_:)` again only after `stop()`.
public protocol Camera: Sendable {
    /// The current permission, without asking the user.
    func permission() async -> CameraPermission

    /// Asks the user, if they haven't been asked yet, and returns the result.
    func requestPermission() async -> CameraPermission

    /// Turns the camera on. The stream says how it's doing, each time that changes, and ends after `stop()`.
    func start(_ position: CameraPosition) async -> AsyncStream<CameraStatus>

    /// Changes to the camera on the other side while it's on.
    func turn(to position: CameraPosition) async

    /// Takes a picture, and returns once it's whole. It always returns or throws, also if the camera stops meanwhile.
    func takePicture(flash: CameraFlash) async throws -> CameraPicture

    /// Turns the camera off.
    func stop() async
}

/// Whether the app may use the camera.
public enum CameraPermission: Sendable, Equatable {
    /// The user hasn't been asked yet.
    case undetermined
    case granted
    case denied
    /// The device doesn't allow it, for example through Screen Time, so the user can't turn it on here.
    case restricted
}

public enum CameraPosition: Sendable, Equatable {
    case back
    case front

    public var other: CameraPosition {
        self == .back ? .front : .back
    }
}

public enum CameraFlash: Sendable, Equatable, CaseIterable {
    /// The iPhone decides, by the light.
    case auto
    case always
    case never

    /// What the next tap on the flash button changes it to.
    public var next: CameraFlash {
        switch self {
        case .auto:
            .always
        case .always:
            .never
        case .never:
            .auto
        }
    }
}

public enum CameraStatus: Sendable, Equatable {
    /// Turning on, or turning to the other side.
    case starting
    case ready(hasFlash: Bool)
    /// Something else has the camera, such as a video call. It comes back by itself.
    case interrupted
    /// There's no camera, or it failed.
    case unavailable
}

/// A picture as the camera encoded it. It has no location, as the app never asks for one.
public struct CameraPicture: Sendable, Equatable {
    public let data: Data
    /// What kind of file `data` is, such as `heic`.
    public let fileExtension: String

    public init(data: Data, fileExtension: String) {
        self.data = data
        self.fileExtension = fileExtension
    }
}

public enum CameraError: Error, Sendable, Equatable {
    /// No picture came of it, such as when the camera stopped halfway.
    case noPicture
}
