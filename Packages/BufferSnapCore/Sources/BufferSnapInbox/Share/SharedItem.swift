import Foundation

/// One picture or video that someone shares. `ProvidedItem` is the real one.
@MainActor
public protocol SharedItem {
    /// Gets it from the app it's shared from, and adds it to `writer`. Once this returns, all of it is there. Throws a
    /// `ShareProblem`, or a `CancellationError`, which it does at once when it's cancelled.
    func save(to writer: any MediaInboxWriter) async throws -> InboxFile
}

/// Why something that was shared wasn't saved. Never holds a file's name, so it's safe to log.
public enum ShareProblem: Error, Equatable, Sendable, CaseIterable {
    /// There's no room for it.
    case iPhoneFull
    /// The app it's shared from didn't hand it over, such as a picture in iCloud without a connection.
    case notAvailable
    /// It's nothing that BufSnap can read as a picture or a video.
    case unreadable
    /// Anything else.
    case other
    /// The files are there, but couldn't be marked as complete or taken back, so the app may or may not take them in.
    case unclear
}

extension ShareProblem {
    /// What `error` means, or `fallback` if it doesn't say.
    init(_ error: any Error, otherwise fallback: ShareProblem) {
        if let problem = error as? ShareProblem {
            self = problem
        } else if Self.causes(of: error as NSError).contains(where: Self.saysFull) {
            self = .iPhoneFull
        } else if case MediaStoreError.unsupportedType = error {
            self = .unreadable
        } else {
            self = fallback
        }
    }

    /// The error and those it comes from, as a full iPhone is often only named further down.
    private static func causes(of error: NSError) -> [NSError] {
        [error] + error.underlyingErrors.flatMap { causes(of: $0 as NSError) }
    }

    private static func saysFull(_ error: NSError) -> Bool {
        switch error.domain {
        case NSCocoaErrorDomain:
            error.code == CocoaError.fileWriteOutOfSpace.rawValue
        case NSPOSIXErrorDomain:
            error.code == Int(ENOSPC) || error.code == Int(EDQUOT)
        default:
            false
        }
    }
}
