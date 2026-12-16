import SwiftUI

/// The viewfinder in an ink outline, in the shape of the pictures it takes, so what's in it is what's in the picture.
/// Without a camera to show, it says why.
struct SnapViewfinder<Content: View>: View {
    let camera: SnapIdeaCameraState
    /// Each new one makes the viewfinder blink, as a shutter does.
    let shotCount: Int
    @ViewBuilder let content: Content

    @State private var isBlinking = false
    @Environment(\.openURL) private var openURL

    private let shape = RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous)

    var body: some View {
        switch camera {
        case .notAllowed(let canOpenSettings):
            notice(
                symbol: "camera.fill",
                title: canOpenSettings ? "Camera is off" : "The camera isn't allowed",
                message: canOpenSettings
                    ? "BufSnap can't take pictures. Turn on the camera in Settings, then press Snap an Idea again."
                    : """
                    This iPhone doesn't let BufSnap use the camera, for example because of Screen Time. Whoever \
                    manages it can change that.
                    """,
                canOpenSettings: canOpenSettings
            )
        case .unavailable:
            notice(
                symbol: "exclamationmark",
                title: "The camera isn't working",
                message: "Pictures you've taken are safe. Tap Done, then press Snap an Idea again.",
                canOpenSettings: false
            )
        case .starting, .ready, .interrupted:
            picture
        }
    }

    private var picture: some View {
        // Takes the shape, and whatever the camera gives fills it.
        Theme.onColor
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay {
                content
            }
            .overlay {
                if isBlinking {
                    Theme.onColor
                }
            }
            .overlay {
                if camera == .interrupted {
                    interruption
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(Theme.ink, lineWidth: Theme.borderWidth)
            }
            .accessibilityElement(children: camera == .interrupted ? .combine : .ignore)
            .accessibilityLabel("Viewfinder")
            .onChange(of: shotCount) { old, new in
                guard new > old else {
                    return
                }
                isBlinking = true
                withAnimation(.easeOut(duration: 0.2)) {
                    isBlinking = false
                }
            }
    }

    private var interruption: some View {
        Text("Something else is using the camera. It comes back by itself.")
            .font(.inter(.subheadline, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.center)
            .padding(Theme.cardPadding)
            .background {
                OutlinedShape(shape: shape)
            }
            .padding(Theme.cardPadding)
    }

    private func notice(
        symbol: String, title: LocalizedStringKey, message: LocalizedStringKey, canOpenSettings: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Badge(fill: Theme.tomato) {
                    Image(systemName: symbol)
                        .font(.inter(.subheadline, weight: .bold))
                }
                .accessibilityHidden(true)
                Text(title)
                    .font(.inter(.headline, weight: .bold))
                    .foregroundStyle(Theme.ink)
            }
            Text(message)
                .font(.inter(.subheadline))
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
            if canOpenSettings {
                Button("Open Settings") {
                    if let settings = URL(string: UIApplication.openSettingsURLString) {
                        openURL(settings)
                    }
                }
                .buttonStyle(.paperInkSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.cardPadding)
        .background {
            OutlinedShape(shape: shape, shadow: Theme.cardShadow)
        }
    }
}
