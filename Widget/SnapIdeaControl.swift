import SwiftUI
import WidgetKit

/// The control for Control Center, the Action button and the Lock Screen's bottom buttons: one press opens BufSnap on
/// its camera.
struct SnapIdeaControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "SnapIdeaControl") {
            ControlWidgetButton(action: SnapIdeaIntent()) {
                Label("Snap an Idea", image: "bufsnap.snap")
            }
        }
        .displayName("Snap an Idea")
        .description("Opens BufSnap's camera. The pictures you take become one idea.")
    }
}
