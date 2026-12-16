import Foundation
import OSLog

/// Makes captures of what's waiting in the inbox, each whole file exactly once: `docs/decisions/171-media-inbox.md`.
///
/// For each entry it copies the files to the media store, saves the captures in one write, and only then deletes the
/// entry. A crash before the write leaves nothing but copies that the clean-up takes, so the next try starts over. A
/// crash after it leaves the entry, and the next try sees from the captures' IDs that they're saved.
///
/// There's one of these, in the app's process, and it works on one pass at a time, however many ask.
public actor MediaIntake {
    private let inbox: any MediaInbox
    private let captures: MediaCleaningCaptureStore
    private let media: any MediaStore
    private let now: @Sendable () -> Date

    private var lastPass: Task<Bool, Never>?
    /// Saved, but their entry couldn't be deleted. Someone may delete the captures before that works, and then the
    /// store can't tell any more that they were there.
    private var savedButNotRemoved: Set<Capture.ID> = []

    /// `captures` is the app's one store, with the clean-up in front, as that has to know which files are in use.
    public init(
        inbox: any MediaInbox,
        captures: MediaCleaningCaptureStore,
        media: any MediaStore,
        now: @escaping @Sendable () -> Date = { .now }
    ) {
        self.inbox = inbox
        self.captures = captures
        self.media = media
        self.now = now
    }

    /// Takes in everything that's ready, and says whether that made any captures. Whatever was complete when this was
    /// called is in the store once it returns, unless something can't be read or written. Then it stays in the inbox
    /// for the next time.
    ///
    /// Cancelling the caller stops nothing.
    @discardableResult
    public func takeIn() async -> Bool {
        // After the pass before it, never joining it: that one may already have looked, and missed what came since.
        let previous = lastPass
        let pass = Task {
            _ = await previous?.value
            return await takeInWhatsReady()
        }
        lastPass = pass
        return await pass.value
    }

    private func takeInWhatsReady() async -> Bool {
        var didSave = false
        do {
            let entries = try await inbox.closeReady(at: now())
            guard !entries.isEmpty else {
                return false
            }
            let saved = Set(try await captures.all().map(\.id)).union(savedButNotRemoved)
            for entry in entries {
                do {
                    let parts = entry.parts.filter { !saved.contains($0.id) }
                    if !parts.isEmpty {
                        try await save(parts)
                        didSave = true
                    }
                    await remove(entry)
                } catch {
                    // The others may still work, such as when there's only room for a small one.
                    log(error, "Can't take in an inbox entry")
                }
            }
        } catch {
            log(error, "Can't take in the inbox")
        }
        return didSave
    }

    /// One file at a time, so that a share of many videos doesn't take more memory than one.
    private func save(_ parts: [InboxEntry.Part]) async throws {
        var copied: [CaptureMedia] = []
        do {
            var new: [Capture] = []
            for part in parts {
                var files: [CaptureMedia] = []
                for file in part.files {
                    let file = try await media.add(copying: file.url)
                    copied.append(file)
                    files.append(file)
                }
                new.append(Capture(id: part.id, kind: .photo, createdAt: part.createdAt, media: files))
            }
            try await captures.add(new)
            Logger.media.info("Took in \(copied.count, privacy: .public) files")
        } catch {
            // Nothing will ever name these copies, as the next try makes new ones. The clean-up compares them with the
            // captures first, so it's safe even if the write worked after all.
            await media.claim(copied)
            await captures.cleanUp()
            throw error
        }
    }

    private func remove(_ entry: InboxEntry) async {
        let ids = entry.parts.map(\.id)
        do {
            try await inbox.remove(entry.id)
            savedButNotRemoved.subtract(ids)
        } catch {
            savedButNotRemoved.formUnion(ids)
            log(error, "Can't delete an inbox entry")
        }
    }

    private func log(_ error: any Error, _ what: String) {
        Logger.media.error("\(what, privacy: .public): \(String(describing: type(of: error)), privacy: .public)")
    }
}
