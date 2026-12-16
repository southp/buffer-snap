import BufferSnapCore
import Foundation

extension UploadProgress {
    /// What the batch's header says: "Sending 2 of 5" while the second is on its way, so it starts at 1 and never goes
    /// past the total. For a single file there's nothing to count.
    var title: LocalizedStringResource {
        guard total > 1 else {
            return "Sending…"
        }
        return "Sending \(min(max(done, 0) + 1, total)) of \(total)"
    }
}
