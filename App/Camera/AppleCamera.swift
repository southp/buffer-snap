@preconcurrency import AVFoundation
import BufferSnapCore
import OSLog
import Synchronization

/// The iPhone's camera, on AVFoundation. It lives in the app rather than Core because most of this doesn't exist on
/// macOS, where Core's tests run, and the simulator has no camera to try it with: `MockCamera` stands in there.
///
/// It never asks for a location, so none of its pictures or clips has one. A clip is a movie from the same session that
/// takes pictures, with the microphone added only while it records (`docs/decisions/190-record-clips-in-snap.md`).
actor AppleCamera: Camera {
    /// What the viewfinder shows. Only the viewfinder uses this from outside.
    nonisolated let session = AVCaptureSession()

    /// How long a picture may take. AVFoundation always answers sooner, unless the camera system itself crashed.
    private static let longestPicture = Duration.seconds(10)

    /// `startRunning()` blocks for as long as the camera takes to turn on, so this has a thread of its own.
    private let queue = DispatchSerialQueue(label: "me.southp.buffersnap.camera", qos: .userInitiated)
    private let output = AVCapturePhotoOutput()
    private let logger = Logger()
    private var input: AVCaptureDeviceInput?
    private let clips: ClipRecorder
    /// Knows which way up the iPhone is held, as the app itself is always upright.
    private var rotation: AVCaptureDevice.RotationCoordinator?
    private var statuses: AsyncStream<CameraStatus>.Continuation?
    private var observers: [any NSObjectProtocol] = []

    init() {
        clips = ClipRecorder(session: session)
    }

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        queue.asUnownedSerialExecutor()
    }

    func permission() -> CameraPermission {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined:
            .undetermined
        case .authorized:
            .granted
        case .denied:
            .denied
        case .restricted:
            .restricted
        @unknown default:
            .restricted
        }
    }

    func requestPermission() async -> CameraPermission {
        _ = await AVCaptureDevice.requestAccess(for: .video)
        return permission()
    }

    func start(_ position: CameraPosition) -> AsyncStream<CameraStatus> {
        let (stream, continuation) = AsyncStream<CameraStatus>.makeStream()
        statuses?.finish()
        statuses = continuation
        observe()
        if configure(position) {
            // Off screen this does nothing yet, and iOS starts it once the app is on screen.
            session.startRunning()
            reportStatus()
        } else {
            continuation.yield(.unavailable)
        }
        return stream
    }

    func turn(to position: CameraPosition) {
        if configure(position) {
            reportStatus()
        } else {
            statuses?.yield(.unavailable)
        }
    }

    func takePicture(flash: CameraFlash) async throws -> CameraPicture {
        // Without these, `capturePhoto` raises an exception, which would take the whole app down.
        guard session.isRunning, let connection = output.connection(with: .video), connection.isActive,
            connection.isEnabled
        else {
            throw CameraError.noPicture
        }
        let angle = rotation?.videoRotationAngleForHorizonLevelCapture
        if let angle, connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
        let settings = photoSettings(flash: flash)
        let capture = PhotoCapture(fileExtension: settings.processedFileType == .heic ? "heic" : "jpg")
        // The output keeps `capture` until it's done.
        output.capturePhoto(with: settings, delegate: capture)
        let timeout = Task {
            try await Task.sleep(for: Self.longestPicture)
            capture.giveUp()
        }
        defer {
            timeout.cancel()
        }
        return try await capture.picture()
    }

    func record(withSound: Bool) -> AsyncThrowingStream<CameraRecording, any Error> {
        clips.record(withSound: withSound, angle: rotation?.videoRotationAngleForHorizonLevelCapture) { [weak self] in
            Task { [weak self] in
                await self?.clipEnded()
            }
        }
    }

    func stopRecording() {
        clips.stop()
    }

    func microphonePermission() -> CameraPermission {
        switch AVAudioApplication.shared.recordPermission {
        case .undetermined:
            .undetermined
        case .granted:
            .granted
        case .denied:
            .denied
        @unknown default:
            .denied
        }
    }

    func requestMicrophonePermission() async -> CameraPermission {
        _ = await AVAudioApplication.requestRecordPermission()
        return microphonePermission()
    }

    func stop() {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
        observers = []
        statuses?.finish()
        statuses = nil
        if session.isRunning || session.isInterrupted {
            session.stopRunning()
        }
    }

    // MARK: Setting up

    /// Points the session at the camera on that side. Returns false if there's none it can use.
    private func configure(_ position: CameraPosition) -> Bool {
        let side: AVCaptureDevice.Position = position == .back ? .back : .front
        if input?.device.position == side {
            return true
        }
        guard let device = Self.device(on: side) else {
            return false
        }
        do {
            let newInput = try AVCaptureDeviceInput(device: device)
            session.beginConfiguration()
            defer {
                session.commitConfiguration()
            }
            session.sessionPreset = .photo
            if let input {
                session.removeInput(input)
                self.input = nil
            }
            guard session.canAddInput(newInput) else {
                return false
            }
            session.addInput(newInput)
            input = newInput
            if !session.outputs.contains(output) {
                guard session.canAddOutput(output) else {
                    return false
                }
                session.addOutput(output)
            }
            clips.addOutput()
        } catch {
            logger.error("Can't use the camera: \(error, privacy: .public)")
            return false
        }
        rotation = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: nil)
        zoomToWide(device)
        return true
    }

    private func clipEnded() {
        clips.ended()
    }

    /// On the back, the one that combines the most lenses, which changes to the ultra wide one by itself for something
    /// close, so close-ups are in focus.
    private static func device(on side: AVCaptureDevice.Position) -> AVCaptureDevice? {
        let types: [AVCaptureDevice.DeviceType] =
            side == .back
            ? [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera]
            : [.builtInTrueDepthCamera, .builtInWideAngleCamera]
        // They come in the order of `types`.
        return AVCaptureDevice.DiscoverySession(deviceTypes: types, mediaType: .video, position: side).devices.first
    }

    /// A combined camera that has an ultra wide lens starts on that one. This starts where the Camera app does, at 1×.
    private func zoomToWide(_ device: AVCaptureDevice) {
        guard device.constituentDevices.first?.deviceType == .builtInUltraWideCamera,
            let wide = device.virtualDeviceSwitchOverVideoZoomFactors.first
        else {
            return
        }
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = CGFloat(wide.doubleValue)
            device.unlockForConfiguration()
        } catch {
            // Still usable, only wider.
            logger.error("Can't zoom the camera: \(error, privacy: .public)")
        }
    }

    /// HEIC, at half the size of a JPEG, on every iPhone that can make one.
    private func photoSettings(flash: CameraFlash) -> AVCapturePhotoSettings {
        let settings =
            output.availablePhotoCodecTypes.contains(.hevc)
            ? AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            : AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
        let mode: AVCaptureDevice.FlashMode =
            switch flash {
            case .auto:
                .auto
            case .always:
                .on
            case .never:
                .off
            }
        // Asking for one the camera doesn't have raises an exception.
        settings.flashMode = output.supportedFlashModes.contains(mode) ? mode : .off
        return settings
    }

    // MARK: How it's doing

    /// Every one of these reads the session's state anew, so the order they arrive in doesn't matter.
    private func observe() {
        guard observers.isEmpty else {
            return
        }
        let names = [
            AVCaptureSession.didStartRunningNotification, AVCaptureSession.wasInterruptedNotification,
            AVCaptureSession.interruptionEndedNotification,
        ]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: session, queue: nil) { [weak self] _ in
                Task { [weak self] in
                    await self?.reportStatus()
                }
            }
        }
        observers.append(
            NotificationCenter.default.addObserver(
                forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil
            ) { [weak self] _ in
                Task { [weak self] in
                    await self?.restart()
                }
            })
    }

    /// The camera system can crash and come back, which stops the session.
    private func restart() {
        guard statuses != nil else {
            return
        }
        if !session.isRunning {
            session.startRunning()
        }
        reportStatus()
    }

    private func reportStatus() {
        guard let statuses else {
            return
        }
        if session.isInterrupted {
            statuses.yield(.interrupted)
        } else if session.isRunning {
            statuses.yield(.ready(hasFlash: output.supportedFlashModes.contains(.on)))
        } else {
            statuses.yield(.unavailable)
        }
    }
}

/// One picture being taken. AVFoundation answers on a queue of its own, possibly before anyone waits for it.
private final class PhotoCapture: NSObject, AVCapturePhotoCaptureDelegate, Sendable {
    private struct State {
        var data: Data?
        var result: Result<CameraPicture, any Error>?
        var waiting: CheckedContinuation<CameraPicture, any Error>?
    }

    private let fileExtension: String
    private let state = Mutex(State())

    init(fileExtension: String) {
        self.fileExtension = fileExtension
    }

    func picture() async throws -> CameraPicture {
        try await withCheckedThrowingContinuation { continuation in
            let result = state.withLock { state in
                if state.result == nil {
                    state.waiting = continuation
                }
                return state.result
            }
            if let result {
                continuation.resume(with: result)
            }
        }
    }

    func giveUp() {
        finish()
    }

    func photoOutput(
        _ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: (any Error)?
    ) {
        guard error == nil else {
            return
        }
        let data = photo.fileDataRepresentation()
        state.withLock { $0.data = data }
    }

    /// The last call for a picture, also when it failed.
    func photoOutput(
        _ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings,
        error: (any Error)?
    ) {
        finish()
    }

    /// With the picture if it's there, and only the first time.
    private func finish() {
        let (result, waiting) = state.withLock { state -> (Result<CameraPicture, any Error>?, _) in
            guard state.result == nil else {
                return (nil, nil as CheckedContinuation<CameraPicture, any Error>?)
            }
            let result: Result<CameraPicture, any Error> =
                state.data.map { .success(CameraPicture(data: $0, fileExtension: fileExtension)) }
                ?? .failure(CameraError.noPicture)
            let waiting = state.waiting
            state.result = result
            state.waiting = nil
            return (result, waiting)
        }
        if let result {
            waiting?.resume(with: result)
        }
    }
}
