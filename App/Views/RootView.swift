import BufferSnapCore
import SwiftUI

/// The top-level screen: the capture list, or the camera while Snap an Idea has it open.
struct RootView: View {
    let appModel: AppModel
    let environment: AppEnvironment
    let snapIdea: SnapIdeaModel
    /// What the camera sees.
    let viewfinder: () -> AnyView

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        // One or the other, never the camera over the list: a launch by the control then never draws the list first,
        // and whatever the list had open, such as a sheet, closes.
        Group {
            if let session = snapIdea.session {
                SnapIdeaScreen(
                    session: session,
                    onDone: {
                        Task {
                            await snapIdea.done()
                        }
                    },
                    viewfinder: viewfinder
                )
                // A session of its own for each press.
                .id(session.id)
            } else {
                list
            }
        }
        // Ink for the system's own controls, such as the back button. Accents are set where they're drawn.
        .tint(Theme.ink)
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active:
                // Refreshes a token that's due, and finds out if Buffer has ended the session.
                Task {
                    await appModel.checkSession()
                }
                // What was shared while the app was away shows in the list at once, whatever the queue is doing.
                Task {
                    await environment.takeInMedia()
                    await environment.submissions.run()
                }
            case .background:
                BackgroundSubmission.scheduleWakeUp()
                BackgroundSubmission.finishSending(on: environment.submissions)
            default:
                break
            }
        }
        .task {
            await environment.submissions.runOnEachReconnection(of: environment.connectivity)
        }
        // A send found the session over: the list says so, the same way as coming to the foreground.
        .task {
            for await event in environment.submissions.events() where event == .sessionLost {
                await appModel.checkSession()
            }
        }
        .alert("Your last picture wasn't saved", isPresented: isSayingAPictureIsLost) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("BufSnap closed before it was done, or your iPhone is full. The ones before it are in the list.")
        }
        .alert(ideasQuestion, isPresented: isAskingAboutIdeas) {
            Button("Send") {
                Task {
                    await appModel.sendHeldIdeas()
                }
            }
            Button("Not Now", role: .cancel, action: appModel.keepHeldIdeas)
        } message: {
            Text(
                """
                You saved them before signing in. If you choose Not Now, they stay on this iPhone, with Resend on each.
                """
            )
        }
    }

    private var list: some View {
        NavigationStack {
            CaptureListScreen(
                store: environment.captureStore,
                mediaStore: environment.mediaStore,
                submissions: environment.submissions,
                batchWindow: environment.batchWindow,
                signInPrompt: appModel.signInPrompt,
                account: appModel.account,
                avatarImage: appModel.avatarImage,
                onSignIn: {
                    Task {
                        await snapIdea.finishEarlierSessions()
                        await appModel.signIn()
                    }
                },
                onSignOut: {
                    Task {
                        await appModel.signOut()
                    }
                },
                permissionNotice: appModel.permissionNotice,
                signInAgainPrompt: appModel.signInAgainPrompt(isMediaWaiting:),
                onSignInAgain: {
                    Task {
                        await snapIdea.finishEarlierSessions()
                        await appModel.signInAgain()
                    }
                }
            )
        }
    }

    /// Not over the camera, where it would be in the way of the next one.
    private var isSayingAPictureIsLost: Binding<Bool> {
        Binding(
            get: { snapIdea.hasLostPicture && snapIdea.session == nil },
            set: { isPresented in
                if !isPresented && snapIdea.session == nil {
                    snapIdea.dismissLostPicture()
                }
            }
        )
    }

    /// Answered only through the alert's buttons, which clear it. It waits while the camera is open.
    private var isAskingAboutIdeas: Binding<Bool> {
        Binding(get: { appModel.ideasToConfirm != nil && snapIdea.session == nil }, set: { _ in })
    }

    /// Names the account if Buffer has said who it is, as the sign-in sheet may have been for someone else's.
    private var ideasQuestion: Text {
        let count = appModel.ideasToConfirm ?? 0
        guard let name = appModel.account?.displayName else {
            return count == 1 ? Text("Send 1 idea to this account?") : Text("Send \(count) ideas to this account?")
        }
        return count == 1 ? Text("Send 1 idea to \(name)?") : Text("Send \(count) ideas to \(name)?")
    }
}
