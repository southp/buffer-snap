import AppIntents
import SwiftUI
import WidgetKit

/// The dictation widget's face: one button, all of it, that starts listening. BufSnap's dictate symbol, the Doodle
/// Bulb, drawn as every capture widget is (`CaptureWidgetFace`).
struct DictateWidgetView: View {
    var body: some View {
        Button(intent: DictateIdeaIntent()) {
            CaptureWidgetFace(symbol: "bufsnap.dictate")
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(DictateIdeaIntent.title))
    }
}
