import Foundation

/// Buffer's upload service: the request that sends one whole file, and what its answers mean.
/// https://developers.buffer.com/guides/hosting-media.md
enum BufferUpload {
    private static let endpoint: URL = {
        guard let url = URL(string: "https://uploads.buffer.com/uploads") else {
            preconditionFailure("Not a URL: the upload endpoint")
        }
        return url
    }()

    /// The request for `media`, without its body. Buffer goes by the file name to tell what the file is, so it gets the
    /// extension of the real format, and a name that says nothing else.
    static func request(for media: PreparedMedia, organizationID: String, accessToken: String) -> URLRequest {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("1.0.0", forHTTPHeaderField: "Tus-Resumable")
        request.setValue("application/offset+octet-stream", forHTTPHeaderField: "Content-Type")
        request.setValue(String(media.byteCount), forHTTPHeaderField: "Upload-Length")
        let fileName = "media.\(media.url.pathExtension.lowercased())"
        let metadata = "filename \(base64(fileName)),organizationId \(base64(organizationID))"
        request.setValue(metadata, forHTTPHeaderField: "Upload-Metadata")
        return request
    }

    private static func base64(_ string: String) -> String {
        Data(string.utf8).base64EncodedString()
    }
}

/// What an answer from Buffer's upload service means for the file.
enum UploadAnswer: Equatable {
    case uploaded(assetID: String)
    /// Buffer didn't accept the token.
    case unauthorized
    /// The sign-in is from before BufSnap asked for uploads, or someone turned that down on Buffer's page.
    case needsNewSignIn
    case rateLimited(retryAfter: TimeInterval?)
    /// An error that may pass, so the file goes again, a few times: `UploadWaits.serverFailed(_:at:)`.
    case serverTrouble
    /// Asking again the same way won't change it.
    case refused(Capture.Failure)

    init(_ response: UploadResponse) {
        switch response.status {
        case 200..<300:
            let asset = try? JSONDecoder().decode(Asset.self, from: response.body)
            self = asset.map { .uploaded(assetID: $0.id) } ?? .serverTrouble
        case 401:
            self = .unauthorized
        case 403:
            let challenge = response.header("WWW-Authenticate")?.lowercased() ?? ""
            let namesTheScope = challenge.contains("assets:write") || challenge.contains("insufficient_scope")
            self = namesTheScope ? .needsNewSignIn : .refused(.refused)
        case 413, 415, 422:
            self = .refused(.refusedMedia)
        case 429:
            let seconds = response.header("Retry-After").flatMap(Double.init) ?? 0
            self = .rateLimited(retryAfter: seconds > 0 ? seconds : nil)
        case 408, 500...:
            self = .serverTrouble
        default:
            self = .refused(.refused)
        }
    }

    private struct Asset: Decodable {
        let id: String
    }
}
