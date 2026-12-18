import SwiftUI
import WidgetKit

/// A small Home Screen widget that's one dictate button: a press starts listening without opening the app.
struct DictateWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DictateWidget", provider: UnchangingWidgetProvider()) { _ in
            DictateWidgetView()
                .containerBackground(for: .widget) {
                    CaptureWidgetBackground()
                }
        }
        .configurationDisplayName("Dictate an Idea")
        .description("Saves what you say as an idea, without opening BufSnap.")
        .supportedFamilies([.systemSmall])
    }
}
