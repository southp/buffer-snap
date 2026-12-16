import Foundation

/// Where things are in the App Group container: the inbox for new pictures and videos here, and the app's captures in
/// BufferSnapCore.
public enum SharedStorage {
    /// Thrown when the system has no container for `groupID`, which means the target lacks the App Groups entitlement.
    public struct ContainerUnavailable: Error {}

    /// The App Group that the app's and the share extension's entitlements list. The widget extension isn't in it.
    public static let groupID = "group.me.southp.buffersnap"

    /// The folder `FileMediaInbox` keeps shares and camera shots in until the app makes captures of them.
    public static func mediaInboxURL() throws -> URL {
        try containerURL().appending(path: "MediaInbox", directoryHint: .isDirectory)
    }

    package static func containerURL() throws -> URL {
        guard let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) else {
            throw ContainerUnavailable()
        }
        return container
    }
}
