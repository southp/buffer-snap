@preconcurrency import AVFoundation
import BufferSnapCore
import OSLog

/// Records the clips of `AppleCamera`, in the session that takes its pictures: a movie output that stays there, and the
/// microphone, added only while a clip with sound records, so it's off for pictures
/// (`docs/decisions/190-record-clips-in-snap.md`). `AppleCamera` owns it and only uses it on its own queue.
final class ClipRecorder {
    private let session: AVCaptureSession
    private let movieOutput = AVCaptureMovieFileOutput()
    private let logger = Logger()
    private var audioInput: AVCaptureDeviceInput?
    private var clip: ClipRecording?

    init(session: AVCaptureSession) {
        self.session = session
    }

    /// Adds the movie output, within the session's configuration. Without it, pictures still work, and a hold says the
    /// clip wasn't recorded.
    func addOutput() {
        guard !session.outputs.contains(movieOutput), session.canAddOutput(movieOutput) else {
            return
        }
        // Its own audio session would end a dictation that's running: the app's is shared (`AppAudioSession`).
        session.automaticallyConfiguresApplicationAudioSession = false
        session.addOutput(movieOutput)
        // It stops by itself at either, and the clip is whole. The fragments it writes every 10 seconds by default keep
        // a clip that's cut off readable up to the last one.
        movieOutput.maxRecordedDuration = CMTime(seconds: CameraClip.maxDuration, preferredTimescale: 600)
        movieOutput.maxRecordedFileSize = CameraClip.maxFileSize
    }

    /// Starts a clip turned by `angle`, as the iPhone is held. `onEnd` runs once its stream has finished, and then
    /// `ended()` has to.
    func record(
        withSound: Bool, angle: CGFloat?, onEnd: @escaping @Sendable () -> Void
    ) -> AsyncThrowingStream<CameraRecording, any Error> {
        let (stream, continuation) = AsyncThrowingStream<CameraRecording, any Error>.makeStream()
        // Without these, `startRecording` raises an exception, which would take the whole app down.
        guard clip == nil, session.isRunning, session.outputs.contains(movieOutput), !movieOutput.isRecording,
            let connection = movieOutput.connection(with: .video), connection.isActive, connection.isEnabled
        else {
            continuation.finish(throwing: CameraError.noClip)
            return stream
        }
        if withSound {
            addMicrophone()
        }
        if let angle, connection.isVideoRotationAngleSupported(angle) {
            connection.videoRotationAngle = angle
        }
        // HEVC: half the size of H.264, so the limit of 100 MB is far off.
        if movieOutput.availableVideoCodecTypes.contains(.hevc) {
            movieOutput.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.hevc], for: connection)
        }
        let url = FileManager.default.temporaryDirectory.appending(path: "Clip-\(UUID().uuidString).mov")
        let recording = ClipRecording(continuation: continuation, onEnd: onEnd)
        clip = recording
        // The output keeps `recording` until it's done.
        movieOutput.startRecording(to: url, recordingDelegate: recording)
        return stream
    }

    func stop() {
        guard clip != nil else {
            return
        }
        movieOutput.stopRecording()
    }

    /// The clip's file is whole, or there's none: the microphone goes off again.
    func ended() {
        clip = nil
        guard let audioInput else {
            return
        }
        session.beginConfiguration()
        session.removeInput(audioInput)
        session.commitConfiguration()
        self.audioInput = nil
        AppAudioSession.end(logger: logger)
    }

    /// Adds the microphone for one clip. Without it, the clip has no sound.
    private func addMicrophone() {
        guard audioInput == nil, AVAudioApplication.shared.recordPermission == .granted,
            let device = AVCaptureDevice.default(for: .audio)
        else {
            return
        }
        do {
            try AppAudioSession.begin()
        } catch {
            logger.error("Can't record sound: \(error, privacy: .public)")
            return
        }
        do {
            let input = try AVCaptureDeviceInput(device: device)
            session.beginConfiguration()
            defer {
                session.commitConfiguration()
            }
            guard session.canAddInput(input) else {
                AppAudioSession.end(logger: logger)
                return
            }
            session.addInput(input)
            audioInput = input
        } catch {
            logger.error("Can't use the microphone: \(error, privacy: .public)")
            AppAudioSession.end(logger: logger)
        }
    }
}

/// One clip being recorded. AVFoundation answers on a queue of its own.
private final class ClipRecording: NSObject, AVCaptureFileOutputRecordingDelegate, Sendable {
    private static let logger = Logger()

    private let continuation: AsyncThrowingStream<CameraRecording, any Error>.Continuation
    private let onEnd: @Sendable () -> Void

    init(
        continuation: AsyncThrowingStream<CameraRecording, any Error>.Continuation,
        onEnd: @escaping @Sendable () -> Void
    ) {
        self.continuation = continuation
        self.onEnd = onEnd
    }

    func fileOutput(
        _ output: AVCaptureFileOutput, didStartRecordingTo fileURL: URL, from connections: [AVCaptureConnection]
    ) {
        continuation.yield(.started)
    }

    /// Also when it stopped by itself: at its limit, or because the app left the screen or a call took the microphone.
    /// Whatever the error, a file that plays is kept.
    func fileOutput(
        _ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection],
        error: (any Error)?
    ) {
        if let error = error as? NSError {
            Self.logger.notice("A clip ended: \(error.domain, privacy: .public) \(error.code, privacy: .public)")
        }
        let continuation = continuation
        let onEnd = onEnd
        Task {
            if let duration = await Self.duration(of: outputFileURL) {
                continuation.yield(.finished(CameraClip(url: outputFileURL, duration: duration)))
                continuation.finish()
            } else {
                try? FileManager.default.removeItem(at: outputFileURL)
                continuation.finish(throwing: CameraError.noClip)
            }
            onEnd()
        }
    }

    /// How long the file plays, or `nil` if it doesn't.
    private static func duration(of url: URL) async -> TimeInterval? {
        guard let seconds = try? await AVURLAsset(url: url).load(.duration).seconds, seconds.isFinite, seconds > 0
        else {
            return nil
        }
        return seconds
    }
}
