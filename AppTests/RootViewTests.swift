import BufferSnapCore
import SwiftUI
import Testing

@testable import BufferSnap

/// The whole app's root, rendered full-screen to AppTests/__Snapshots__/RootViewTests/.
@MainActor
struct RootViewTests {
    /// A fresh install lands on the list, in offline mode, without a sign-in screen in the way. It's the first frame,
    /// before anything has loaded. `CaptureListViewTests.offlineModeEmpty` shows what comes a moment later.
    @Test func firstLaunchShowsTheListInOfflineMode() async throws {
        let environment = Self.environment(auth: MockAuthService())
        let appModel = AppModel(auth: environment.auth)

        let snapIdea = SnapIdeaModel(
            camera: MockCamera(), inbox: environment.mediaInbox, keepAlive: MockKeepAlive(),
            takeIn: {})

        let root = RootView(
            appModel: appModel, environment: environment, snapIdea: snapIdea, viewfinder: { AnyView(Color.clear) })
        assertScreenSnapshot(of: root, named: "firstLaunch")
    }

    /// What a press of Snap an Idea opens the app on: the camera, still turning on, and no list.
    @Test func snapAnIdeaShowsTheCameraInPlaceOfTheList() async throws {
        let environment = Self.environment(auth: MockAuthService())
        let snapIdea = SnapIdeaModel(
            camera: MockCamera(statusOnceStarted: .starting), inbox: environment.mediaInbox, keepAlive: MockKeepAlive(),
            takeIn: {})
        snapIdea.open()

        let root = RootView(
            appModel: AppModel(auth: environment.auth), environment: environment, snapIdea: snapIdea,
            viewfinder: { AnyView(Color.clear) })
        assertScreenSnapshot(of: root, named: "camera")
    }

    private static func environment(auth: any AuthService) -> AppEnvironment {
        AppEnvironment(
            captureStore: InMemoryCaptureStore(),
            auth: auth,
            bufferClient: MockBufferClient(),
            connectivity: MockConnectivityMonitor(),
            batchWindow: InMemoryBatchWindowSetting()
        )
    }
}
