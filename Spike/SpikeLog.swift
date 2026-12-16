import Foundation
import Network
import Synchronization
import os

/// Throwaway code for #170. One log in the App Group that the app and the share extension both append to. It never
/// holds tokens, asset IDs, URLs or file names.
enum SpikeLog {
    /// Set by the app, which knows. The extension has no such state.
    static let state = Mutex("starting")

    private static let monitor: NWPathMonitor = {
        let monitor = NWPathMonitor()
        monitor.start(queue: DispatchQueue(label: "spike.network"))
        return monitor
    }()

    private static let process = Bundle.main.bundleURL.pathExtension == "appex" ? "share" : "app"

    static func write(_ text: String) {
        let now = Date.now
        let clock = now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true))
        let time = "\(clock)Z"
        let current = process == "share" ? "-" : state.withLock { $0 }
        let free = os_proc_available_memory() / 1_000_000
        append("\(time) | \(process) | \(current) | \(network) | \(free) MB free | \(text)\n")
    }

    static func text() -> String {
        guard let url = SpikeFolder.log, let data = try? Data(contentsOf: url) else {
            return ""
        }
        return String(bytes: data, encoding: .utf8) ?? ""
    }

    private static var network: String {
        let path = monitor.currentPath
        guard path.status == .satisfied else {
            return "offline?"
        }
        return path.usesInterfaceType(.wifi) ? "wifi" : path.usesInterfaceType(.cellular) ? "cellular" : "other"
    }

    /// `O_APPEND`, so two processes can't overwrite each other's lines.
    private static func append(_ line: String) {
        guard let path = SpikeFolder.log?.path(percentEncoded: false) else {
            return
        }
        let file = open(path, O_WRONLY | O_CREAT | O_APPEND, 0o644)
        guard file >= 0 else {
            return
        }
        let data = Data(line.utf8)
        _ = data.withUnsafeBytes { Darwin.write(file, $0.baseAddress, $0.count) }
        close(file)
    }
}

/// Where the spike keeps its files in the App Group. Deleting this folder removes every trace but the sign-in.
enum SpikeFolder {
    static let root: URL? = {
        let group = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: "group.me.southp.buffersnap")
        guard let root = group?.appending(path: "spike-170", directoryHint: .isDirectory) else {
            return nil
        }
        // Readable on a locked iPhone, as background wake-ups happen there.
        try? FileManager.default.createDirectory(
            at: root, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        return root
    }()

    static var log: URL? {
        root?.appending(path: "log.txt")
    }

    /// A subfolder, created if needed.
    static func folder(_ name: String) throws -> URL {
        guard let root else {
            throw CocoaError(.fileNoSuchFile)
        }
        let url = root.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func megabytes(_ url: URL) -> Double {
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        return Double(size) / 1_000_000
    }
}

/// The two background refresh identifiers. The app's Info.plist lists both, and the extension's only the second.
enum SpikeRefresh {
    static let notListedInExtension = "me.southp.buffersnap.submit"
    static let listedInExtension = "me.southp.buffersnap.spike"
}

extension Double {
    /// One decimal, for the log.
    var short: String {
        formatted(.number.precision(.fractionLength(1)).grouping(.never))
    }
}
