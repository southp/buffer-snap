import Foundation
import OSLog
import Observation

/// App-wide state: whether anyone is signed in to Buffer, whether Dictate an Idea may listen, and what the app has to
/// ask or say about either.
@Observable
@MainActor
public final class AppModel {
    /// What the list's sign-in row shows while nobody is signed in.
    public struct SignInPrompt: Sendable, Equatable {
        public let notice: SignInNotice?
        public let isSigningIn: Bool

        public init(notice: SignInNotice?, isSigningIn: Bool) {
            self.notice = notice
            self.isSigningIn = isSigningIn
        }
    }

    /// What the list's sign-in row tells the user about the last attempt, or about why it's back.
    public enum SignInNotice: Sendable, Equatable {
        /// They closed Buffer's page.
        case cancelled
        /// They declined on Buffer's page.
        case denied
        /// Buffer couldn't be reached.
        case unreachable
        /// Anything else that stopped sign-in.
        case failed
        /// They were signed in, and Buffer stopped accepting the session.
        case sessionEnded
        /// They signed out, but the saved tokens couldn't be removed.
        case signOutFailed
    }

    /// Whether there's a Buffer session to send with. Nothing else depends on this: capturing and the list work either
    /// way, and the queue waits quietly without a session.
    public private(set) var isSignedIn: Bool
    public private(set) var signInNotice: SignInNotice?
    public private(set) var isSigningIn = false
    /// Why a press of Dictate an Idea that opened the app couldn't listen, until the alert is dismissed.
    public private(set) var dictationNotice: DictationNotice?
    /// The microphone and speech recognition, as last read. Undecided until the first read.
    public private(set) var speechPermission = SpeechPermission.undetermined
    /// How many ideas a sign-in that just finished asks about ("Send N ideas to <name>?"), until answered.
    /// `nil` means there's no question: `docs/decisions/68-ideas-at-sign-in.md`.
    public private(set) var ideasToConfirm: Int?

    /// The account ideas go to, while someone is signed in and Buffer has said who it is. It's saved, so it shows after
    /// a relaunch with no network, and it's forgotten on sign-out.
    public var account: BufferAccount? {
        accountCache.account
    }

    /// The account's profile picture, as image bytes, for the toolbar's chip. `nil` shows initials: before it's
    /// downloaded, if it couldn't be, or if the account has none. Saved and forgotten with the account.
    public var avatarImage: Data? {
        accountCache.avatarImage
    }

    /// Whether being signed out may only mean the launch couldn't read the saved session. A Keychain read can fail,
    /// and `init` takes that as no session, so `checkSession()` looks again. Once a sign-out or Buffer ends a session,
    /// a saved one found later is over (a sign-out that failed leaves its tokens behind), so nothing looks again until
    /// the next launch.
    private var mayHaveMissedSavedSession: Bool
    /// Changes when someone signs in or out, so a sign-in or a check that started before can tell.
    private var sessionGeneration = 0
    /// Whether someone is signing in again and it's still open how that ends, so what it held is its to release.
    private var isReplacingSession = false

    private let auth: any AuthService
    private let ideas: any IdeasAtSignIn
    private let speech: any SpeechTranscriber
    private let accountCache: AccountCache

    /// Reads the saved session without waiting for anything, so the first frame already shows the right state.
    ///
    /// `ideas` holds what's waiting before each sign-in. If that throws, the sign-in doesn't happen. `speech` is only
    /// asked for its permission. `accounts` says who's signed in, `accountStore` keeps that between launches, and `now`
    /// is the clock that spaces out asking. `avatars` downloads the account's picture, and `avatarStore` keeps it.
    public init(
        auth: any AuthService,
        ideas: any IdeasAtSignIn = NoIdeasAtSignIn(),
        speech: any SpeechTranscriber = MockSpeechTranscriber(),
        accounts: any AccountSource = NoAccountSource(),
        accountStore: any AccountStore = InMemoryAccountStore(),
        avatars: any AvatarDownloader = NoAvatarDownloader(),
        avatarStore: any AvatarImageStore = InMemoryAvatarImageStore(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.auth = auth
        self.ideas = ideas
        self.speech = speech
        accountCache = AccountCache(
            source: accounts,
            store: accountStore,
            avatars: AvatarCache(downloader: avatars, store: avatarStore),
            now: now
        )
        let hasSavedSession = auth.hasSavedSession()
        isSignedIn = hasSavedSession
        mayHaveMissedSavedSession = !hasSavedSession
        if hasSavedSession {
            accountCache.restore()
        }
    }

    /// What the list's sign-in row shows, or `nil` while someone is signed in.
    public var signInPrompt: SignInPrompt? {
        isSignedIn ? nil : SignInPrompt(notice: signInNotice, isSigningIn: isSigningIn)
    }

    /// What the list's row for pictures and videos that need a new sign-in shows, or `nil` if it shouldn't be there.
    /// `isMediaWaiting` is `CaptureListModel.isMediaWaitingForSignIn`. Never there together with `signInPrompt`.
    public func signInAgainPrompt(isMediaWaiting: Bool) -> SignInPrompt? {
        isSignedIn && isMediaWaiting ? SignInPrompt(notice: signInNotice, isSigningIn: isSigningIn) : nil
    }

    /// What the list's permission row says while Dictate an Idea can't listen, or `nil` while there's nothing to fix.
    /// Never `.liveActivitiesOff`: only a press finds that out.
    public var permissionNotice: DictationNotice? {
        DictationNotice(speechPermission)
    }

    /// Signs in, asks Buffer who the account is, and then asks about whatever was waiting, naming the account. If it
    /// doesn't work out, says why in the list's row. The account's picture comes last, so the question doesn't wait.
    public func signIn() async {
        guard !isSignedIn, !isSigningIn else {
            return
        }
        await signInAndAsk()
        if isSignedIn {
            await accountCache.refreshAvatar()
        }
    }

    /// Signs in once more while signed in, for a permission the session doesn't have. If that works, it's a sign-in
    /// like any other, as it may be another account. If it doesn't, nothing has changed: the session and the account
    /// are the ones from before, and what was waiting goes on. Meanwhile nothing leaves:
    /// `docs/decisions/162-keep-the-session-until-the-next-one.md`.
    public func signInAgain() async {
        guard isSignedIn, !isSigningIn else {
            return
        }
        await signInAndAsk(isAgain: true)
        if isSignedIn {
            await accountCache.refreshAvatar()
        }
    }

    private func signInAndAsk(isAgain: Bool = false) async {
        isSigningIn = true
        signInNotice = nil
        defer {
            isSigningIn = false
        }
        isReplacingSession = isAgain
        let generation = sessionGeneration
        do {
            if isAgain {
                await ideas.pauseSending()
            }
            try await ideas.holdPendingCaptures()
            try await auth.signIn()
        } catch {
            // Already set if the session before ended meanwhile, which says more.
            signInNotice = signInNotice ?? Self.notice(for: error)
            await releaseAfterFailedSignIn(isAgain: isAgain)
            return
        }
        guard generation == sessionGeneration else {
            // They signed out just as Buffer answered, and that counts.
            await releaseAfterFailedSignIn(isAgain: isAgain)
            return
        }
        await ideas.sessionChanged()
        isSignedIn = true
        isReplacingSession = false
        signInNotice = nil
        sessionGeneration += 1
        // It may not be the account that was signed in before.
        accountCache.forget()
        let heldIdeas = await holdIdeasToAskAbout()
        if isAgain {
            await ideas.resumeSending()
        }
        await accountCache.refresh()
        // They may have signed out while Buffer was answering, which released what was held.
        if isSignedIn {
            ideasToConfirm = heldIdeas
        }
    }

    /// The person chose to send what was waiting to the account they just signed in to.
    public func sendHeldIdeas() async {
        ideasToConfirm = nil
        do {
            try await ideas.sendHeldIdeas()
        } catch {
            // What's held stays held, with Resend, so nothing is lost by not reaching the store.
            Logger.auth.error("Can't send what was held at sign-in: \(Self.describe(error), privacy: .public)")
        }
    }

    /// The person chose not to send what was waiting. It stays held, with Resend on each batch, so nothing is lost and
    /// nothing is asked again until the next sign-in.
    public func keepHeldIdeas() {
        ideasToConfirm = nil
    }

    /// Signs out. The list stays, with every idea on it.
    public func signOut() async {
        sessionGeneration += 1
        do {
            try await auth.signOut()
            signInNotice = nil
            await ideas.sessionChanged()
            await releaseHeldCaptures()
        } catch {
            signInNotice = .signOutFailed
            await ideas.sessionChanged()
        }
        isSignedIn = false
        mayHaveMissedSavedSession = false
        ideasToConfirm = nil
        accountCache.forget()
    }

    /// Checks that the session still works, refreshing the token if it's due, for when the app comes to the foreground.
    /// Only losing the session changes anything: failing to reach Buffer is no reason to interrupt someone offline.
    ///
    /// Signed out, it first looks again for a session the launch couldn't read, so the list doesn't stay in offline
    /// mode while the queue sends with that session. A session it finds is checked like any other.
    public func checkSession() async {
        if !isSignedIn, !isSigningIn, mayHaveMissedSavedSession, auth.hasSavedSession() {
            Logger.auth.notice("Found the saved session the launch couldn't read")
            isSignedIn = true
            signInNotice = nil
            accountCache.restore()
        }
        guard isSignedIn else {
            // A sign-in that never finished, such as a crash during it, may have left captures held.
            if !isSigningIn {
                await releaseHeldCaptures()
            }
            return
        }
        let generation = sessionGeneration
        do {
            _ = try await auth.validAccessToken()
        } catch let error as AuthError where error.requiresSignIn {
            // They may have signed out or in again during the check. That's not a session that ended on them.
            if isSignedIn, generation == sessionGeneration {
                isSignedIn = false
                mayHaveMissedSavedSession = false
                signInNotice = .sessionEnded
                ideasToConfirm = nil
                accountCache.forget()
                await ideas.sessionChanged()
                if !isReplacingSession {
                    await releaseHeldCaptures()
                }
            }
            return
        } catch {
            // Offline, or Buffer is having a bad moment. The next check, or the next upload, tries again.
            return
        }
        // Not while a sign-in is finishing: it asks for itself.
        if isSignedIn, !isSigningIn {
            await accountCache.refreshIfDue()
        }
    }

    /// A press of Dictate an Idea opened the app: says why it couldn't listen, if there's anything to say. An
    /// undecided permission needs nothing: the app asks for it as it comes to the foreground.
    public func showDictationNotice(for reason: HandsFreeDictationSession.NeedsTheAppReason) {
        if case .permission(let permission) = reason {
            speechPermission = permission
        }
        dictationNotice = DictationNotice(reason)
    }

    public func dismissDictationNotice() {
        dictationNotice = nil
    }

    /// Reads the permission again, for when the app becomes active, as it may have changed in Settings meanwhile, and
    /// once the app has asked for it.
    public func refreshSpeechPermission() async {
        speechPermission = await speech.permission()
    }

    /// How many ideas to ask about, once, after a sign-in, or `nil` for none. Whatever is held at this moment goes into
    /// the count, including anything saved while Buffer's page was open.
    private func holdIdeasToAskAbout() async -> Int? {
        do {
            try await ideas.holdPendingCaptures()
            let count = try await ideas.heldIdeaCount()
            return count > 0 ? count : nil
        } catch {
            // What's held stays held, with Resend, so nothing is lost by not asking.
            Logger.auth.error("Can't ask about what's held at sign-in: \(Self.describe(error), privacy: .public)")
            return nil
        }
    }

    /// The sign-in didn't happen. Someone who's still signed in gets back only what it held: what they said "Not Now"
    /// about earlier would go by itself otherwise.
    private func releaseAfterFailedSignIn(isAgain: Bool) async {
        isReplacingSession = false
        guard isAgain else {
            await releaseHeldCaptures()
            return
        }
        if isSignedIn {
            do {
                try await ideas.releaseCapturesHeldWhilePaused()
            } catch {
                // It stays held, with Resend, so nothing is lost.
                Logger.auth.error("Can't release what's held: \(Self.describe(error), privacy: .public)")
            }
        } else {
            await releaseHeldCaptures()
        }
        await ideas.resumeSending()
    }

    /// Nobody ended up signed in, so what's held can go back to waiting. Failing to write that loses nothing: it's
    /// held again at the next sign-in, and shows as waiting meanwhile.
    private func releaseHeldCaptures() async {
        do {
            try await ideas.releaseHeldCaptures()
        } catch {
            Logger.auth.error("Can't release what's held: \(Self.describe(error), privacy: .public)")
        }
    }

    /// A store's error can name a file, so only its type goes in the log.
    private static func describe(_ error: any Error) -> String {
        String(describing: type(of: error))
    }

    private static func notice(for error: any Error) -> SignInNotice {
        switch error as? AuthError {
        case .cancelled:
            .cancelled
        case .denied:
            .denied
        case .network:
            .unreachable
        default:
            .failed
        }
    }
}
