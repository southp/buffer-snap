import Foundation

/// What `BackgroundUploadTransport` needs from a background `URLSession`, so that its tests can stand one in, over a
/// relaunch and without a network. Each upload is known by its ID only.
public protocol UploadSession: Sendable {
    /// Connects to the uploads there are, also from an earlier run of the app. From now on `events` hears about each.
    /// Called once, before anything else.
    func connect(to events: any UploadSessionEvents)
    /// Every upload that hasn't ended, or whose end is still to be told.
    func uploadsUnderWay() async -> Set<UUID>
    /// Hands an upload over. Throws if its file can't be read.
    func start(_ upload: UploadRequest) throws
    /// Stops an upload. Does nothing if it has ended.
    func cancel(_ id: UUID) async
}

/// What an `UploadSession` tells.
public protocol UploadSessionEvents: AnyObject, Sendable {
    /// An upload ended, with Buffer's answer or without one. What has to last must be saved before this returns.
    func uploadEnded(_ id: UUID, _ result: Result<UploadResponse, URLError>)
    /// Everything that happened while the app was away has been told.
    func everythingWasTold()
}
