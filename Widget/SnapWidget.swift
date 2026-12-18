import SwiftUI
import WidgetKit

/// A small Home Screen widget that's one Snap an Idea button: a press opens BufSnap on its camera, as the control does
/// (`docs/decisions/187-snap-home-screen-widget.md`).
///
/// This is only the configuration. Its face is `SnapWidgetView`, so another family can get a face of its own here.
struct SnapWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "SnapWidget", provider: UnchangingWidgetProvider()) { _ in
            SnapWidgetView()
                .containerBackground(for: .widget) {
                    CaptureWidgetBackground()
                }
        }
        .configurationDisplayName("Snap an Idea")
        .description("Opens BufSnap's camera. The pictures you take become one idea.")
        .supportedFamilies([.systemSmall])
    }
}
