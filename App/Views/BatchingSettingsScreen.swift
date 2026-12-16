import BufferSnapCore
import SwiftUI

/// The batching setting's container: forwards choices to `BatchingSettingsModel`, which `CaptureListScreen` owns, since
/// the empty list and the guide follow the setting.
/// Everything it shows is drawn by the stateless `BatchingSettingsView`.
struct BatchingSettingsScreen: View {
    let model: BatchingSettingsModel

    var body: some View {
        BatchingSettingsView(window: model.window, options: BatchWindow.options) { window in
            Task {
                await model.choose(window)
            }
        }
    }
}
