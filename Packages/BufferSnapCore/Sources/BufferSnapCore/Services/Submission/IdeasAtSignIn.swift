/// What happens to captures around a sign-in: everything waiting is held first, and only what the person confirms goes
/// to the account they signed in to. `SubmissionQueue` does it; a protocol so `AppModel`'s tests can stand it in.
/// Why: `docs/decisions/68-ideas-at-sign-in.md`.
public protocol IdeasAtSignIn: Sendable {
    /// Before a sign-in starts, and again once it's done. Throwing stops a sign-in that hasn't started.
    func holdPendingCaptures() async throws
    /// Someone signed in or out, or Buffer ended the session, so nothing may go on that was for the account before.
    func sessionChanged() async
    /// How many held ideas to ask about after a sign-in.
    func heldIdeaCount() async throws -> Int
    /// "Send N ideas to this account?" was answered yes.
    func sendHeldIdeas() async throws
    /// Nobody ended up signed in, so held captures can go back to waiting.
    func releaseHeldCaptures() async throws

    /// Someone who's signed in signs in again. The session before still works, so nothing may start to leave until
    /// `resumeSending()`. Comes before the hold.
    func pauseSending() async
    /// That sign-in didn't happen: what was held since `pauseSending()` waits again, and what was held before it stays
    /// held.
    func releaseCapturesHeldWhilePaused() async throws
    /// That sign-in is over, however it went.
    func resumeSending() async
}

extension SubmissionQueue: IdeasAtSignIn {}

/// Nothing waits at sign-in, for tests and previews that don't care about it.
public struct NoIdeasAtSignIn: IdeasAtSignIn {
    public init() {}

    public func holdPendingCaptures() async throws {}

    public func sessionChanged() async {}

    public func heldIdeaCount() async throws -> Int {
        0
    }

    public func sendHeldIdeas() async throws {}

    public func releaseHeldCaptures() async throws {}

    public func pauseSending() async {}

    public func releaseCapturesHeldWhilePaused() async throws {}

    public func resumeSending() async {}
}
