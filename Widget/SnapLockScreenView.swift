import AppIntents
import SwiftUI
import WidgetKit

/// The Snap an Idea widget's face on the Lock Screen (`accessoryCircular`), in the row under the clock: one round
/// button that opens BufSnap on its camera once the iPhone is unlocked.
///
/// The Lock Screen draws it vibrant, in one color by opacity, over the wallpaper, so it's the system's own round
/// backdrop with the snap symbol on it, and no Paper & Ink colors, which it would wash out.
///
/// It runs `SnapIdeaIntent`, as the control and the Home Screen face do, never a URL
/// (`docs/decisions/165-camera-from-the-control.md`). If iOS only opens the app instead, as it did for
/// `81-only-the-dictate-widget.md`, the app opens the camera from the widget's kind (`SnapWidgetActivity`).
struct SnapLockScreenView: View {
    var body: some View {
        Button(intent: SnapIdeaIntent()) {
            ZStack {
                AccessoryWidgetBackground()
                // Decorative: the button's label says what it does, and VoiceOver would read the asset's name.
                Image(decorative: "bufsnap.snap")
                    .font(.system(size: 30, weight: .semibold))
                    .widgetAccentable()
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(SnapIdeaIntent.title))
    }
}
