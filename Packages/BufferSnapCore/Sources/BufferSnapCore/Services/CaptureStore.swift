/// Where captures are kept between launches.
///
/// The real implementation, `JSONFileCaptureStore`, is an `actor` doing file I/O, so the API is `async throws` and
/// `Sendable`.
public protocol CaptureStore: Sendable {
    /// Every stored capture, in no particular order.
    func all() async throws -> [Capture]
    /// Stores `captures`, all in one write, so a crash leaves either all of them or none.
    func add(_ captures: [Capture]) async throws
    /// Removes the capture with `id`. Does nothing if there is none.
    func delete(id: Capture.ID) async throws
    /// Removes every submitted capture, all in one write, and nothing that's still on its way or failed. A requirement
    /// rather than a loop over `delete(id:)`, so a send finishing part-way through can't change what goes.
    func deleteSubmitted() async throws
    /// Changes the status of the captures with `ids`, all in one write. Skips any that are gone, so an upload finishing
    /// can't bring back a capture deleted while it ran. `failure` is kept only with `.failed`, and cleared otherwise.
    /// A capture whose status changes forgets its asset IDs and uploads in that write.
    func setStatus(_ status: Capture.Status, failure: Capture.Failure?, ids: Set<Capture.ID>) async throws
    /// Closes captures into the batches `batchIDs` names, all in one write. Skips any that are gone, and any already
    /// in a batch, as a batch must stay the same once it's closed.
    func assignBatches(_ batchIDs: [Capture.ID: Capture.BatchID]) async throws
    /// Saves how the upload of a file went, in one write, and says whether that changed anything. It doesn't if the
    /// capture is gone or no longer pending, or if the file doesn't wait for that upload any more.
    func record(_ change: UploadChange) async throws -> Bool
}

extension CaptureStore {
    /// Stores `capture`.
    public func add(_ capture: Capture) async throws {
        try await add([capture])
    }

    /// Changes the status of the captures with `ids`, with no reason for a failure.
    public func setStatus(_ status: Capture.Status, ids: Set<Capture.ID>) async throws {
        try await setStatus(status, failure: nil, ids: ids)
    }
}

/// A `CaptureStore` that keeps captures in memory, for tests, previews and the mocked app.
public actor InMemoryCaptureStore: CaptureStore {
    private var captures: [Capture]

    /// Creates a store that starts with `seed`.
    public init(seed: [Capture] = []) {
        captures = seed
    }

    public func all() -> [Capture] {
        captures
    }

    public func add(_ captures: [Capture]) {
        self.captures += captures
    }

    public func delete(id: Capture.ID) {
        captures.removeAll { $0.id == id }
    }

    public func deleteSubmitted() {
        captures.removeAll { $0.status == .submitted }
    }

    public func setStatus(_ status: Capture.Status, failure: Capture.Failure?, ids: Set<Capture.ID>) {
        for index in captures.indices where ids.contains(captures[index].id) {
            captures[index].setStatus(status, failure: failure)
        }
    }

    public func assignBatches(_ batchIDs: [Capture.ID: Capture.BatchID]) {
        for index in captures.indices where captures[index].batchID == nil {
            captures[index].batchID = batchIDs[captures[index].id]
        }
    }

    public func record(_ change: UploadChange) -> Bool {
        captures.apply(change)
    }
}
