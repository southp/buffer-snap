import Foundation
import OSLog
import Synchronization

/// A `MediaInbox` in one folder of the App Group container, which the share extension and the app both reach:
/// `docs/decisions/171-media-inbox.md`.
///
/// Each entry is a folder named after its ID, and what can happen to it is a rename, which either process sees whole or
/// not at all:
///
/// | Folder | What it is |
/// |---|---|
/// | `<ID>` | Being written, or complete: `entry.json` says which |
/// | `<ID>.closed` | The app is taking it in. The writer's paths lead nowhere now, so its files can't change |
/// | `<ID>.done` | Its captures are saved. Only its deletion is left |
public actor FileMediaInbox: MediaInbox {
    private enum Stage: String {
        case open = ""
        case closed
        case done
    }

    /// Entries this process started. After a relaunch there are none, so an unfinished camera session is an old one.
    private var ours: Set<InboxEntry.ID> = []
    private let directory: URL

    /// `directory` doesn't have to exist yet: `SharedStorage.mediaInboxURL()`.
    public init(directory: URL) {
        self.directory = directory
    }

    public func start(from source: MediaSource, at date: Date) throws -> any MediaInboxWriter {
        let info = InboxEntryInfo(id: UUID(), source: source, startedAt: date, completedAt: nil)
        let attributes: [FileAttributeKey: Any] = [.protectionKey: FileMediaStore.protection]
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: attributes)
        // Made elsewhere and moved in, so an entry in the inbox always says what it is. If this process dies in
        // between, iOS empties the temporary folder by itself.
        let draft = FileManager.default.temporaryDirectory.appending(path: "Inbox-\(info.id.uuidString)")
        try FileManager.default.createDirectory(
            at: draft, withIntermediateDirectories: true, attributes: attributes)
        let folder = folder(of: info.id, .open)
        do {
            try InboxFolder(url: draft).write(info)
            try FileManager.default.moveItem(at: draft, to: folder)
        } catch {
            try? FileManager.default.removeItem(at: draft)
            throw error
        }
        ours.insert(info.id)
        return FileMediaInboxWriter(folder: InboxFolder(url: folder), info: info)
    }

    public func closeReady(at now: Date) throws -> [InboxEntry] {
        var entries: [InboxEntry] = []
        for name in try folderNames() {
            guard let (id, stage) = Self.parse(name) else {
                continue
            }
            do {
                if let entry = try closeIfReady(id, stage, at: now) {
                    entries.append(entry)
                }
            } catch {
                // It stays where it is for the next try, and doesn't hold up the others.
                Logger.media.error(
                    "Can't read an inbox entry: \(String(describing: type(of: error)), privacy: .public)")
            }
        }
        return entries.sorted { $0.capturedAt < $1.capturedAt }
    }

    public func remove(_ id: InboxEntry.ID) throws {
        let done = folder(of: id, .done)
        do {
            // Deleting takes a step per file, and half an entry would look like a smaller one. This is one step.
            try FileManager.default.moveItem(at: folder(of: id, .closed), to: done)
        } catch CocoaError.fileNoSuchFile {
            return
        }
        ours.remove(id)
        // If this fails, the next `closeReady(at:)` tries again.
        try? FileManager.default.removeItem(at: done)
    }

    private func closeIfReady(_ id: InboxEntry.ID, _ stage: Stage, at now: Date) throws -> InboxEntry? {
        switch stage {
        case .done:
            try FileManager.default.removeItem(at: folder(of: id, .done))
            return nil
        case .open:
            let info = try InboxFolder(url: folder(of: id, .open)).info()
            guard info.isReady(at: now, isOurs: ours.contains(id)) else {
                return nil
            }
            try FileManager.default.moveItem(at: folder(of: id, .open), to: folder(of: id, .closed))
        case .closed:
            break
        }
        // Read only now that nothing can change it, so that each try finds the same.
        let closed = InboxFolder(url: folder(of: id, .closed))
        return try closed.info().entry(files: closed.files())
    }

    private func folderNames() throws -> [String] {
        do {
            return try FileManager.default.contentsOfDirectory(atPath: directory.path(percentEncoded: false))
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
    }

    private func folder(of id: InboxEntry.ID, _ stage: Stage) -> URL {
        let name = stage == .open ? id.uuidString : "\(id.uuidString).\(stage.rawValue)"
        return directory.appending(path: name, directoryHint: .isDirectory)
    }

    private static func parse(_ name: String) -> (InboxEntry.ID, Stage)? {
        let url = URL(filePath: name)
        guard
            let id = UUID(uuidString: url.deletingPathExtension().lastPathComponent),
            let stage = Stage(rawValue: url.pathExtension)
        else {
            return nil
        }
        return (id, stage)
    }
}

/// Writes one entry of a `FileMediaInbox`. Each file is written under another name and renamed once it's whole, so a
/// crash at any moment leaves only whole files to take in.
private final class FileMediaInboxWriter: MediaInboxWriter {
    private struct State {
        var info: InboxEntryInfo
        var lastNumber = 0
    }

    private let folder: InboxFolder
    /// Held while a file is written, so completing waits for the ones on their way.
    private let state: Mutex<State>

    init(folder: InboxFolder, info: InboxEntryInfo) {
        self.folder = folder
        state = Mutex(State(info: info))
    }

    func add(copying url: URL) throws -> InboxFile {
        try add(fileExtension: url.pathExtension) { partial in
            // On the same volume this is a clone, so it takes no time and no space, even for a long video.
            try FileManager.default.copyItem(at: url, to: partial)
        }
    }

    func add(_ data: Data, fileExtension: String) throws -> InboxFile {
        try add(fileExtension: fileExtension) { partial in
            try data.write(to: partial)
        }
    }

    func remove(_ file: InboxFile) throws {
        try state.withLock { state in
            guard state.info.completedAt == nil else {
                throw MediaInboxError.closed
            }
            do {
                try FileManager.default.removeItem(at: folder.fileURL(file.id))
            } catch CocoaError.fileNoSuchFile {
                return
            }
        }
    }

    func complete(at date: Date) throws {
        try state.withLock { state in
            guard state.info.completedAt == nil else {
                throw MediaInboxError.closed
            }
            var info = state.info
            info.completedAt = date
            try folder.write(info)
            state.info = info
        }
    }

    private func add(fileExtension: String, write: (URL) throws -> Void) throws -> InboxFile {
        let fileExtension = fileExtension.lowercased()
        guard CaptureMedia.Kind(fileExtension: fileExtension) != nil else {
            throw MediaStoreError.unsupportedType
        }
        return try state.withLock { state in
            guard state.info.completedAt == nil else {
                throw MediaInboxError.closed
            }
            state.lastNumber += 1
            let name = "\(state.lastNumber).\(fileExtension)"
            let file = folder.fileURL(name)
            let partial = folder.fileURL("\(name).\(InboxFolder.partialExtension)")
            do {
                try write(partial)
                // A copy keeps its original's protection, which may not let a background refresh read it.
                try FileManager.default.setAttributes(
                    [.protectionKey: FileMediaStore.protection],
                    ofItemAtPath: partial.path(percentEncoded: false)
                )
                try FileManager.default.moveItem(at: partial, to: file)
                // The app may have closed the entry during that rename, which then still works, but can come after the
                // app has listed the files. If the file is here now, the entry was still open once it was whole, so
                // the app is sure to see it.
                guard FileManager.default.fileExists(atPath: file.path(percentEncoded: false)) else {
                    throw MediaInboxError.closed
                }
            } catch {
                try? FileManager.default.removeItem(at: partial)
                throw error
            }
            return InboxFile(id: name, url: file)
        }
    }
}

/// What's in an entry's folder: `entry.json`, and the files as `1.jpg`, `2.mov` and so on, in the order they came.
private struct InboxFolder {
    static let partialExtension = "partial"

    let url: URL

    func fileURL(_ name: String) -> URL {
        url.appending(path: name, directoryHint: .notDirectory)
    }

    func info() throws -> InboxEntryInfo {
        try JSONDecoder().decode(InboxEntryInfo.self, from: Data(contentsOf: fileURL("entry.json")))
    }

    func write(_ info: InboxEntryInfo) throws {
        try JSONEncoder().encode(info).write(
            to: fileURL("entry.json"),
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }

    /// The whole files. Anything that isn't a number and a media type is left out, such as a file that's half written.
    func files() throws -> [InboxFile] {
        let names = try FileManager.default.contentsOfDirectory(atPath: url.path(percentEncoded: false))
        let numbered = names.compactMap { name -> (number: Int, name: String)? in
            let file = URL(filePath: name)
            guard
                let number = Int(file.deletingPathExtension().lastPathComponent),
                CaptureMedia.Kind(fileExtension: file.pathExtension) != nil
            else {
                return nil
            }
            return (number, name)
        }
        return numbered.sorted { $0.number < $1.number }.map { InboxFile(id: $0.name, url: fileURL($0.name)) }
    }
}
