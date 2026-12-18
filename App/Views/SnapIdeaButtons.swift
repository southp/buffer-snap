import BufferSnapCore
import SwiftUI

/// Takes a picture: a white disc in a ring, the shutter people know from the Camera app, and the largest thing to tap.
/// Red is kept for recording (`docs/decisions/188-photo-shutter.md`).
struct SnapShutterButton: View {
    let onTakePicture: () -> Void

    private let diameter: CGFloat = 76

    var body: some View {
        Button(action: onTakePicture) {
            Color.clear
                .frame(width: diameter, height: diameter)
                .contentShape(.circle)
        }
        .buttonStyle(ShutterStyle())
        .accessibilityLabel("Take Picture")
    }

    private struct ShutterStyle: ButtonStyle {
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.self) private var environment

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background {
                    OutlinedShape(shape: Circle(), shadow: Theme.cardShadow)
                }
                .overlay {
                    OutlinedShape(shape: Circle(), fill: disc)
                        .padding(configuration.isPressed ? 12 : 7)
                }
                // As one, or the shadow would show through the rest.
                .compositingGroup()
                .opacity(isEnabled ? 1 : 0.45)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
        }

        /// Paper as light mode draws it, in dark mode too, where Paper is nearly black and the disc has to stay white.
        private var disc: Color {
            var light = environment
            light.colorScheme = .light
            return Color(Theme.paper.resolve(in: light))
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
