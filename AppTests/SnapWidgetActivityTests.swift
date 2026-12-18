import Foundation
import Testing
import WidgetKit

@testable import BufferSnap

/// A tap on the Snap an Idea widget that only opened the app, as the activity iOS passes for it. Whether iOS passes
/// one at all is for an iPhone to show (#191).
@MainActor
struct SnapWidgetActivityTests {
    /// The widget's kind, which only iOS puts there, opens the camera.
    @Test func aTapOnTheSnapWidgetOpensTheCamera() {
        var opened = 0

        SnapWidgetActivity.handle(tap(kind: "SnapWidget")) {
            opened += 1
        }

        #expect(opened == 1)
    }

    /// The dictation widget's tap is about something else.
    @Test func aTapOnAnotherWidgetDoesnt() {
        var opened = 0

        SnapWidgetActivity.handle(tap(kind: "DictateWidget")) {
            opened += 1
        }

        #expect(opened == 0)
    }

    /// The activity type alone is no proof: any activity of that type without the widget's kind opens nothing.
    @Test func anActivityWithoutTheKindDoesnt() {
        var opened = 0

        SnapWidgetActivity.handle(NSUserActivity(activityType: SnapWidgetActivity.activityType)) {
            opened += 1
        }

        #expect(opened == 0)
    }

    private func tap(kind: String) -> NSUserActivity {
        let activity = NSUserActivity(activityType: SnapWidgetActivity.activityType)
        activity.userInfo = [
            WidgetCenter.UserInfoKey.kind: kind,
            WidgetCenter.UserInfoKey.family: "accessoryCircular",
        ]
        return activity
    }
}
