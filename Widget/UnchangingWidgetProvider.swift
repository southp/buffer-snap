import WidgetKit

struct UnchangingWidgetEntry: TimelineEntry {
    let date: Date
}

/// The timeline of a widget whose face never changes: one entry that never expires.
struct UnchangingWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> UnchangingWidgetEntry {
        UnchangingWidgetEntry(date: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (UnchangingWidgetEntry) -> Void) {
        completion(UnchangingWidgetEntry(date: .now))
    }

    func getTimeline(
        in context: Context, completion: @escaping @Sendable (Timeline<UnchangingWidgetEntry>) -> Void
    ) {
        completion(Timeline(entries: [UnchangingWidgetEntry(date: .now)], policy: .never))
    }
}
