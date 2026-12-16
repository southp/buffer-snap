import BufferSnapCore
import Foundation
import Testing

/// Where pictures and videos land on the iPhone. Core's tests cover the rest on macOS, which has no app container.
struct FileMediaStoreTests {
    /// In the app's own Application Support: only the app reads them, so they don't belong in the App Group.
    @Test func theFilesAreInTheAppsOwnContainer() throws {
        let directory = FileMediaStore().directory.standardizedFileURL.path(percentEncoded: false)
        let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SharedStorage.groupID)

        #expect(directory.contains("/Library/Application Support/"))
        #expect(directory.hasPrefix(URL.applicationSupportDirectory.standardizedFileURL.path(percentEncoded: false)))
        if let group {
            #expect(!directory.hasPrefix(group.standardizedFileURL.path(percentEncoded: false)))
        }
    }
}
