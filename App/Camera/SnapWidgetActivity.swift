import Foundation
import OSLog
import WidgetKit

/// The other way a tap on the Snap an Idea widget can reach the app. If iOS only opens the app instead of running
/// `SnapIdeaIntent`, as it did for a Lock Screen widget in `81-only-the-dictate-widget.md`, it passes an
/// `NSUserActivity` naming the widget's kind, which only iOS sends, so the app opens the camera from that. Never a
/// URL, which any other app could open too (`docs/decisions/165-camera-from-the-control.md`).
enum SnapWidgetActivity {
    /// The activity type iOS gives a tap on a widget with no URL: the widget's kind.
    static let activityType = SnapIdeaIntent.widgetKind

    /// Opens the camera if `activity` is a tap on the Snap an Idea widget, and says so in the log.
    @MainActor
    static func handle(_ activity: NSUserActivity, open: () -> Void) {
        let kind = activity.userInfo?[WidgetCenter.UserInfoKey.kind] as? String
        let family = activity.userInfo?[WidgetCenter.UserInfoKey.family].map { String(describing: $0) }
        guard kind == SnapIdeaIntent.widgetKind else {
            // Another activity's details could hold anything, so only its type is public.
            let details = String(describing: activity.userInfo ?? [:])
            Logger.snapIdea.notice(
                "Not the widget's activity: \(activity.activityType, privacy: .public) \(details, privacy: .private)")
            return
        }
        // Says which way a press reached the app, for a check on an iPhone (#191).
        Logger.snapIdea.notice(
            "Snap an Idea's widget opened the app (\(family ?? "no family", privacy: .public)): opening the camera")
        open()
    }
}
