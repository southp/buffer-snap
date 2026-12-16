import BufferSnapCore
import Foundation

extension BufferSnapApp {
    /// The one model the intent reaches, set before it can run, like the dictation's session above.
    static func makeSnapIdea(
        camera: any Camera, environment: AppEnvironment, appModel: AppModel
    ) -> SnapIdeaModel {
        let snapIdea = SnapIdeaModel(
            camera: camera,
            // The one the app takes in, as that's how it knows which session is still running.
            inbox: environment.mediaInbox,
            keepAlive: BackgroundTaskKeepAlive(name: "Snap an Idea"),
            // Not left to the queue, which takes in nothing while Buffer has asked to wait.
            takeIn: {
                await environment.takeInMedia()
            },
            // As for a dictation. `SnapIdeaModel` keeps the app awake until this returns, uploads included.
            onSaved: {
                await BackgroundSubmission.send(on: environment.submissions)
            }
        )
        SnapIdeaIntent.onRun = {
            // It's about another press, and would cover the camera.
            appModel.dismissDictationNotice()
            snapIdea.open()
        }
        #if DEBUG
            // Opens the camera at launch, as the control does, to try and record it on a simulator.
            if UserDefaults.standard.bool(forKey: "snapIdea") {
                snapIdea.open()
            }
        #endif
        return snapIdea
    }
}
