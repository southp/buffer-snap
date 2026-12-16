import BufferSnapInbox
import Foundation

/// How a share gets sent without anyone opening the app: `docs/decisions/164-wake-the-app-with-a-download.md`.
enum ShareWakeUp {
    private static let downloads = WakeUpDownloads()

    /// Has iOS start the app in a moment, so that it takes the share in. Called once the share is safe in the inbox,
    /// and again when the sheet closes. It returns at once and can't fail: without it, the share goes the next time
    /// the app runs.
    static func ask() {
        downloads.ask(at: .now)
    }
}
