extension CaptureBatch {
    /// What deleting the capture with the file that can't be sent does to the rest, as Delete works on a whole capture:
    /// `docs/decisions/163-what-would-help-a-file.md`.
    public enum Removal: Sendable, Equatable {
        /// There's nothing else in the batch.
        case leavesNothing
        /// The batch is one capture, and its other files go with it.
        case takesOtherFiles
        /// Other captures stay, and can be resent.
        case leavesOtherCaptures
    }

    /// The files that can be why it failed: those of the kind that the reason is about. The reason is kept for the
    /// batch, not for a file, so with several it could be any of them.
    ///
    /// Empty if the reason isn't about a file, or that file was deleted since. Then nothing is in the way of Resend.
    public var suspectMedia: [CaptureMedia] {
        switch failure {
        case .unreadableMedia, .locationNotRemoved, .refusedMedia:
            media
        case .mediaTooLarge:
            media.filter { $0.kind == .gif }
        case .videoTooLong:
            media.filter { $0.kind == .video }
        case .refused, .serverTrouble, .heldAtSignIn, nil:
            []
        }
    }

    /// Whether Resend alone is likely to work, for a batch that failed. It isn't if Buffer refused the idea, or while
    /// the file that can't be sent is still in it: something has to be deleted first.
    public var isFixedByResend: Bool {
        failure != .refused && suspectMedia.isEmpty
    }

    /// What deleting the capture with the file that failed does to the rest.
    public var removal: Removal {
        if captures.count > 1 {
            return .leavesOtherCaptures
        }
        return media.count > 1 ? .takesOtherFiles : .leavesNothing
    }
}
