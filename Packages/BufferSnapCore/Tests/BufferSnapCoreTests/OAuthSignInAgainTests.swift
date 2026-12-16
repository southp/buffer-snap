import BufferSnapCore
import Foundation
import Testing

/// `OAuthAuthService` signing in while there's already a session: until the new one is saved, the old one is what it
/// was, refresh token included. `FakeBufferServer` revokes the grant if that gets used twice.
@Suite(.timeLimit(.minutes(1)))
struct OAuthSignInAgainTests {
    private let oauth = OAuthFixture()

    /// Every way a sign-in can end without a new session.
    enum Ending: CaseIterable {
        case cancelled
        case denied
        case wrongState
        case noCode
        case exchangeUnreachable
        case exchangeAnswerLost
        case exchangeServerError
        case codeRejected
        case noRefreshToken
        case notSaved

        var error: AuthError {
            switch self {
            case .cancelled: .cancelled
            case .denied: .denied
            case .wrongState, .noCode, .codeRejected, .noRefreshToken: .authorizationFailed
            case .exchangeUnreachable, .exchangeAnswerLost: .network
            case .exchangeServerError: .server
            case .notSaved: .storage
            }
        }

        /// What comes back from Buffer's page.
        var page: FakeWebAuthenticator {
            switch self {
            case .cancelled:
                FakeWebAuthenticator { _ in throw AuthError.cancelled }
            case .denied:
                Self.page(answering: "error=access_denied")
            case .wrongState:
                FakeWebAuthenticator { _ in try FakeWebAuthenticator.callback("code=stolen&state=wrong") }
            case .noCode:
                Self.page(answering: "nothing=here")
            default:
                .approving()
            }
        }

        private static func page(answering query: String) -> FakeWebAuthenticator {
            FakeWebAuthenticator { url in
                try FakeWebAuthenticator.callback("\(query)&state=\(try #require(url.queryValue("state")))")
            }
        }
    }

    private func prepare(_ ending: Ending) async {
        switch ending {
        case .exchangeUnreachable:
            await oauth.server.failNextRequest(.unreachable)
        case .exchangeAnswerLost:
            await oauth.server.failNextRequest(.responseLost)
        case .exchangeServerError:
            await oauth.server.failNextRequest(.response(status: 500, body: "oops"))
        case .codeRejected:
            await oauth.server.failNextRequest(.response(status: 400, body: #"{"error":"invalid_grant"}"#))
        case .noRefreshToken:
            await oauth.server.omit(["refresh_token"])
        case .notSaved:
            oauth.store.fail(saves: true)
        case .cancelled, .denied, .wrongState, .noCode:
            break
        }
    }

    private func saveSession(lifetime: TimeInterval) async throws -> AuthSession {
        let session = await oauth.server.grantSession(expiresAt: oauth.clock.now.addingTimeInterval(lifetime))
        try oauth.store.save(session)
        return session
    }

    /// The token still works, the saved session is the same, and its single-use refresh token is still unused.
    @Test(arguments: Ending.allCases)
    func aSignInThatDoesntWorkLeavesTheSessionAsItWas(ending: Ending) async throws {
        let before = try await saveSession(lifetime: 3000)
        let service = oauth.makeService(web: ending.page)
        await prepare(ending)

        await #expect(throws: ending.error) {
            try await service.signIn()
        }

        #expect(try oauth.store.load() == before)
        oauth.store.fail()
        await oauth.server.omit([])
        #expect(try await service.validAccessToken() == "access-1")
        #expect(await oauth.refreshRequests().isEmpty)
        oauth.clock.advance(by: 3600)
        _ = try await service.validAccessToken()
        #expect(await oauth.refreshRequests().map { $0["refresh_token"] } == ["refresh-1"])
        #expect(await oauth.server.isGrantRevoked == false)
    }

    /// The refresh was sent before the page opened, and its answer holds the only copy of the next refresh token.
    @Test(arguments: [Ending.cancelled, .denied, .wrongState])
    func aRefreshUnderWayOutlivesASignInThatDoesntWork(ending: Ending) async throws {
        _ = try await saveSession(lifetime: -1)
        let service = oauth.makeService(web: ending.page)
        await oauth.server.holdNextResponse()
        async let token = service.validAccessToken()
        await oauth.server.waitForHeldRequest()

        await #expect(throws: ending.error) {
            try await service.signIn()
        }
        await oauth.server.releaseResponse()

        #expect(try await token == "access-2")
        #expect(try oauth.store.load()?.refreshToken == "refresh-2")
        #expect(await oauth.refreshRequests().count == 1)
        #expect(await oauth.server.isGrantRevoked == false)
    }

    /// The sign-in mustn't put back the tokens from when it started: the refresh token among them is used up.
    @Test func aRefreshThatFinishesDuringASignInIsWhatStays() async throws {
        _ = try await saveSession(lifetime: -1)
        let service = oauth.makeService()
        await oauth.server.holdNextResponse()
        let signIn = Task {
            try await service.signIn()
        }
        await oauth.server.waitForHeldRequest()

        #expect(try await service.validAccessToken() == "access-2")
        await oauth.server.failNextRequest(.unreachable)
        await oauth.server.releaseResponse()
        await #expect(throws: AuthError.network) {
            try await signIn.value
        }

        #expect(try oauth.store.load()?.refreshToken == "refresh-2")
        oauth.clock.advance(by: 3600)
        #expect(try await service.validAccessToken() == "access-3")
        #expect(await oauth.server.isGrantRevoked == false)
    }

    /// Refreshed, but only in memory, as the Keychain couldn't be written: that copy has to survive too.
    @Test func aRefreshThatCouldntBeSavedYetOutlivesACancelledSignIn() async throws {
        _ = try await saveSession(lifetime: -1)
        let service = oauth.makeService(web: Ending.cancelled.page)
        oauth.store.fail(saves: true)
        await #expect(throws: AuthError.storage) {
            try await service.validAccessToken()
        }

        await #expect(throws: AuthError.cancelled) {
            try await service.signIn()
        }
        oauth.store.fail()

        #expect(try await service.validAccessToken() == "access-2")
        #expect(try oauth.store.load()?.refreshToken == "refresh-2")
        #expect(await oauth.refreshRequests().count == 1)
    }

    @Test func aSignInThatWorksReplacesTheSession() async throws {
        _ = try await saveSession(lifetime: 3000)
        let service = oauth.makeService()

        try await service.signIn()

        #expect(try await service.validAccessToken() == "access-2")
        #expect(try oauth.store.load()?.refreshToken == "refresh-2")
        #expect(await oauth.refreshRequests().isEmpty)
    }

    /// The answer to the old session's refresh comes last, and mustn't replace the new session.
    @Test func aRefreshUnderWayDoesntOverwriteTheNewSession() async throws {
        _ = try await saveSession(lifetime: -1)
        let service = oauth.makeService()
        await oauth.server.holdNextResponse()
        async let token = service.validAccessToken()
        await oauth.server.waitForHeldRequest()

        try await service.signIn()
        let new = try oauth.store.load()
        await oauth.server.releaseResponse()

        #expect(try await token == new?.accessToken)
        #expect(try oauth.store.load() == new)
    }

    /// The old session can end while the new one is being made, and that takes nothing from the new one.
    @Test func theOldSessionEndingDoesntStopTheSignIn() async throws {
        _ = try await saveSession(lifetime: -1)
        let service = oauth.makeService()
        await oauth.server.holdNextResponse()
        let signIn = Task {
            try await service.signIn()
        }
        await oauth.server.waitForHeldRequest()
        await oauth.server.revokeGrant()
        await #expect(throws: AuthError.sessionExpired) {
            try await service.validAccessToken()
        }

        await oauth.server.releaseResponse()
        try await signIn.value

        #expect(try await service.validAccessToken() == "access-2")
        #expect(try oauth.store.load()?.refreshToken == "refresh-2")
    }

    /// The page is gone and Buffer is still answering when they tap Sign Out: the answer mustn't sign them in again.
    @Test func aSignOutDuringASignInStands() async throws {
        _ = try await saveSession(lifetime: 3000)
        let service = oauth.makeService()
        await oauth.server.holdNextResponse()
        let signIn = Task {
            try await service.signIn()
        }
        await oauth.server.waitForHeldRequest()

        try await service.signOut()
        await oauth.server.releaseResponse()

        await #expect(throws: AuthError.cancelled) {
            try await signIn.value
        }
        #expect(try oauth.store.load() == nil)
        await #expect(throws: AuthError.notSignedIn) {
            try await service.validAccessToken()
        }
    }
}
