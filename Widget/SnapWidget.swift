import SwiftUI
import WidgetKit

/// The Snap an Idea widget: one button that opens BufSnap on its camera, as the control does. A small one on the Home
/// Screen (`docs/decisions/187-snap-home-screen-widget.md`) and a round one on the Lock Screen.
///
/// This is only the configuration. Each family has a face of its own: `SnapWidgetView` and `SnapLockScreenView`.
struct SnapWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SnapIdeaIntent.widgetKind, provider: UnchangingWidgetProvider()) { _ in
            SnapWidgetFace()
        }
        .configurationDisplayName("Snap an Idea")
        .description("Opens BufSnap's camera. The pictures you take become one idea.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

/// The face for the family the widget was placed as.
private struct SnapWidgetFace: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        if family == .accessoryCircular {
            // The face draws the Lock Screen's own backdrop, which the system tints with the wallpaper.
            SnapLockScreenView()
                .containerBackground(for: .widget) {
                    Color.clear
                }
        } else {
            SnapWidgetView()
                .containerBackground(for: .widget) {
                    CaptureWidgetBackground()
                }
        }
    }
}
