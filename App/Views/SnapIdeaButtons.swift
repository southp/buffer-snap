import BufferSnapCore
import SwiftUI

/// Takes a picture: Tomato, as the screen's main action, and the largest thing to tap.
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

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background {
                    OutlinedShape(shape: Circle(), shadow: Theme.cardShadow)
                }
                .overlay {
                    OutlinedShape(shape: Circle(), fill: Theme.tomato)
                        .padding(configuration.isPressed ? 12 : 7)
                }
                // As one, or the shadow would show through the rest.
                .compositingGroup()
                .opacity(isEnabled ? 1 : 0.45)
                .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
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
