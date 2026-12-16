import BackgroundTasks
import UIKit
import UniformTypeIdentifiers

/// Throwaway code for #170: copies what's shared into the App Group by file, asks for a background refresh, and closes.
final class ShareViewController: UIViewController {
    private let label = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .systemBackground
        label.text = "Saving…"
        label.font = .preferredFont(forTextStyle: .title2)
        label.textAlignment = .center
        label.numberOfLines = 0
        label.frame = view.bounds
        label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(label)
        Task {
            await save()
        }
    }

    private func save() async {
        let items = extensionContext?.inputItems as? [NSExtensionItem] ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        SpikeLog.write("share: started with \(providers.count) items, \(spikePowerNote())")
        let start = Date.now
        var saved = 0
        do {
            let inbox = try SpikeFolder.folder("inbox")
            let folder = inbox.appending(path: "\(Int(start.timeIntervalSince1970))", directoryHint: .isDirectory)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            for (index, provider) in providers.enumerated() where await copy(provider, index: index, to: folder) {
                saved += 1
            }
            // Its time is the share's time, and the app skips a folder without it.
            try Data("\(Date.now.timeIntervalSince1970)".utf8).write(to: folder.appending(path: "complete"))
        } catch {
            SpikeLog.write("share: can't write to the App Group: \(describe(error))")
        }
        SpikeLog.write("share: copied \(saved) of \(providers.count) in \((-start.timeIntervalSinceNow).short) s")
        await askForRefresh()
        label.text = "Saved \(saved) of \(providers.count)"
        try? await Task.sleep(for: .seconds(1))
        // Last, so it has as little time as possible to finish while this extension still runs.
        if SpikeOption.alsoTransfersLater.isOn {
            SpikeWakeTransfer(.later, shared: start).start()
        }
        SpikeWakeTransfer(.now, shared: start).start()
        SpikeLog.write("share: closing")
        extensionContext?.completeRequest(returningItems: nil)
        if SpikeOption.extensionQuits.isOn {
            // Long enough for the sheet to close, so the app sharing the picture doesn't see a crash.
            try? await Task.sleep(for: .milliseconds(500))
            SpikeLog.write("share: quitting itself")
            exit(0)
        }
    }

    private func copy(_ provider: NSItemProvider, index: Int, to folder: URL) async -> Bool {
        let isVideo = provider.hasItemConformingToTypeIdentifier(UTType.movie.identifier)
        let type = isVideo ? UTType.movie : UTType.image
        let start = Date.now
        return await withCheckedContinuation { continuation in
            _ = provider.loadFileRepresentation(for: type) { url, _, error in
                guard let url else {
                    SpikeLog.write("share: item \(index + 1) didn't load: \(error.map(describe) ?? "no error")")
                    continuation.resume(returning: false)
                    return
                }
                let name = "\(index)-\(isVideo ? "video" : "picture").\(url.pathExtension)"
                let copy = folder.appending(path: name)
                do {
                    try FileManager.default.copyItem(at: url, to: copy)
                    SpikeLog.write(
                        """
                        share: item \(index + 1), \(isVideo ? "video" : "picture") \(url.pathExtension), \
                        \(SpikeFolder.megabytes(copy).short) MB in \((-start.timeIntervalSinceNow).short) s
                        """)
                    continuation.resume(returning: true)
                } catch {
                    SpikeLog.write("share: item \(index + 1) didn't copy: \(describe(error))")
                    continuation.resume(returning: false)
                }
            }
        }
    }

    /// Tries the identifier the extension's Info.plist doesn't list, then the one it does, and leaves one waiting.
    private func askForRefresh() async {
        let notListed = await submit(SpikeRefresh.notListedInExtension, note: "not in the extension's Info.plist")
        if notListed {
            // Out of the way for the next try. If it was refused, the app's own standing request may be waiting.
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: SpikeRefresh.notListedInExtension)
        }
        let listed = await submit(SpikeRefresh.listedInExtension, note: "in the extension's Info.plist")
        if !listed && notListed {
            _ = await submit(SpikeRefresh.notListedInExtension, note: "again, as only this one worked")
        }
        let waiting = await BGTaskScheduler.shared.pendingTaskRequests().count
        SpikeLog.write("share: \(waiting) refresh requests waiting")
    }

    private func submit(_ identifier: String, note: String) async -> Bool {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 60)
        do {
            if #available(iOS 27.0, *) {
                try await BGTaskScheduler.shared.submitTaskRequest(request)
            } else {
                try BGTaskScheduler.shared.submit(request)
            }
            SpikeLog.write("share: refresh accepted (\(note))")
            return true
        } catch {
            SpikeLog.write("share: refresh REFUSED (\(note)): \(describe(error))")
            return false
        }
    }
}

/// Domain and code only, as a description can hold a file's name.
private func describe(_ error: any Error) -> String {
    let error = error as NSError
    return "\(error.domain) \(error.code)"
}
