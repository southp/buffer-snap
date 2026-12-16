import BufferSnapCore
import SwiftUI

/// The camera's container: runs the session while it's on screen and forwards what's tapped to it. Everything it shows
/// is drawn by the stateless `SnapIdeaView`.
struct SnapIdeaScreen<Viewfinder: View>: View {
    let session: SnapIdeaSession
    /// Ends the session, which takes this screen away.
    let onDone: () -> Void
    @ViewBuilder let viewfinder: Viewfinder

    var body: some View {
        SnapIdeaView(
            camera: SnapIdeaCameraState(permission: session.permission, status: session.status),
            shots: session.shots,
            notice: session.notice,
            isFull: session.isFull,
            isEnding: session.isEnding,
            flash: session.flash,
            position: session.position,
            canTakePicture: session.canTakePicture,
            canTurnCamera: session.canTurnCamera,
            onTakePicture: session.takePicture,
            onRemove: session.remove,
            onChangeFlash: session.changeFlash,
            onTurnCamera: session.turnCamera,
            onDone: onDone
        ) {
            viewfinder
        }
        // Not when the session starts: iOS only lets the app ask for the camera on screen.
        .task {
            await session.run()
        }
    }
}
