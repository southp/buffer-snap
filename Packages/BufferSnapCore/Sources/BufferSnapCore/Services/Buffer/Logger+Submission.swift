import Foundation
import OSLog

extension Logger {
    /// What the submission queue and the uploader do. Never log a token, a capture's text, a file's name, an asset ID
    /// or a message from Buffer through this.
    static let submission = Logger(subsystem: "me.southp.buffersnap", category: "submission")

    /// Logs the kind of `error` and no more of it, as it can hold a URL or a path.
    func report(_ error: any Error, _ what: String) {
        let type = String(describing: type(of: error))
        self.error("\(what, privacy: .public): \(type, privacy: .public) \((error as NSError).code, privacy: .public)")
    }
}
