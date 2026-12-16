import AVFoundation
import BackgroundTasks
import BufferSnapCore
import Observation
import UIKit

/// What the spike does with what's shared, and the state its screen shows.
@Observable
@MainActor
final class SpikeModel {
    static let shared = SpikeModel()

    private(set) var isSignedIn = SpikeUploader.shared.auth.hasSavedSession()
    private(set) var isBusy = false
    var camera: SpikeCamera?
    /// Uploads the 95 MB video on a background wake too. Off, as that may use cellular data.
    var sendsVideoOnWake = UserDefaults.standard.bool(forKey: "spikeVideoOnWake") {
        didSet {
            UserDefaults.standard.set(sendsVideoOnWake, forKey: "spikeVideoOnWake")
        }
    }
    /// Asks for a refresh each time the app leaves the screen or is refreshed, as BufSnap does. Off, so a wake-up can
    /// only come from the extension's request.
    var keepsStandingRequest = UserDefaults.standard.bool(forKey: "spikeStandingRequest2") {
        didSet {
            UserDefaults.standard.set(keepsStandingRequest, forKey: "spikeStandingRequest2")
        }
    }
    /// Has the extension also start a transfer for the end of the window.
    var alsoTransfersLater = SpikeOption.alsoTransfersLater.isOn {
        didSet {
            SpikeOption.alsoTransfersLater.set(alsoTransfersLater)
        }
    }
    var extensionQuits = SpikeOption.extensionQuits.isOn {
        didSet {
            SpikeOption.extensionQuits.set(extensionQuits)
        }
    }
    /// What to start once the app has left the screen.
    var armed: SpikeSample?
    private var isCompressing = false

    private let uploader = SpikeUploader.shared

    func signIn() async {
        do {
            try await uploader.auth.signIn()
            SpikeLog.write("signed in")
        } catch {
            SpikeLog.write("sign-in FAILED: \(error)")
        }
        isSignedIn = uploader.auth.hasSavedSession()
    }

    /// Forgets the spike's own sign-in and every file it made.
    func deleteEverything() async {
        try? await uploader.auth.signOut()
        isSignedIn = false
        if let root = SpikeFolder.root {
            let items = try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
            for item in items ?? [] {
                try? FileManager.default.removeItem(at: item)
            }
        }
    }

    func upload(_ sample: SpikeSample, inBackgroundSession: Bool, why: String) async {
        isBusy = true
        defer {
            isBusy = false
        }
        if inBackgroundSession {
            await uploader.startInBackgroundSession(sample, why: why)
        } else {
            await uploader.uploadOrdinarily(sample, why: why)
        }
    }

    func openCamera() {
        SpikeLog.write("camera: press reached the app, \(spikeProcessAge().precise) s after the process started")
        camera = SpikeCamera(pressed: .now)
    }

    /// The app came to the foreground.
    func becameActive() async {
        takeInShares(why: "foreground")
        await compressWhatIsWaiting()
    }

    /// Keeps running for as long as iOS allows, so the log shows when it stops, and starts what's armed.
    func leftTheScreen() {
        askForRefreshIfStanding()
        let time = SpikeBackgroundTime("after leaving the screen")
        Task {
            if let sample = armed {
                armed = nil
                try? await Task.sleep(for: .seconds(5))
                await uploader.startInBackgroundSession(sample, why: "started in the background")
                await uploader.uploadOrdinarily(sample, why: "started in the background")
            }
            for _ in 0..<12 where UIApplication.shared.applicationState == .background {
                SpikeLog.write("still running")
                try? await Task.sleep(for: .seconds(5))
            }
            time.end()
        }
    }

    /// iOS woke the app for a background refresh.
    func refreshed(_ identifier: String) async {
        let due = UserDefaults.standard.double(forKey: "spikeRefreshDue")
        let asker = UserDefaults.standard.string(forKey: "spikeRefreshAsker") ?? "an older request"
        let late = due > 0 ? "\((Date.now.timeIntervalSince1970 - due).short) s after it was due" : "time unknown"
        SpikeLog.write("WOKEN by a background refresh that \(asker) asked for, \(late). \(wakeNote())")
        askForRefreshIfStanding()
        let start = Date.now
        await withTaskCancellationHandler {
            takeInShares(why: "background refresh")
            await uploader.startInBackgroundSession(.picture, why: "on a refresh")
            await uploader.uploadOrdinarily(.picture, why: "on a refresh")
            if sendsVideoOnWake {
                await uploader.startInBackgroundSession(.video, why: "on a refresh")
            }
            await compressWhatIsWaiting()
        } onCancel: {
            SpikeLog.write("REFRESH: iOS is ending it after \((-start.timeIntervalSinceNow).short) s")
        }
        SpikeLog.write("REFRESH: done in \((-start.timeIntervalSinceNow).short) s")
    }

    private func askForRefreshIfStanding() {
        if keepsStandingRequest {
            askForRefresh(in: 60, asker: "the app's standing request (E)")
        }
    }

    /// There's only ever one request: a new one replaces the last.
    private func askForRefresh(in seconds: TimeInterval, asker: String) {
        let due = Date(timeIntervalSinceNow: seconds)
        let request = BGAppRefreshTaskRequest(identifier: SpikeRefresh.notListedInExtension)
        request.earliestBeginDate = due
        do {
            try BGTaskScheduler.shared.submit(request)
            UserDefaults.standard.set(due.timeIntervalSince1970, forKey: "spikeRefreshDue")
            UserDefaults.standard.set(asker, forKey: "spikeRefreshAsker")
            SpikeLog.write("app: refresh in \(Int(seconds)) s accepted, asked for by \(asker)")
        } catch {
            SpikeLog.write("app: refresh REFUSED, asked for by \(asker): \(spikeDescription(of: error))")
        }
    }

    /// iOS woke the app because a transfer the share extension started has finished.
    func woken(by transfer: SpikeWakeTransfer) async {
        let start = Date.now
        SpikeLog.write(
            """
            WOKEN by the share's transfer (\(transfer.kind.rawValue)), \
            \(start.timeIntervalSince(transfer.shared).short) s \
            after the share. \(wakeNote())
            """)
        await withTaskCancellationHandler {
            await transfer.receive()
            takeInShares(why: "share's transfer, \(transfer.kind.rawValue)")
            if transfer.kind == .now {
                askForRefresh(in: SpikeWakeTransfer.window, asker: "the app after a share's transfer")
            }
            await uploader.uploadOrdinarily(.picture, why: "woken by the share's transfer")
            if sendsVideoOnWake {
                await uploader.startInBackgroundSession(.video, why: "woken by the share's transfer")
            }
        } onCancel: {
            SpikeLog.write("transfer wake-up: iOS is ending it after \((-start.timeIntervalSinceNow).short) s")
        }
        SpikeLog.write("transfer wake-up: done in \((-start.timeIntervalSinceNow).short) s")
    }

    /// iOS woke the app because the app's own uploads finished.
    func wokenByOwnUploads() {
        SpikeLog.write("WOKEN by the app's own uploads, not by a share. \(wakeNote())")
        uploader.connect()
    }

    /// Whether iOS started the app for this or only resumed it, and what could slow iOS down.
    private func wakeNote() -> String {
        let age = spikeProcessAge()
        let app = age < 10 ? "iOS started the app for it" : "the app was already in memory for \(age.short) s"
        let refresh =
            switch UIApplication.shared.backgroundRefreshStatus {
            case .available:
                "Background App Refresh on"
            case .denied:
                "Background App Refresh OFF"
            default:
                "Background App Refresh restricted"
            }
        return "\(app), \(spikePowerNote()), \(refresh)"
    }

    /// Measures what was shared, then deletes it. A video over 100 MB stays until it has been compressed.
    private func takeInShares(why: String) {
        do {
            let files = FileManager.default
            let waiting = try SpikeFolder.folder("compress")
            let inbox = try SpikeFolder.folder("inbox")
            for folder in try files.contentsOfDirectory(at: inbox, includingPropertiesForKeys: nil) {
                let marker = folder.appending(path: "complete")
                guard let text = try? String(contentsOf: marker, encoding: .utf8), let shared = Double(text) else {
                    SpikeLog.write("took in: skipped a share that isn't complete")
                    continue
                }
                try files.removeItem(at: marker)
                let items = try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                let total = items.reduce(0) { $0 + SpikeFolder.megabytes($1) }
                let age = Date.now.timeIntervalSince1970 - shared
                SpikeLog.write("TOOK IN (\(why)): \(items.count) files, \(total.short) MB, shared \(age.short) s ago")
                for item in items
                where item.lastPathComponent.contains("video") && SpikeFolder.megabytes(item) > 100 {
                    let name = "\(UUID().uuidString).\(item.pathExtension)"
                    try files.moveItem(at: item, to: waiting.appending(path: name))
                }
                try files.removeItem(at: folder)
            }
        } catch {
            SpikeLog.write("took in: FAILED: \(spikeDescription(of: error))")
        }
    }

    private func compressWhatIsWaiting() async {
        guard !isCompressing, let folder = try? SpikeFolder.folder("compress") else {
            return
        }
        isCompressing = true
        defer {
            isCompressing = false
        }
        let videos = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for video in videos {
            await compress(video)
        }
    }

    private func compress(_ video: URL) async {
        let output = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).mp4")
        let asset = AVURLAsset(url: video)
        let length = (try? await asset.load(.duration).seconds) ?? 0
        let time = SpikeBackgroundTime("compressing")
        SpikeLog.write("compress: start, \(SpikeFolder.megabytes(video).short) MB, \(length.short) s of video")
        let start = Date.now
        defer {
            try? FileManager.default.removeItem(at: output)
            time.end()
        }
        do {
            guard let export = AVAssetExportSession(asset: asset, presetName: AVAssetExportPreset1920x1080) else {
                throw CocoaError(.featureUnsupported)
            }
            try await export.export(to: output, as: .mp4)
            SpikeLog.write(
                "compress: DONE in \((-start.timeIntervalSinceNow).short) s, \(SpikeFolder.megabytes(output).short) MB")
            try FileManager.default.removeItem(at: video)
        } catch {
            SpikeLog.write(
                """
                compress: STOPPED after \((-start.timeIntervalSinceNow).short) s: \(spikeDescription(of: error)). \
                It starts again next time
                """)
        }
    }
}

/// Time from iOS after the app leaves the screen. Logs when iOS takes it back.
@MainActor
final class SpikeBackgroundTime {
    private var identifier = UIBackgroundTaskIdentifier.invalid

    init(_ name: String) {
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [self] in
            SpikeLog.write("iOS ended the extra time (\(name))")
            end()
        }
    }

    func end() {
        guard identifier != .invalid else {
            return
        }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
    }
}
