import Foundation
import Synchronization

/// A `MediaInbox` that keeps nothing on disk, for tests, previews and the mocked app. A copied "file" is the original
/// it was given, and one made from data is only a name.
public actor InMemoryMediaInbox: MediaInbox {
    private var writers: [InMemoryMediaInboxWriter] = []

    public init() {}

    public func start(from source: MediaSource, at date: Date) -> any MediaInboxWriter {
        let writer = InMemoryMediaInboxWriter(
            info: InboxEntryInfo(id: UUID(), source: source, startedAt: date, completedAt: nil))
        writers.append(writer)
        return writer
    }

    /// With no process to outlive, only what's complete is ever ready.
    public func closeReady(at now: Date) -> [InboxEntry] {
        writers.compactMap { $0.closeIfReady(at: now) }.sorted { $0.capturedAt < $1.capturedAt }
    }

    public func remove(_ id: InboxEntry.ID) {
        writers.removeAll { $0.id == id }
    }
}

private final class InMemoryMediaInboxWriter: MediaInboxWriter {
    private struct State {
        var info: InboxEntryInfo
        var files: [InboxFile] = []
        var lastNumber = 0
    }

    let id: InboxEntry.ID
    private let state: Mutex<State>

    init(info: InboxEntryInfo) {
        id = info.id
        state = Mutex(State(info: info))
    }

    func add(copying url: URL) throws -> InboxFile {
        try add(url, fileExtension: url.pathExtension)
    }

    func add(_ data: Data, fileExtension: String) throws -> InboxFile {
        try add(nil, fileExtension: fileExtension)
    }

    func remove(_ file: InboxFile) throws {
        try withOpenState { state in
            state.files.removeAll { $0.id == file.id }
        }
    }

    func complete(at date: Date) throws {
        try withOpenState { state in
            state.info.completedAt = date
        }
    }

    func closeIfReady(at now: Date) -> InboxEntry? {
        state.withLock { state in
            state.info.isReady(at: now, isOurs: true) ? state.info.entry(files: state.files) : nil
        }
    }

    private func add(_ url: URL?, fileExtension: String) throws -> InboxFile {
        guard CaptureMedia.Kind(fileExtension: fileExtension) != nil else {
            throw MediaStoreError.unsupportedType
        }
        return try withOpenState { state in
            state.lastNumber += 1
            let name = "\(state.lastNumber).\(fileExtension)"
            let file = InboxFile(id: name, url: url ?? URL(filePath: "/\(id.uuidString)/\(name)"))
            state.files.append(file)
            return file
        }
    }

    private func withOpenState<Result: Sendable>(_ body: (inout State) throws -> Result) throws -> Result {
        try state.withLock { state in
            guard state.info.completedAt == nil else {
                throw MediaInboxError.closed
            }
            return try body(&state)
        }
    }
}
