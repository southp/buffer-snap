import AppIntents
import OSLog

/// What the "Snap an Idea" control and widget run: opens BufSnap on the camera, ready to shoot.
///
/// iOS only runs a camera on screen, so unlike a dictation this opens the app
/// (`docs/decisions/165-camera-from-the-control.md`). It's compiled into both targets, as the control and the widget
/// need, but the system runs it in the app's process, where the app sets `onRun` at launch. It stays `nil` in the
/// widget's process.
struct SnapIdeaIntent: AppIntent {
    static let title: LocalizedStringResource = "Snap an Idea"
    static let description = IntentDescription("Opens BufSnap's camera, to save pictures as an idea.")
    /// For iOS 18 to 25, which open the app first and run this after. Later versions go by `supportedModes` instead.
    static let openAppWhenRun = true
    // Only the control and the widget run this; it has no place in Shortcuts or Spotlight.
    static let isDiscoverable = false
    // The camera opens once the iPhone is unlocked (`docs/decisions/10-unlocked-capture.md`).
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    /// Runs before the app is on screen, which it then comes to by itself. So the first thing it shows is the camera:
    /// with the app opened first, it drew the list, and asked for the microphone, before this ran.
    @available(iOS 26.0, *)
    static var supportedModes: IntentModes {
        [.background, .foreground(.deferred)]
    }

    /// The Snap an Idea widget's kind, on the Home Screen and the Lock Screen.
    static let widgetKind = "SnapWidget"

    /// Set once by the app at launch: `SnapIdeaModel.open()`.
    @MainActor static var onRun: (@MainActor () -> Void)?

    @MainActor
    func perform() async throws -> some IntentResult {
        guard let onRun = Self.onRun else {
            Logger().error("Snap an Idea ran where there's no camera")
            return .result()
        }
        onRun()
        return .result()
    }
}
