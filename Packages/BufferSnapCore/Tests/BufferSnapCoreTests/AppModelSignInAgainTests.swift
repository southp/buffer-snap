import BufferSnapCore
import Foundation
import Testing

/// Signing in while signed in, for a permission the session doesn't have. Unless it works, nothing about who's signed
/// in changes: `docs/decisions/162-keep-the-session-until-the-next-one.md`.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct AppModelSignInAgainTests {
    private let accounts = InMemoryAccountStore(account: SavedAccount(account: .ada(picture: "ada"), fetchedAt: .now))
    private let pictures = InMemoryAvatarImageStore(image: AvatarFixtures.png, from: AvatarFixtures.url("ada"))

    /// Ada is signed in, with her picture. Asking Buffer who it is says Grace, so a needless question shows too.
    private func model(auth: any AuthService, ideas: any IdeasAtSignIn = StubIdeasAtSignIn()) -> AppModel {
        AppModel(
            auth: auth,
            ideas: ideas,
            accounts: StubAccountSource(.success(.grace(picture: "grace"))),
            accountStore: accounts,
            avatars: StubAvatarDownloader(.success(AvatarFixtures.otherPNG)),
            avatarStore: pictures
        )
    }

    private func signedInAuth() -> ControllableSignInAuthService {
        let auth = ControllableSignInAuthService()
        auth.setHasSavedSession(true)
        return auth
    }

    // MARK: - It works

    /// It may be someone else's account, so it goes like any other sign-in: the account before is forgotten, uploads
    /// start over, and what waited is asked about, naming the new one.
    @Test func itsASignInLikeAnyOther() async {
        let ideas = StubIdeasAtSignIn(heldIdeas: 2)
        let model = model(auth: signedInAuth(), ideas: ideas)

        await model.signInAgain()

        #expect(model.isSignedIn)
        #expect(model.account == .grace(picture: "grace"))
        #expect(model.avatarImage == AvatarFixtures.otherPNG)
        #expect(accounts.load()?.account == .grace(picture: "grace"))
        #expect(model.ideasToConfirm == 2)
        #expect(await ideas.sessionChangeCount == 1)
        #expect(await ideas.releaseCount == 0)
    }

    /// Paused first, held before the page opens and again once there's a new session, and only then goes on.
    @Test func sendingStaysPausedUntilEverythingIsHeld() async {
        let ideas = StubIdeasAtSignIn()

        await model(auth: signedInAuth(), ideas: ideas).signInAgain()

        #expect(await ideas.pauseCalls == [.pause, .hold, .hold, .resume])
    }

    // MARK: - It doesn't

    @Test(arguments: [
        (AuthError.cancelled, AppModel.SignInNotice.cancelled),
        (.denied, .denied),
        (.network, .unreachable),
        (.authorizationFailed, .failed),
        (.server, .failed),
        (.storage, .failed),
    ])
    func ifItDoesntWorkNothingChanges(error: AuthError, notice: AppModel.SignInNotice) async {
        let ideas = StubIdeasAtSignIn(heldIdeas: 2)
        let auth = signedInAuth()
        let model = model(auth: auth, ideas: ideas)
        await auth.failNextSignIn(with: error)

        await model.signInAgain()

        #expect(model.isSignedIn)
        #expect(!model.isSigningIn)
        #expect(model.account == .ada(picture: "ada"))
        #expect(model.avatarImage == AvatarFixtures.png)
        #expect(accounts.load()?.account == .ada(picture: "ada"))
        #expect(pictures.load() == AvatarFixtures.png)
        #expect(model.ideasToConfirm == nil)
        #expect(model.signInPrompt == nil)
        let prompt = AppModel.SignInPrompt(notice: notice, isSigningIn: false)
        #expect(model.signInAgainPrompt(isMediaWaiting: true) == prompt)
        #expect(await ideas.pauseCalls == [.pause, .hold, .releaseHeldWhilePaused, .resume])
        #expect(await ideas.sessionChangeCount == 0)
        #expect(await ideas.releaseCount == 0)
    }

    /// What can't be held could go to whoever signs in, so Buffer's page doesn't open, and sending goes on.
    @Test func aFailedHoldStopsIt() async {
        let ideas = StubIdeasAtSignIn(holdError: TestError())
        let auth = signedInAuth()
        let model = model(auth: auth, ideas: ideas)

        await model.signInAgain()

        #expect(await auth.signInCount == 0)
        #expect(model.isSignedIn)
        #expect(await ideas.pauseCalls == [.pause, .releaseHeldWhilePaused, .resume])
    }

    @Test func tryingOnceMoreCanWork() async {
        let auth = signedInAuth()
        let model = model(auth: auth)
        await auth.failNextSignIn(with: AuthError.cancelled)
        await model.signInAgain()

        await model.signInAgain()

        #expect(model.account == .grace(picture: "grace"))
        #expect(model.signInNotice == nil)
    }

    // MARK: - Something else happens meanwhile

    /// Opening and closing Buffer's page makes the scene active, which checks the session.
    @Test func aForegroundMeanwhileChangesNothing() async {
        let ideas = StubIdeasAtSignIn()
        let auth = signedInAuth()
        let model = model(auth: auth, ideas: ideas)
        await auth.holdNextSignIn()
        async let signIn: Void = model.signInAgain()
        await auth.waitForHeldSignIn()

        await model.checkSession()

        #expect(model.isSignedIn)
        #expect(model.account == .ada(picture: "ada"))
        #expect(await ideas.pauseCalls == [.pause, .hold])
        #expect(await ideas.releaseCount == 0)
        await auth.releaseSignIn()
        await signIn
    }

    @Test func aSecondTapIsIgnored() async {
        let auth = signedInAuth()
        let model = model(auth: auth)
        await auth.holdNextSignIn()
        async let signIn: Void = model.signInAgain()
        await auth.waitForHeldSignIn()

        await model.signInAgain()
        await model.signIn()

        #expect(await auth.signInCount == 1)
        await auth.releaseSignIn()
        await signIn
    }

    /// Buffer ended the session before while its page was open, and then the page is closed: nobody is signed in, and
    /// the list says why, rather than only that this one was cancelled.
    @Test func theSessionBeforeEndingIsWhatTheListSays() async {
        let ideas = StubIdeasAtSignIn()
        let auth = signedInAuth()
        let model = model(auth: auth, ideas: ideas)
        await auth.holdNextSignIn()
        await auth.failNextSignIn(with: AuthError.cancelled)
        async let signIn: Void = model.signInAgain()
        await auth.waitForHeldSignIn()

        await auth.setTokenError(AuthError.sessionExpired)
        await model.checkSession()
        #expect(!model.isSignedIn)
        #expect(await ideas.releaseCount == 0)
        await auth.releaseSignIn()
        await signIn

        #expect(model.signInPrompt == AppModel.SignInPrompt(notice: .sessionEnded, isSigningIn: false))
        #expect(model.signInAgainPrompt(isMediaWaiting: true) == nil)
        #expect(model.account == nil)
        #expect(await ideas.releaseCount == 1)
        #expect(await ideas.pauseCalls.last == .resume)
    }

    @Test func theSessionBeforeEndingDoesntStopIt() async {
        let ideas = StubIdeasAtSignIn(heldIdeas: 1)
        let auth = signedInAuth()
        let model = model(auth: auth, ideas: ideas)
        await auth.holdNextSignIn()
        async let signIn: Void = model.signInAgain()
        await auth.waitForHeldSignIn()

        await auth.setTokenError(AuthError.sessionExpired)
        await model.checkSession()
        await auth.setTokenError(nil)
        await auth.releaseSignIn()
        await signIn

        #expect(model.isSignedIn)
        #expect(model.signInNotice == nil)
        #expect(model.account == .grace(picture: "grace"))
        #expect(model.ideasToConfirm == 1)
        #expect(await ideas.releaseCount == 0)
    }

    /// A check of the session before, whose answer comes once there's a new one, says nothing about the new one.
    @Test func aLateAnswerAboutTheSessionBeforeDoesntSignOut() async {
        let auth = StubAuthService(hasSavedSession: true, tokenError: AuthError.sessionExpired)
        let model = model(auth: auth)
        await auth.setOnValidAccessToken {
            await model.signInAgain()
        }

        await model.checkSession()

        #expect(model.isSignedIn)
        #expect(model.signInNotice == nil)
        #expect(model.account == .grace(picture: "grace"))
    }

    /// The page is gone and Buffer is still answering when they tap Sign Out.
    @Test func aSignOutMeanwhileStands() async {
        let ideas = StubIdeasAtSignIn(heldIdeas: 1)
        let auth = signedInAuth()
        let model = model(auth: auth, ideas: ideas)
        await auth.holdNextSignIn()
        async let signIn: Void = model.signInAgain()
        await auth.waitForHeldSignIn()

        await model.signOut()
        await auth.releaseSignIn()
        await signIn

        #expect(!model.isSignedIn)
        #expect(model.account == nil)
        #expect(model.ideasToConfirm == nil)
        #expect(await ideas.pauseCalls.last == .resume)
    }

    // MARK: - Apart from the first sign-in

    @Test func signedOutItDoesNothing() async {
        let auth = ControllableSignInAuthService()
        let model = model(auth: auth)

        await model.signInAgain()

        #expect(await auth.signInCount == 0)
        #expect(!model.isSignedIn)
    }

    /// The first sign-in stays as it was: there's no session to send with, so nothing to pause.
    @Test func aFirstSignInPausesNothing() async {
        let ideas = StubIdeasAtSignIn()

        await model(auth: ControllableSignInAuthService(), ideas: ideas).signIn()

        #expect(await ideas.pauseCalls == [.hold, .hold])
    }

    /// Buffer ends the new session while it's being asked who the account is: what was held waits again at once.
    @Test(arguments: [false, true])
    func aSessionThatEndsRightAfterTheSignInReleasesWhatWasHeld(isAgain: Bool) async {
        let ideas = StubIdeasAtSignIn(heldIdeas: 1)
        let auth = isAgain ? signedInAuth() : ControllableSignInAuthService()
        let source = StubAccountSource(.success(.ada(picture: "ada")))
        let model = AppModel(auth: auth, ideas: ideas, accounts: source)
        await source.holdNextFetch()
        async let signIn: Void = isAgain ? model.signInAgain() : model.signIn()
        await source.waitForHeldFetch()

        await auth.setTokenError(AuthError.sessionExpired)
        await model.checkSession()
        await source.releaseFetch()
        await signIn

        #expect(!model.isSignedIn)
        #expect(model.ideasToConfirm == nil)
        #expect(await ideas.releaseCount == 1)
    }

    /// Either row can ask for a sign-in, but never both.
    @Test func theTwoRowsNeverShowTogether() {
        let signedOut = model(auth: ControllableSignInAuthService())
        #expect(signedOut.signInPrompt != nil)
        #expect(signedOut.signInAgainPrompt(isMediaWaiting: true) == nil)

        let signedIn = model(auth: signedInAuth())
        #expect(signedIn.signInPrompt == nil)
        #expect(signedIn.signInAgainPrompt(isMediaWaiting: false) == nil)
        let prompt = AppModel.SignInPrompt(notice: nil, isSigningIn: false)
        #expect(signedIn.signInAgainPrompt(isMediaWaiting: true) == prompt)
    }
}
