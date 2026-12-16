import BufferSnapCore
import SwiftUI

/// The camera and what shows its picture, which only fit together as a pair.
@MainActor
struct SnapCamera {
    let camera: any Camera
    let viewfinder: () -> AnyView

    /// The iPhone's, or in a Debug build on the simulator, which has none, a drawn one.
    static func make() -> SnapCamera {
        #if DEBUG && targetEnvironment(simulator)
            let isRefused = UserDefaults.standard.string(forKey: "mockCamera") == "refused"
            return .mock(permission: isRefused ? .denied : .granted)
        #else
            let camera = AppleCamera()
            return SnapCamera(camera: camera) {
                AnyView(CameraPreview(camera: camera))
            }
        #endif
    }
}
