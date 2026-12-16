import Foundation

/// A tiny download the share extension starts, so that iOS starts the app when it finishes. Each share gets its own
/// session, whose identifier says when it was shared and which kind it is. The extension and the app both use this, and
/// the log's second column says which of them heard that it finished.
final class SpikeWakeTransfer: NSObject, URLSessionDownloadDelegate {
    enum Kind: String, CaseIterable {
        /// Starts as soon as iOS likes.
        case now
        /// Starts no sooner than the end of a 5-minute batching window.
        case later
    }

    static let window: TimeInterval = 300
    private static let prefix = "me.southp.buffersnap.spike.wake."

    let kind: Kind
    let shared: Date
    private let events: AsyncStream<Void>
    private let eventsDelivered: AsyncStream<Void>.Continuation

    init(_ kind: Kind, shared: Date) {
        self.kind = kind
        self.shared = shared
        (events, eventsDelivered) = AsyncStream.makeStream()
        super.init()
    }

    /// The transfer behind a session identifier iOS handed to the app, or `nil` if it's some other session.
    convenience init?(identifier: String) {
        guard identifier.hasPrefix(Self.prefix) else {
            return nil
        }
        let parts = identifier.dropFirst(Self.prefix.count).split(separator: "-")
        guard parts.count == 2, let kind = Kind(rawValue: String(parts[0])), let time = Double(parts[1]) else {
            return nil
        }
        self.init(kind, shared: Date(timeIntervalSince1970: time / 1000))
    }

    static func matches(_ identifier: String) -> Bool {
        identifier.hasPrefix(prefix)
    }

    /// In the extension: hands the transfer to iOS, which runs it in its own process.
    func start() {
        guard let page = URL(string: "https://southp.github.io/buffer-snap/support/") else {
            return
        }
        let task = connect().downloadTask(with: page)
        if kind == .later {
            task.earliestBeginDate = shared.addingTimeInterval(Self.window)
        }
        task.resume()
        SpikeLog.write("share: transfer (\(kind.rawValue)) handed to iOS. The app hears of it only if iOS wakes it")
    }

    /// In the app: connects to the finished session and waits for what iOS has to say about it.
    func receive() async {
        let session = connect()
        await withTaskGroup(of: Void.self) { group in
            group.addTask { [events] in
                for await _ in events {
                    return
                }
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(10))
                if !Task.isCancelled {
                    SpikeLog.write("transfer (\(self.kind.rawValue)): nothing from iOS after 10 s")
                }
            }
            await group.next()
            group.cancelAll()
        }
        session.finishTasksAndInvalidate()
    }

    private func connect() -> URLSession {
        let identifier = "\(Self.prefix)\(kind.rawValue)-\(Int(shared.timeIntervalSince1970 * 1000))"
        let configuration = URLSessionConfiguration.background(withIdentifier: identifier)
        configuration.sharedContainerIdentifier = "group.me.southp.buffersnap"
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = true
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }

    private func sinceShare(_ date: Date) -> String {
        "\(date.timeIntervalSince(shared).short) s after the share"
    }

    // MARK: - URLSessionDownloadDelegate

    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL
    ) {
        // Nothing needs the page itself. iOS deletes it.
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let transaction = metrics.transactionMetrics.last, let start = transaction.requestStartDate,
            let end = transaction.responseEndDate
        else {
            SpikeLog.write("transfer (\(kind.rawValue)): no times from iOS")
            return
        }
        SpikeLog.write(
            """
            transfer (\(kind.rawValue)): ran from \(start.timeIntervalSince(shared).short) to \(sinceShare(end))\
            \(transaction.isCellular ? ", over cellular" : "")
            """)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let error = error.map { $0 as NSError }
        let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
        let result = error.map { "FAILED: \($0.domain) \($0.code)" } ?? "finished, HTTP \(status)"
        SpikeLog.write("transfer (\(kind.rawValue)): \(result), heard \(sinceShare(.now))")
        if Bundle.main.bundleURL.pathExtension == "appex" {
            SpikeLog.write("share: STILL ALIVE when the transfer finished, so iOS may not wake the app")
        }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        eventsDelivered.yield()
    }
}

/// Choices made in the app that the extension has to know, as empty files in the App Group.
enum SpikeOption: String {
    case alsoTransfersLater = "also-later"
    /// iOS only starts the app if the extension is gone, and it may keep one in memory after it closes.
    case extensionQuits = "extension-quits"

    var isOn: Bool {
        flag.map { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) } ?? false
    }

    func set(_ isOn: Bool) {
        guard let flag else {
            return
        }
        if isOn {
            try? Data().write(to: flag)
        } else {
            try? FileManager.default.removeItem(at: flag)
        }
    }

    private var flag: URL? {
        SpikeFolder.root?.appending(path: rawValue)
    }
}

/// What can make iOS slow to wake an app.
func spikePowerNote() -> String {
    ProcessInfo.processInfo.isLowPowerModeEnabled ? "Low Power Mode ON" : "Low Power Mode off"
}
