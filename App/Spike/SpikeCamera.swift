import AVFoundation
import SwiftUI
import Synchronization

/// A bare camera that logs when its first frame arrives, and saves nothing.
final class SpikeCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "spike.camera")
    private let hasFrame = Mutex(false)
    private let pressed: Date

    init(pressed: Date) {
        self.pressed = pressed
        super.init()
    }

    func start() async {
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            SpikeLog.write("camera: asking for permission, so ignore this time")
            _ = await AVCaptureDevice.requestAccess(for: .video)
        }
        queue.async { [self] in
            guard let device = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input)
            else {
                SpikeLog.write("camera: NOT available")
                return
            }
            session.beginConfiguration()
            session.sessionPreset = .photo
            session.addInput(input)
            let output = AVCaptureVideoDataOutput()
            output.setSampleBufferDelegate(self, queue: queue)
            session.addOutput(output)
            session.commitConfiguration()
            session.startRunning()
        }
    }

    func stop() {
        queue.async { [self] in
            session.stopRunning()
        }
    }

    func captureOutput(
        _ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection
    ) {
        let isFirst = hasFrame.withLock { hasFrame in
            defer {
                hasFrame = true
            }
            return !hasFrame
        }
        guard isFirst else {
            return
        }
        SpikeLog.write(
            """
            camera: FIRST FRAME \((-pressed.timeIntervalSinceNow).precise) s after the press reached the app, \
            \(spikeProcessAge().precise) s after the process started
            """)
    }
}

/// How long ago this process started, to tell a cold launch from a warm one.
func spikeProcessAge() -> Double {
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var query = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
    guard sysctl(&query, 4, &info, &size, nil, 0) == 0 else {
        return -1
    }
    let start = info.kp_proc.p_starttime
    return Date.now.timeIntervalSince1970 - Double(start.tv_sec) - Double(start.tv_usec) / 1_000_000
}

extension Double {
    /// Two decimals, for short times.
    var precise: String {
        formatted(.number.precision(.fractionLength(2)).grouping(.never))
    }
}

struct SpikeCameraView: View {
    let camera: SpikeCamera
    let onClose: () -> Void

    var body: some View {
        Preview(session: camera.session)
            .ignoresSafeArea()
            .background(.black)
            .overlay(alignment: .bottom) {
                Button("Close", action: onClose)
                    .buttonStyle(.borderedProminent)
                    .padding()
            }
            .task {
                await camera.start()
            }
            .onDisappear {
                camera.stop()
            }
    }

    private struct Preview: UIViewRepresentable {
        let session: AVCaptureSession

        func makeUIView(context: Context) -> SpikePreviewView {
            let view = SpikePreviewView()
            let layer = view.layer as? AVCaptureVideoPreviewLayer
            layer?.session = session
            layer?.videoGravity = .resizeAspectFill
            return view
        }

        func updateUIView(_ view: SpikePreviewView, context: Context) {}
    }
}

private final class SpikePreviewView: UIView {
    override static var layerClass: AnyClass {
        AVCaptureVideoPreviewLayer.self
    }
}
