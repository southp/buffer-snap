import Foundation

/// One step of uploading a file, as `CaptureStore.record(_:)` keeps it: `docs/decisions/161-upload-ids.md`.
public enum UploadChange: Sendable, Equatable {
    /// The file is about to be sent as `uploadID`, prepared as `kind`. An answer to any earlier upload of it no longer
    /// counts.
    case sending(fileName: String, uploadID: UUID, kind: CaptureMedia.Kind)
    /// Buffer has the file that went as `uploadID`, and calls it `assetID`.
    case finished(uploadID: UUID, assetID: String)
    /// The file can't be sent, so its whole batch fails. `uploadID` is the file's, as it was when that was found out.
    case failed(fileName: String, uploadID: UUID?, failure: Capture.Failure)
}

extension [Capture] {
    /// Makes `change`, and says whether there was anything to make it to. Only a pending capture changes, and only if
    /// the upload is still the one it waits for.
    mutating func apply(_ change: UploadChange) -> Bool {
        switch change {
        case .sending(let fileName, let uploadID, let kind):
            return updatePendingMedia {
                guard $0.fileName == fileName, $0.assetID == nil else {
                    return false
                }
                $0.uploadID = uploadID
                $0.uploadedKind = kind
                return true
            }
        case .finished(let uploadID, let assetID):
            return updatePendingMedia {
                guard $0.uploadID == uploadID else {
                    return false
                }
                $0.uploadID = nil
                $0.assetID = assetID
                return true
            }
        case .failed(let fileName, let uploadID, let failure):
            let file = firstIndex { capture in
                capture.status == .pending
                    && capture.media?.contains { $0.fileName == fileName && $0.uploadID == uploadID } == true
            }
            guard let file else {
                return false
            }
            let batchID = self[file].batchID
            for index in indices where self[index].status == .pending {
                if index == file || (batchID != nil && self[index].batchID == batchID) {
                    self[index].setStatus(.failed, failure: failure)
                }
            }
            return true
        }
    }

    /// Goes through the files of pending captures until `update` says that it changed one.
    private mutating func updatePendingMedia(_ update: (inout CaptureMedia) -> Bool) -> Bool {
        for index in indices where self[index].status == .pending {
            var media = self[index].media ?? []
            for file in media.indices where update(&media[file]) {
                self[index].media = media
                return true
            }
        }
        return false
    }
}
