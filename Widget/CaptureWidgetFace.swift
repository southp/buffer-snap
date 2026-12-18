import SwiftUI
import WidgetKit

/// The face of a widget that's one capture button: the control's symbol in a Tomato circle on Sun, with ink outlines.
/// Sun stays Sun in dark mode, so everything on it is `Theme.onColor`, never `Theme.ink`, which turns cream.
///
/// The face has no words: "Dictate an Idea" didn't fit the small tile and was cut off. The gallery shows the widget's
/// name above it, and VoiceOver reads it from the button's label, which the widget's own view sets.
struct CaptureWidgetFace: View {
    /// The control's symbol, in `Shared/Theme.xcassets`.
    let symbol: String

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        // Decorative: the button's label says what it does, and VoiceOver would read the asset's name.
        Image(decorative: symbol)
            .font(.system(size: 40, weight: .bold))
            .foregroundStyle(Theme.onColor)
            .frame(width: 88, height: 88)
            .background {
                badge
            }
            .widgetAccentable()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(.rect)
    }

    /// The circle behind the symbol. A tinted or clear Home Screen draws the widget in one color, where a filled circle
    /// would hide the symbol on it, so there it's only an outline, in the accent color like the symbol.
    @ViewBuilder private var badge: some View {
        if renderingMode == .fullColor {
            OutlinedShape(shape: Circle(), fill: Theme.tomato, ink: Theme.onColor, shadow: Theme.chipShadow)
        } else {
            Circle()
                .strokeBorder(Theme.onColor, lineWidth: Theme.borderWidth)
        }
    }
}

/// What's behind a capture widget's face: Sun, inside an ink outline that follows the widget's corners.
struct CaptureWidgetBackground: View {
    var body: some View {
        ZStack {
            Theme.sun
            ContainerRelativeShape()
                .strokeBorder(Theme.onColor, lineWidth: Theme.borderWidth)
        }
    }
}
