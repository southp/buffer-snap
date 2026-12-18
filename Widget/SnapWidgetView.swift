import AppIntents
import SwiftUI
import WidgetKit

/// The Snap an Idea widget's face on the Home Screen: one button, all of it, that opens BufSnap on its camera.
/// BufSnap's snap symbol, drawn as every capture widget is (`CaptureWidgetFace`).
///
/// It runs `SnapIdeaIntent`, as the control does, never a URL: any other app could open a URL too
/// (`docs/decisions/165-camera-from-the-control.md`).
struct SnapWidgetView: View {
    var body: some View {
        Button(intent: SnapIdeaIntent()) {
            CaptureWidgetFace(symbol: "bufsnap.snap")
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(SnapIdeaIntent.title))
    }
}
