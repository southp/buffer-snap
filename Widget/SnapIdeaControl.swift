import SwiftUI
import WidgetKit

/// Throwaway code for #170.
struct SnapIdeaControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "SnapIdeaSpikeControl") {
            ControlWidgetButton(action: SnapIdeaIntent()) {
                Label("Snap (spike)", systemImage: "camera")
            }
        }
        .displayName("Snap (spike)")
        .description("Times how long the camera takes to open.")
    }
}
