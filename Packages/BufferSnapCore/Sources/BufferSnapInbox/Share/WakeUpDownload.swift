import Foundation
import OSLog
import Synchronization

/// The tiny download that starts the app after a share: `docs/decisions/164-wake-the-app-with-a-download.md`.
///
/// iOS does it by itself. If the extension is suspended or gone by the time it ends, iOS starts the app in the
/// background to hear about it. What's downloaded, and whether that worked, doesn't matter to anyone.
public enum WakeUpDownload {
    /// A file of our own with nothing in it, the same for everyone. Asking for it says nothing about the person or the
    /// share, and it has to stay that way: no query, and no name of anything.
    public static let address = "https://southp.github.io/buffer-snap/wake.txt"

    /// How long after a share it starts. If it ended while the extension still ran, iOS would tell the extension and
    /// not start the app (#170), and an extension runs for a second or two after its sheet closes.
    public static let delay: TimeInterval = 20

    /// What every session's identifier starts with. Each share has a session of its own, as two processes must never
    /// use one at once.
    private static let identifierPrefix = "me.southp.buffersnap.wake-up."

    /// Whether iOS started the app for one of these, going by the session's identifier.
    @Sendable
    public static func matches(_ identifier: String) -> Bool {
        identifier.hasPrefix(identifierPrefix)
    }

    /// A name for a new session. It stays on the iPhone.
    package static func newIdentifier() -> String {
        "\(identifierPrefix)\(UUID().uuidString)"
    }

    /// The session in the extension and, with the same `identifier`, in the app that iOS starts. It keeps nothing, and
    /// tells the site as little as it can.
    public static func configuration(identifier: String) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.background(withIdentifier: identifier)
        // Where iOS puts the download. Without it, an extension gets none.
        configuration.sharedContainerIdentifier = SharedStorage.groupID
        configuration.sessionSendsLaunchEvents = true
        // When it's asked to, not when iOS finds it convenient.
        configuration.isDiscretionary = false
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        // A copy from a cache would be over at once.
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        // In place of iOS's version and the languages someone reads.
        configuration.httpAdditionalHeaders = ["User-Agent": "BufSnap", "Accept-Language": "en"]
        // Offline, it waits for a connection. After a day the app has most likely run anyway.
        configuration.timeoutIntervalForResource = 24 * 60 * 60
        return configuration
    }

    /// In the extension: hands the download to iOS, to start no sooner than `date`. It doesn't wait for anything, and
    /// nobody needs to know if it fails.
    package static func start(noSoonerThan date: Date) {
        start(noSoonerThan: date, configuration: configuration(identifier: newIdentifier()))
    }

    package static func start(noSoonerThan date: Date, configuration: URLSessionConfiguration) {
        guard let url = URL(string: address) else {
            return
        }
        let task = WakeUpSession().connect(configuration).downloadTask(with: url)
        task.earliestBeginDate = date
        task.resume()
    }

    /// In the app, once iOS has started it for the session with `identifier`: hears the end of it and lets go of the
    /// session, so that iOS does too. Gives up after `limit`, as nothing depends on it.
    public static func finish(_ identifier: String, within limit: Duration = .seconds(5)) async {
        await finish(configuration(identifier: identifier), within: limit)
    }

    package static func finish(_ configuration: URLSessionConfiguration, within limit: Duration) async {
        let delegate = WakeUpSession()
        let session = delegate.connect(configuration)
        await withTaskGroup { group in
            group.addTask { await delegate.waitUntilToldEverything() }
            group.addTask { try? await Task.sleep(for: limit) }
            await group.next()
            group.cancelAll()
        }
        session.finishTasksAndInvalidate()
    }
}

/// Asks for the app to be started after each share, but not once for every one of several in a row.
public final class WakeUpDownloads: Sendable {
    /// When the last one starts.
    private let lastStart = Mutex<Date?>(nil)
    private let start: @Sendable (Date) -> Void

    public convenience init() {
        self.init(start: { WakeUpDownload.start(noSoonerThan: $0) })
    }

    /// `start` hands a download to iOS that starts no sooner than the date it gets.
    public init(start: @escaping @Sendable (Date) -> Void) {
        self.start = start
    }

    /// There's something in the inbox at `date`. Ask again when the sheet closes: if it stayed open for long, the first
    /// download may have ended with the extension still running.
    public func ask(at date: Date) {
        let newStart: Date? = lastStart.withLock { lastStart in
            if let lastStart {
                let wait = lastStart.timeIntervalSince(date)
                // That one still starts late enough for the extension to be suspended by then, and the app takes in
                // everything that's there. A longer wait than there can be means that the clock was set back.
                if wait > WakeUpDownload.delay / 2, wait <= WakeUpDownload.delay {
                    return nil
                }
            }
            lastStart = date.addingTimeInterval(WakeUpDownload.delay)
            return lastStart
        }
        if let newStart {
            start(newStart)
        }
    }
}

/// Listens to one session. It has no `urlSession(_:task:willBeginDelayedRequest:)` on purpose: iOS would have to run
/// the extension to ask it.
private final class WakeUpSession: NSObject, URLSessionDownloadDelegate {
    private let everythingTold = AsyncStream<Void>.makeStream()

    /// The session keeps this object until it's invalidated.
    func connect(_ configuration: URLSessionConfiguration) -> URLSession {
        URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }

    func waitUntilToldEverything() async {
        for await _ in everythingTold.stream {
            return
        }
    }

    /// Nothing needs the file, and iOS deletes it.
    func urlSession(
        _ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL
    ) {}

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let code = (error as? URLError)?.code.rawValue ?? 0
        Logger.media.info("A share's wake-up download ended: \(code, privacy: .public)")
        // Here in the extension too, if it still runs: nothing more comes of this one.
        session.finishTasksAndInvalidate()
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        everythingTold.continuation.yield()
    }

    func urlSession(_ session: URLSession, didBecomeInvalidWithError error: (any Error)?) {
        everythingTold.continuation.yield()
    }
}
