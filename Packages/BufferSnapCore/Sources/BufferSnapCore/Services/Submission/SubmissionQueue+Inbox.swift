// Pictures and videos that wait in the inbox aren't captures yet: `docs/decisions/171-media-inbox.md`.
extension SubmissionQueue {
    /// Makes captures of what's in the inbox, so that what's planned next includes it. A picture that was shared just
    /// before a dictation then goes in the same idea, even if the dictation is what woke the app.
    func takeInWaitingMedia() async {
        if await takeInMedia() {
            subscribers.publish(.capturesChanged)
        }
    }
}
