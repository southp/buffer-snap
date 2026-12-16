import BufferSnapCore
import SwiftUI

/// Throwaway app for #170, in place of BufSnap on this branch only. It never reads or sends BufSnap's captures.
@main
struct SpikeApp: App {
    @State private var model = SpikeModel.shared
    @Environment(\.scenePhase) private var scenePhase

    init() {
        SpikeLog.write("---- app process started: \(Self.device) ----")
        SpikeUploader.shared.connect()
        SnapIdeaIntent.onRun = {
            SpikeModel.shared.openCamera()
        }
    }

    var body: some Scene {
        WindowGroup {
            SpikeScreen(model: model)
                .task {
                    await SpikeSample.makeAll()
                }
        }
        .backgroundTask(.appRefresh(SpikeRefresh.listedInExtension)) {
            await Self.readState()
            await SpikeModel.shared.refreshed(SpikeRefresh.listedInExtension)
        }
        .backgroundTask(.appRefresh(SpikeRefresh.notListedInExtension)) {
            await Self.readState()
            await SpikeModel.shared.refreshed(SpikeRefresh.notListedInExtension)
        }
        // One handler for every session: the app's own uploads, and each share's transfer.
        .backgroundTask(
            .urlSession(matching: { $0 == SpikeUploader.sessionIdentifier || SpikeWakeTransfer.matches($0) })
        ) { identifier in
            await Self.readState()
            if let transfer = SpikeWakeTransfer(identifier: identifier) {
                await SpikeModel.shared.woken(by: transfer)
            } else {
                await SpikeModel.shared.wokenByOwnUploads()
            }
        }
        .onChange(of: scenePhase, initial: true) { _, phase in
            // Not `applicationState`, which still holds the last one here.
            SpikeLog.state.withLock { $0 = "\(phase)" }
            SpikeLog.write("scene is \(phase)")
            switch phase {
            case .active:
                SpikeLog.write("OPENED on screen, so not a wake-up")
                Task {
                    await model.becameActive()
                }
            case .background:
                // Also the first phase of a background launch, which did not just leave the screen.
                if wasOnScreen.value {
                    model.leftTheScreen()
                }
            default:
                break
            }
            wasOnScreen.value = phase != .background
        }
    }

    /// A box, as changing `@State` from the handler would run the body again for nothing.
    private final class Flag {
        var value = false
    }

    @State private var wasOnScreen = Flag()

    @MainActor
    private static func readState() {
        let name =
            switch UIApplication.shared.applicationState {
            case .active:
                "active"
            case .inactive:
                "inactive"
            default:
                "background"
            }
        SpikeLog.state.withLock { $0 = name }
    }

    /// The model identifier and the iOS version.
    private static var device: String {
        var info = utsname()
        uname(&info)
        let machine = withUnsafeBytes(of: &info.machine) { String(bytes: $0.prefix { $0 != 0 }, encoding: .utf8) }
        return "\(machine ?? "unknown"), iOS \(ProcessInfo.processInfo.operatingSystemVersionString)"
    }
}
