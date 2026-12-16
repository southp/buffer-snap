import Foundation
import OSLog
import Synchronization

/// The `UploadSession` on a real `URLSession`.
///
/// **There must never be two on one background identifier**, as iOS then tells only one of them what happened.
/// `BufferSnapApp` makes the one there is, at launch.
public final class URLSessionUploads: NSObject, UploadSession {
    private struct State {
        var session: URLSession?
        weak var events: (any UploadSessionEvents)?
        /// What came back so far, by task.
        var bodies: [Int: Data] = [:]
    }

    private let configuration: URLSessionConfiguration
    private let state = Mutex(State())

    /// `configuration` is `.backgroundUploads()`, or one that a test can answer.
    public init(configuration: URLSessionConfiguration) {
        self.configuration = configuration
    }

    public func connect(to events: any UploadSessionEvents) {
        state.withLock { state in
            state.events = events
            state.session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        }
    }

    public func uploadsUnderWay() async -> Set<UUID> {
        Set(await tasks().compactMap(\.uploadID))
    }

    public func start(_ upload: UploadRequest) throws {
        // `URLSession` ends the app, rather than throw, if the file isn't there.
        guard let session, FileManager.default.isReadableFile(atPath: upload.file.path(percentEncoded: false)) else {
            throw URLError(.cannotOpenFile)
        }
        let task = session.uploadTask(with: upload.request, fromFile: upload.file)
        // All that lasts over a relaunch, besides the request.
        task.taskDescription = upload.id.uuidString
        task.resume()
    }

    public func cancel(_ id: UUID) async {
        for task in await tasks() where task.uploadID == id {
            task.cancel()
        }
    }

    private var session: URLSession? {
        state.withLock { $0.session }
    }

    private func tasks() async -> [URLSessionTask] {
        await session?.allTasks ?? []
    }
}

// MARK: - What iOS tells

extension URLSessionUploads: URLSessionDataDelegate {
    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        state.withLock { $0.bodies[dataTask.taskIdentifier, default: Data()].append(data) }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let (body, events) = state.withLock { state in
            (state.bodies.removeValue(forKey: task.taskIdentifier) ?? Data(), state.events)
        }
        guard let id = task.uploadID, let events else {
            return
        }
        events.uploadEnded(id, Self.result(of: task, body: body, error: error))
    }

    public func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        state.withLock { $0.events }?.everythingWasTold()
    }

    /// Only an ordinary session asks. A background one follows every redirect: see `result(of:body:error:)`.
    public func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }

    /// What a background session got from another address than it was sent to isn't Buffer's answer. It counts as the
    /// redirect itself, which is what an ordinary session that follows none gets.
    private static let redirected = Result<UploadResponse, URLError>.success(UploadResponse(status: 307))

    private static func result(
        of task: URLSessionTask,
        body: Data,
        error: (any Error)?
    ) -> Result<UploadResponse, URLError> {
        if let error {
            let code = (error as? URLError)?.code ?? .unknown
            if code == .httpTooManyRedirects {
                return redirected
            }
            Logger.submission.notice("An upload ended without an answer: \(code.rawValue, privacy: .public)")
            return .failure(URLError(code))
        }
        guard let response = task.response as? HTTPURLResponse else {
            return .failure(URLError(.badServerResponse))
        }
        guard response.url == task.originalRequest?.url else {
            Logger.submission.error("An upload was redirected")
            return redirected
        }
        let headers = response.allHeaderFields.reduce(into: [String: String]()) { headers, field in
            headers["\(field.key)"] = "\(field.value)"
        }
        return .success(UploadResponse(status: response.statusCode, headers: headers, body: body))
    }
}

extension URLSessionTask {
    fileprivate var uploadID: UUID? {
        taskDescription.flatMap(UUID.init(uuidString:))
    }
}

extension URLSessionConfiguration {
    /// Also what iOS names when it starts the app for an upload that ended, in `BufferSnapApp`'s `.backgroundTask`.
    public static let uploadsIdentifier = "me.southp.buffersnap.uploads"

    /// Uploads that iOS does by itself, also with the app suspended or gone, and wakes the app for:
    /// `docs/decisions/161-background-uploads.md`. No cookies and no cache.
    public static func backgroundUploads() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.background(withIdentifier: uploadsIdentifier)
        // Now, not when iOS finds it convenient.
        configuration.isDiscretionary = false
        configuration.sessionSendsLaunchEvents = true
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCache = nil
        // Buffer answers a large video only once it has made its thumbnail, and giving up before that sends it again.
        configuration.timeoutIntervalForRequest = 120
        // It waits for a connection by itself. By then the token is long expired, so a fresh try is better.
        configuration.timeoutIntervalForResource = 24 * 60 * 60
        return configuration
    }
}
