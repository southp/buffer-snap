import BufferSnapCore
import Foundation

/// What a failed batch's header says: why it wasn't sent, and what would help when Resend alone might not.
/// `docs/decisions/46-say-why-a-batch-failed.md`, and `163-what-would-help-a-file.md` for pictures and videos.
///
/// `site/support/index.html` explains the same reasons: keep the two in step.
struct BatchFailureMessage: Equatable {
    let title: LocalizedStringResource
    let detail: LocalizedStringResource?

    init(_ batch: CaptureBatch) {
        let suspects = batch.suspectMedia
        // With several it could be any of them, so it's "a picture or video here".
        let kind = suspects.count == 1 ? suspects.first?.kind : nil
        switch batch.failure {
        case .refused:
            title = "Buffer refused this idea"
            // Not `? :`: with an optional on the left, the compiler leaves the second text out of the String Catalog.
            if batch.captures.count > 1 {
                detail = "Resend will likely fail again. Delete some of its captures, then resend the rest."
            } else {
                detail = "Resend will likely fail again."
            }
        case .serverTrouble:
            title = "Not sent: Buffer kept failing"
            detail = nil
        case .heldAtSignIn:
            title = "Held at sign-in"
            detail = "Saved before this sign-in. Resend sends it to the account signed in now."
        case .unreadableMedia where !suspects.isEmpty:
            title = Self.unreadable(kind)
            detail = Self.detail("The file may be damaged. Share it again, or use another one.", batch.removal)
        case .locationNotRemoved where !suspects.isEmpty:
            title = Self.keepsItsLocation(kind)
            detail = Self.detail(
                "BufSnap never sends a location. Share it again from Photos, with Location off under Options.",
                batch.removal
            )
        case .mediaTooLarge where !suspects.isEmpty:
            title = kind == nil ? "A GIF here is too large for Buffer" : "This GIF is too large for Buffer"
            detail = Self.detail("Buffer takes GIFs up to 15 MB. Share a smaller one.", batch.removal)
        case .videoTooLong where !suspects.isEmpty:
            title = kind == nil ? "A video here is too long for Buffer" : "This video is too long for Buffer"
            detail = Self.detail("Trim it in Photos, then share it again. About 10 minutes fits.", batch.removal)
        case .refusedMedia where !suspects.isEmpty:
            title = Self.refused(kind)
            detail = Self.detail(
                "It may be too large, damaged, or a kind of file Buffer doesn't take. Share another version of it.",
                batch.removal
            )
        // The file that was in the way is gone, or the reason wasn't kept: Resend is all it needs.
        case .unreadableMedia, .locationNotRemoved, .mediaTooLarge, .videoTooLong, .refusedMedia, nil:
            title = "Not sent"
            detail = nil
        }
    }

    private static func unreadable(_ kind: CaptureMedia.Kind?) -> LocalizedStringResource {
        switch kind {
        case .picture:
            "This picture can't be read"
        case .gif:
            "This GIF can't be read"
        case .video:
            "This video can't be read"
        case nil:
            "A picture or video here can't be read"
        }
    }

    private static func keepsItsLocation(_ kind: CaptureMedia.Kind?) -> LocalizedStringResource {
        switch kind {
        case .picture:
            "This picture still has its location"
        case .gif:
            "This GIF still has its location"
        case .video:
            "This video still has its location"
        case nil:
            "A picture or video here still has its location"
        }
    }

    private static func refused(_ kind: CaptureMedia.Kind?) -> LocalizedStringResource {
        switch kind {
        case .picture:
            "Buffer can't use this picture"
        case .gif:
            "Buffer can't use this GIF"
        case .video:
            "Buffer can't use this video"
        case nil:
            "Buffer can't use a picture or video here"
        }
    }

    /// `help`, then how to get the file out of the way. Nothing can take one file out of a capture, so that says what
    /// goes along.
    private static func detail(
        _ help: LocalizedStringResource,
        _ removal: CaptureBatch.Removal
    ) -> LocalizedStringResource {
        let wayOut: LocalizedStringResource =
            switch removal {
            case .leavesNothing:
                "Then delete this one."
            case .takesOtherFiles:
                "Then delete this capture. That deletes its other files too, so share those again."
            case .leavesOtherCaptures:
                "Then delete its capture here, and resend the rest."
            }
        return "\(help) \(wayOut)"
    }
}
