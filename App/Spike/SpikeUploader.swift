import BufferSnapCore
import Foundation
import Synchronization

/// Uploads a sample to Buffer, through a background session or an ordinary one, and logs how that went.
final class SpikeUploader: NSObject, URLSessionDataDelegate {
    static let sessionIdentifier = "me.southp.buffersnap.spike.uploads"
    @MainActor static let shared = SpikeUploader()

    /// Its own Keychain item, so the real app's sign-in stays as it is.
    let auth: OAuthAuthService
    private let client = GraphQLBufferClient(transport: URLSession.forBufferAPI())
    private let ordinary = URLSession(configuration: .ephemeral)
    private let replies = Mutex<[Int: Data]>([:])
    private let background = Mutex<URLSession?>(nil)

    @MainActor
    override private init() {
        auth = OAuthAuthService(
            web: SystemWebAuthenticator(),
            transport: URLSession.forOAuth(),
            store: KeychainSessionStore(service: "me.southp.buffersnap.spike-session")
        )
        super.init()
    }

    /// Connects to uploads an earlier launch started. Call it at every launch, or their replies are lost.
    @discardableResult
    func connect() -> URLSession {
        background.withLock { session in
            if let session {
                return session
            }
            let configuration = URLSessionConfiguration.background(withIdentifier: Self.sessionIdentifier)
            configuration.isDiscretionary = false
            configuration.sessionSendsLaunchEvents = true
            configuration.httpCookieStorage = nil
            let new = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
            session = new
            return new
        }
    }

    /// Returns once iOS has the file, not once it's uploaded.
    func startInBackgroundSession(_ sample: SpikeSample, why: String) async {
        do {
            let request = try await request(for: sample)
            let task = connect().uploadTask(with: request, fromFile: try sample.url())
            task.taskDescription = "\(sample.rawValue), \(why)|\(Date.now.timeIntervalSince1970)"
            task.resume()
            SpikeLog.write("upload: background session has the \(sample.rawValue) (\(why))")
        } catch {
            SpikeLog.write("upload: can't start the \(sample.rawValue) (\(why)): \(spikeDescription(of: error))")
        }
    }

    /// Returns once it's uploaded or failed.
    func uploadOrdinarily(_ sample: SpikeSample, why: String) async {
        let start = Date.now
        do {
            let request = try await request(for: sample)
            SpikeLog.write("upload: ordinary session starts the \(sample.rawValue) (\(why))")
            let (data, response) = try await ordinary.upload(for: request, fromFile: try sample.url())
            finish("ordinary session, \(sample.rawValue), \(why)", data: data, response: response, start: start)
        } catch {
            SpikeLog.write(
                """
                upload: ordinary session FAILED the \(sample.rawValue) (\(why)) after \
                \((-start.timeIntervalSinceNow).short) s: \(spikeDescription(of: error))
                """)
        }
    }

    private func request(for sample: SpikeSample) async throws -> URLRequest {
        let token = try await auth.validAccessToken()
        let organization = try await client.firstOrganizationID(accessToken: token)
        guard let url = URL(string: "https://uploads.buffer.com/uploads") else {
            throw URLError(.badURL)
        }
        let size = try sample.url().resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        let name = Data(sample.name.utf8).base64EncodedString()
        let owner = Data(organization.utf8).base64EncodedString()
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("1.0.0", forHTTPHeaderField: "Tus-Resumable")
        request.setValue("application/offset+octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue("\(size)", forHTTPHeaderField: "Upload-Length")
        request.setValue("filename \(name),organizationId \(owner)", forHTTPHeaderField: "Upload-Metadata")
        return request
    }

    private func finish(_ label: String, data: Data, response: URLResponse?, start: Date) {
        struct Asset: Decodable {
            let id: String
            let status: String
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        let asset = try? JSONDecoder().decode(Asset.self, from: data)
        var isSaved = false
        if let asset, let file = try? SpikeFolder.folder("assets").appending(path: UUID().uuidString) {
            isSaved = (try? Data(asset.id.utf8).write(to: file)) != nil
        }
        SpikeLog.write(
            """
            upload: DONE \(label): HTTP \(status), \(asset?.status ?? "no asset"), asset ID saved: \
            \(isSaved ? "yes" : "NO"), \((-start.timeIntervalSinceNow).short) s after it was started
            """)
    }

    // MARK: - The background session's delegate

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        replies.withLock { $0[dataTask.taskIdentifier, default: Data()].append(data) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
        guard let transaction = metrics.transactionMetrics.last, let sent = transaction.requestStartDate else {
            return
        }
        let (label, start) = Self.details(of: task)
        let sending = (transaction.requestEndDate ?? .now).timeIntervalSince(sent)
        SpikeLog.write(
            """
            upload: background session, \(label): iOS waited \(sent.timeIntervalSince(start).short) s, then sent it in \
            \(sending.short) s\(transaction.isCellular ? " over cellular" : "")
            """)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        let data = replies.withLock { $0.removeValue(forKey: task.taskIdentifier) } ?? Data()
        let (label, start) = Self.details(of: task)
        if let error {
            SpikeLog.write("upload: background session FAILED, \(label): \(spikeDescription(of: error))")
            return
        }
        finish("background session, \(label)", data: data, response: task.response, start: start)
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        SpikeLog.write("upload: iOS delivered everything the background session had")
    }

    private static func details(of task: URLSessionTask) -> (label: String, start: Date) {
        let parts = (task.taskDescription ?? "").split(separator: "|")
        let start = parts.last.flatMap { Double($0) }.map { Date(timeIntervalSince1970: $0) } ?? .now
        return (parts.first.map(String.init) ?? "unknown", start)
    }
}
