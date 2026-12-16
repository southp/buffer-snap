import CryptoKit
import Foundation

extension InboxEntry {
    /// What becomes one capture: `docs/decisions/171-split-a-big-share.md`.
    struct Part {
        let id: Capture.ID
        let createdAt: Date
        let files: [InboxFile]
    }

    /// The entry in parts of at most `CaptureBatch.maxAttachments` files, in order. None if it has no files.
    ///
    /// The same entry always gives the same parts, so a capture that's already saved is recognized by its ID.
    var parts: [Part] {
        stride(from: 0, to: files.count, by: CaptureBatch.maxAttachments).enumerated().map { number, start in
            Part(
                id: partID(number),
                // A moment apart, so they sort in order. All but the last are full, so the batching rules, which never
                // go past the limit, can't put two of them in one idea.
                createdAt: capturedAt.addingTimeInterval(Double(number) / 1000),
                files: Array(files[start...].prefix(CaptureBatch.maxAttachments))
            )
        }
    }

    /// The first part has the entry's ID, and the others one worked out from it, as a UUID of version 8.
    private func partID(_ number: Int) -> Capture.ID {
        guard number > 0 else {
            return id
        }
        var bytes = Array(SHA256.hash(data: Data("\(id.uuidString)/\(number)".utf8)).prefix(16))
        bytes[6] = bytes[6] & 0x0F | 0x80
        bytes[8] = bytes[8] & 0x3F | 0x80
        return bytes.withUnsafeBytes { UUID(uuid: $0.loadUnaligned(as: uuid_t.self)) }
    }
}
