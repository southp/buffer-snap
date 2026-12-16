import Foundation

/// One file that `BufferMediaUploader` works on, from preparing it to saving its answer.
struct UploadJob {
    let file: CaptureMedia
    let batchID: Capture.BatchID
    /// As soon as it's chosen, so that the upload isn't taken for one that nobody waits for.
    var uploadID: UUID?
    var isCancelled = false
    var task: Task<Void, Never>?
}
