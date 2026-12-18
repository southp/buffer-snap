import SwiftUI
import WidgetKit

/// Everything this extension adds to the system.
@main
struct SnapperWidgetBundle: WidgetBundle {
    var body: some Widget {
        DictateIdeaControl()
        SnapIdeaControl()
        // The gallery lists the widgets in this order, so the two ways to capture stay side by side.
        DictateWidget()
        SnapWidget()
        DictationLiveActivity()
    }
}
