import Foundation

/// The iPhone's camera, for pictures and short clips. The app's is on AVFoundation, which neither Core's tests nor
/// the simulator can use.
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

    /// Starts recording a clip, with the microphone's sound or without. The stream says `started` once it records, and
    /// ends with `finished` once the clip is whole: after `stopRecording()`, or by itself at `CameraClip.maxDuration`,
    /// at `CameraClip.maxFileSize`, or when something takes the camera or the app leaves the screen. It always ends,
    /// with an error if no clip came of it, also if the camera stops meanwhile.
    func record(withSound: Bool) async -> AsyncThrowingStream<CameraRecording, any Error>

    /// Ends the clip under way, also one that hasn't started yet. Its stream then finishes as it says.
    func stopRecording() async

    /// The microphone's permission, for a clip's sound, without asking the user.
    func microphonePermission() async -> CameraPermission

    /// Asks the user for the microphone, if they haven't been asked yet, and returns the result.
    func requestMicrophonePermission() async -> CameraPermission

    /// Turns the camera off.
    func stop() async
}

/// How a clip is going.
public enum CameraRecording: Sendable, Equatable {
    /// It's recording now.
    case started
    case finished(CameraClip)
}

/// A clip as the camera recorded it: a movie in a temporary file, which whoever takes it moves or deletes. It has no
/// location, as the app never asks for one.
public struct CameraClip: Sendable, Equatable {
    /// The longest a clip records, in seconds. At 1080p HEVC that's well under 100 MB, so a clip never needs the
    /// minutes of compressing that a longer video does (`docs/decisions/190-record-clips-in-snap.md`).
    public static let maxDuration: TimeInterval = 60
    /// Where a clip stops if its bitrate is higher than expected: under the 100 MB that Buffer takes in one request
    /// (`docs/decisions/160-hundred-megabytes-per-video.md`), so it's never compressed either.
    public static let maxFileSize: Int64 = 95_000_000
    /// A shorter clip was a tap that the camera was too slow to tell from a hold, so it becomes a picture instead.
    public static let shortest: TimeInterval = 0.5

    public let url: URL
    /// In seconds.
    public let duration: TimeInterval

    public init(url: URL, duration: TimeInterval) {
        self.url = url
        self.duration = duration
    }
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
    /// No clip came of it, or one that can't be played.
    case noClip
}
