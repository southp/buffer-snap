import SwiftUI

/// Plain buttons, numbered like the test script, and the log.
struct SpikeScreen: View {
    @Bindable var model: SpikeModel

    var body: some View {
        NavigationStack {
            List {
                Section("Setup") {
                    if model.isSignedIn {
                        Text("Signed in (spike only)")
                    } else {
                        button("Sign in to the TEST Buffer account") {
                            await model.signIn()
                        }
                    }
                    if let log = SpikeFolder.log {
                        ShareLink("Send the log", item: log)
                    }
                }
                Section("Uploads") {
                    button("A. Picture now, ordinary") {
                        await model.upload(.picture, inBackgroundSession: false, why: "started on screen")
                    }
                    button("B. Picture now, background session") {
                        await model.upload(.picture, inBackgroundSession: true, why: "started on screen")
                    }
                    button("C. 95 MB video now, background session") {
                        await model.upload(.video, inBackgroundSession: true, why: "started on screen")
                    }
                    button(model.armed == nil ? "D. Picture after I leave" : "D. Armed: go to the Home Screen") {
                        model.armed = .picture
                    }
                    Toggle("Also send the 95 MB video when iOS wakes the app", isOn: $model.sendsVideoOnWake)
                    Toggle("E. The app asks to be woken too", isOn: $model.keepsStandingRequest)
                    Toggle("F. Also a transfer 5 minutes after a share", isOn: $model.alsoTransfersLater)
                    Toggle("G. The extension quits itself", isOn: $model.extensionQuits)
                }
                Section("App") {
                    Button("Quit the app (not a force-quit)") {
                        SpikeLog.write("quitting on request")
                        exit(0)
                    }
                    button("Delete the spike's files and sign out") {
                        await model.deleteEverything()
                    }
                }
                Section("Log, newest first") {
                    TimelineView(.periodic(from: .now, by: 1)) { _ in
                        Text(recentLog)
                            .font(.system(size: 10, design: .monospaced))
                    }
                }
            }
            .navigationTitle("BufSnap Spike")
        }
        .fullScreenCover(isPresented: isCameraOpen) {
            if let camera = model.camera {
                SpikeCameraView(camera: camera) {
                    model.camera = nil
                }
            }
        }
    }

    private var isCameraOpen: Binding<Bool> {
        Binding {
            model.camera != nil
        } set: { isOpen in
            if !isOpen {
                model.camera = nil
            }
        }
    }

    private var recentLog: String {
        SpikeLog.text().split(separator: "\n").suffix(80).reversed().joined(separator: "\n")
    }

    private func button(_ title: String, action: @escaping @MainActor () async -> Void) -> some View {
        Button(title) {
            Task {
                await action()
            }
        }
        .disabled(model.isBusy)
    }
}
