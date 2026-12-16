import Foundation

/// The copies of files that are safe to upload. Each is made once and kept until its file is in, as compressing a long
/// video again for every lost connection would take minutes each time.
actor PreparedCopies {
    private let media: any MediaStore
    private let preparer: any MediaPreparer
    /// By the file's name in the `MediaStore`.
    private var copies: [String: PreparedMedia] = [:]
    private var lastPreparation: Task<PreparedMedia, any Error>?

    init(media: any MediaStore, preparer: any MediaPreparer) {
        self.media = media
        self.preparer = preparer
    }

    /// The copy of `file`: the one that's there, or a new one if there's none or iOS deleted it. One is made at a time,
    /// as a large picture takes a lot of memory. Throws what `MediaPreparer.prepare(_:)` does.
    func copy(of file: CaptureMedia) async throws -> PreparedMedia {
        if let copy = copies[file.fileName], copy.isStillThere {
            return copy
        }
        copies[file.fileName] = nil
        guard let url = await media.fileURL(for: file) else {
            throw MediaPreparationError.failed(.unreadableMedia)
        }
        let previous = lastPreparation
        let preparation = Task { [preparer] in
            _ = await previous?.result
            try Task.checkCancellation()
            return try await preparer.prepare(url)
        }
        lastPreparation = preparation
        let copy = try await withTaskCancellationHandler {
            try await preparation.value
        } onCancel: {
            preparation.cancel()
        }
        guard !Task.isCancelled else {
            await preparer.discard(copy)
            throw CancellationError()
        }
        copies[file.fileName] = copy
        return copy
    }

    /// Deletes the copies of every file but these.
    func keepOnly(_ fileNames: Set<String>) async {
        for (name, copy) in copies where !fileNames.contains(name) {
            copies[name] = nil
            await preparer.discard(copy)
        }
    }

    /// Deletes what an earlier run of the app left behind. Only for when no upload can be reading a copy.
    func deleteLeftOvers() async {
        if copies.isEmpty {
            await preparer.discardAll()
        }
    }
}

extension PreparedMedia {
    fileprivate var isStillThere: Bool {
        FileManager.default.fileExists(atPath: url.path(percentEncoded: false))
    }
}
