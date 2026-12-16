import Foundation

/// What `BackgroundUploadTransport` knows about its uploads, in one small file each, so that a relaunch finds it again.
///
/// An answer holds an asset ID and links to the picture. So the files are readable only after the first unlock and stay
/// out of backups, like the copies they're about, and each goes once its answer is dealt with. They never hold a token.
public struct UploadRecords: Sendable {
    enum Record: Codable, Equatable {
        case underWay
        case answered(UploadResponse)
        /// No answer came. `code` is a `URLError`'s.
        case failed(code: Int)
    }

    /// The folder the files are in, each named after its upload's ID. Nothing else goes in it.
    public let directory: URL

    public init(
        directory: URL = .applicationSupportDirectory.appending(path: "Uploads", directoryHint: .isDirectory)
    ) {
        self.directory = directory
    }

    /// Every record there is. One that can't be read counts as under way: then its upload is looked for, and if it's
    /// gone too, the file just goes again.
    func all() -> [UUID: Record] {
        let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        return (files ?? []).reduce(into: [:]) { records, file in
            if let id = UUID(uuidString: file.lastPathComponent) {
                let record = try? JSONDecoder().decode(Record.self, from: Data(contentsOf: file))
                records[id] = record ?? .underWay
            }
        }
    }

    func save(_ record: Record, for id: UUID) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var folder = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        let options: Data.WritingOptions = [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        try JSONEncoder().encode(record).write(to: file(for: id), options: options)
    }

    func remove(_ id: UUID) {
        try? FileManager.default.removeItem(at: file(for: id))
    }

    private func file(for id: UUID) -> URL {
        directory.appending(path: id.uuidString, directoryHint: .notDirectory)
    }
}
