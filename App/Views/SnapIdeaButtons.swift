import BufferSnapCore
import SwiftUI
import UIKit

/// What the shutter does, forwarded to the session.
struct SnapShutterActions {
    var press: () -> Void = {}
    var release: () -> Void = {}
    var cancel: () -> Void = {}
    /// VoiceOver's, which can't hold: a picture, or the end of the clip under way.
    var takePicture: () -> Void = {}
    var startRecording: () -> Void = {}
    var stopRecording: () -> Void = {}
}

/// Takes a picture with a tap, and records a clip while it's held: a white disc in a ring, the shutter people know from
/// the Camera app, and the largest thing to tap. It turns red only while it records, with a ring that fills toward the
/// limit (`docs/decisions/188-photo-shutter.md`, `docs/decisions/190-record-clips-in-snap.md`).
struct SnapShutterButton: View {
    let recording: SnapIdeaSession.Recording?
    let isPressed: Bool
    /// How much of the limit is recorded, from 0 to 1.
    let progress: Double
    let actions: SnapShutterActions

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.self) private var environment

    private let diameter: CGFloat = 76

    /// Red from the moment the hold counts, until it's let go.
    private var isRecording: Bool {
        switch recording {
        case .starting, .recording:
            true
        case .stopping, nil:
            false
        }
    }

    var body: some View {
        OutlinedShape(shape: Circle(), shadow: Theme.cardShadow)
            .overlay {
                OutlinedShape(shape: Circle(), fill: isRecording ? Theme.tomato : paperWhite)
                    .padding(isPressed || isRecording ? 12 : 7)
            }
            .overlay {
                if isRecording {
                    Circle()
                        .trim(from: 0, to: progress)
                        .stroke(Theme.tomato, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .padding(2)
                }
            }
            // As one, or the shadow would show through the rest.
            .compositingGroup()
            .frame(width: diameter, height: diameter)
            .contentShape(.circle)
            .opacity(isEnabled ? 1 : 0.45)
            .animation(.easeOut(duration: 0.1), value: isPressed)
            .animation(.easeOut(duration: 0.15), value: isRecording)
            .gesture(ShutterTouch(actions: actions))
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(isRecording ? "Stop Recording" : "Take Picture")
            .accessibilityHint(isRecording ? Text(verbatim: "") : Text("Hold to record a clip."))
            .accessibilityAction {
                if isRecording {
                    actions.stopRecording()
                } else {
                    actions.takePicture()
                }
            }
            .accessibilityAction(named: "Record a Clip") {
                actions.startRecording()
            }
    }

    /// Paper as light mode draws it, in dark mode too, where Paper is nearly black and the disc has to stay white.
    private var paperWhite: Color {
        var light = environment
        light.colorScheme = .light
        return Color(Theme.paper.resolve(in: light))
    }
}

/// A finger on the shutter: down, up, or taken away, such as by a call or an alert. A SwiftUI gesture can't tell the
/// last two apart, and a taken-away touch must take no picture.
private struct ShutterTouch: UIGestureRecognizerRepresentable {
    let actions: SnapShutterActions

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        // Down at once: the session tells a tap from a hold.
        recognizer.minimumPressDuration = 0
        recognizer.allowableMovement = .greatestFiniteMagnitude
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began:
            actions.press()
        case .ended:
            actions.release()
        case .cancelled, .failed:
            actions.cancel()
        default:
            break
        }
    }
}

/// Goes through the flash's settings, one a tap.
struct SnapFlashButton: View {
    let flash: CameraFlash
    let onChange: () -> Void

    var body: some View {
        Button(action: onChange) {
            Image(systemName: symbol)
        }
        .buttonStyle(.paperInkIconChip)
        .accessibilityLabel("Flash")
        .accessibilityValue(Text(name))
    }

    /// `bolt.badge.automatic.fill` is the one the Camera app uses for Auto.
    private var symbol: String {
        switch flash {
        case .auto:
            "bolt.badge.automatic.fill"
        case .always:
            "bolt.fill"
        case .never:
            "bolt.slash.fill"
        }
    }

    private var name: LocalizedStringResource {
        switch flash {
        case .auto:
            "Auto"
        case .always:
            "On"
        case .never:
            "Off"
        }
    }
}

/// Turns to the camera on the other side.
struct SnapTurnCameraButton: View {
    let position: CameraPosition
    let onTurn: () -> Void

    var body: some View {
        Button(action: onTurn) {
            Image(systemName: "arrow.triangle.2.circlepath.camera")
        }
        .buttonStyle(.paperInkIconChip)
        .accessibilityLabel("Switch Camera")
        .accessibilityValue(position == .back ? Text("Back") : Text("Front"))
    }
}
