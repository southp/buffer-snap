/// How a share gets sent without anyone opening the app: `docs/decisions/164-the-extension-never-sends.md`.
enum ShareWakeUp {
    /// Asks iOS to start the app, so that it takes the share in and sends it once the batching window has ended. Called
    /// once the share is safe in the inbox, and the sheet closes about a second later.
    ///
    /// **Does nothing until #170 has found a way.** An iPhone refuses a `BGAppRefreshTaskRequest` from a share
    /// extension (`BGTaskSchedulerErrorDomain` 3), with or without the identifier in its `Info.plist`. What's being
    /// tried next is a tiny background `URLSession` download, whose end should start the app. Until then a share goes
    /// the next time the app wakes up or is opened.
    static func ask() {}
}
