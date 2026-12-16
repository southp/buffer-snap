import Foundation
import OSLog

/// A `CaptureStore` that deletes the pictures' and videos' files that no capture needs any more:
/// `docs/decisions/159-media-files.md`.
///
/// There's one clean-up, which compares the files with the captures, rather than each way of removing a capture
/// deleting files itself. It runs after anything that can leave one behind: a delete, a clear, and a send, which also
/// trims the oldest sent captures. `cleanUp()` at launch covers a crash between a capture's change and its files'.
public struct MediaCleaningCaptureStore: CaptureStore {
    private let base: any CaptureStore
    private let media: any MediaStore

    public init(base: any CaptureStore, media: any MediaStore) {
        self.base = base
        self.media = media
    }

    public func all() async throws -> [Capture] {
        try await base.all()
    }

    public func add(_ captures: [Capture]) async throws {
        try await base.add(captures)
        let files = captures.flatMap { $0.media ?? [] }
        if !files.isEmpty {
            await media.claim(files)
        }
    }

    public func delete(id: Capture.ID) async throws {
        try await base.delete(id: id)
        await cleanUp()
    }

    public func deleteSubmitted() async throws {
        try await base.deleteSubmitted()
        await cleanUp()
    }

    public func setStatus(_ status: Capture.Status, failure: Capture.Failure?, ids: Set<Capture.ID>) async throws {
        try await base.setStatus(status, failure: failure, ids: ids)
        if status == .submitted {
            await cleanUp()
        }
    }

    public func assignBatches(_ batchIDs: [Capture.ID: Capture.BatchID]) async throws {
        try await base.assignBatches(batchIDs)
    }

    public func record(_ change: UploadChange) async throws -> Bool {
        try await base.record(change)
    }

    /// Deletes every file that no capture needs. A sent capture needs only its thumbnails, as Buffer has the rest.
    ///
    /// It never throws: whatever the caller did to the captures is done, and files left behind cost only space until
    /// the next clean-up. If the captures can't be read, it deletes nothing, as any file might be one that hasn't gone.
    public func cleanUp() async {
        do {
            // Files first, captures second: a capture saved in between has files that aren't on this list, or is
            // already among the captures. The other way round, its files could look like nobody's.
            let files = try await media.claimedFileNames()
            guard !files.isEmpty else {
                return
            }
            let needed = Set(try await base.all().flatMap(\.neededFileNames))
            let unneeded = files.subtracting(needed)
            guard !unneeded.isEmpty else {
                return
            }
            try await media.remove(unneeded)
            Logger.media.info("Deleted \(unneeded.count, privacy: .public) files no capture needs")
        } catch {
            Logger.media.error("Can't clean up the files: \(String(describing: type(of: error)), privacy: .public)")
        }
    }
}

extension Capture {
    /// The files it can't do without: everything until it's in Buffer, and then only what the list shows.
    fileprivate var neededFileNames: [String] {
        (media ?? []).flatMap { status == .submitted ? [$0.thumbnailFileName] : $0.fileNames }
    }
}
