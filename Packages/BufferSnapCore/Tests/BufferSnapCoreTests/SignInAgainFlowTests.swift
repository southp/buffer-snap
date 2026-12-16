import BufferSnapCore
import Foundation
import Testing

/// Everything together for someone who updates while signed in: the real session, queue and uploader, against fakes of
/// Buffer. Their session can't upload, so a picture waits for a new sign-in, and text goes on.
@MainActor
@Suite(.timeLimit(.minutes(1)))
struct SignInAgainFlowTests {
    private let oauth = OAuthFixture()
    private let fixture = UploaderFixture()
    private let ideas = FakeIdeasServer()
    private let store = InMemoryCaptureStore()

    private struct App {
        let model: AppModel
        let queue: SubmissionQueue
        let list: CaptureListModel
    }

    /// Signed in, with a picture that Buffer refused for lack of the permission. `page` is Buffer's, the next time.
    private func makeApp(page: FakeWebAuthenticator = .approving()) async throws -> App {
        try oauth.store.save(await oauth.server.grantSession(expiresAt: oauth.clock.now.addingTimeInterval(3000)))
        let auth = oauth.makeService(web: page)
        let queue = SubmissionQueue(
            store: store,
            auth: auth,
            client: GraphQLBufferClient(transport: ideas),
            uploader: fixture.makeUploader(store: store, auth: auth),
            clock: fixture.clock,
            jitter: { 0 }
        )
        let list = CaptureListModel(store: store, submissions: queue)
        await store.add([try await fixture.capture("a.jpg")])
        await fixture.server.answer("a.jpg", with: .response(.missingScope))
        await queue.runThroughUploads()
        await list.load()
        return App(model: AppModel(auth: auth, ideas: queue, accounts: queue), queue: queue, list: list)
    }

    private var tokensOfUploads: [String?] {
        get async {
            await fixture.server.requests.map { $0.request.value(forHTTPHeaderField: "Authorization") }
        }
    }

    @Test func theUpdateAsksNothingUntilAPictureWaits() async throws {
        let app = try await makeApp()
        #expect(app.list.isMediaWaitingForSignIn)

        await store.add([.text("Still goes", at: 1)])
        await app.queue.run()

        #expect(app.model.isSignedIn)
        #expect(await ideas.ideaTexts == ["Still goes"])
        #expect(await store.all().map(\.status) == [.pending, .submitted])
    }

    /// The picture goes once they said yes, with the new session's token.
    @Test func signingInAgainSendsThePictureAfterAYes() async throws {
        let app = try await makeApp()

        await app.model.signInAgain()
        await app.queue.runThroughUploads()
        await app.list.load()
        #expect(app.model.ideasToConfirm == 1)
        #expect(!app.list.isMediaWaitingForSignIn)
        #expect(await ideas.ideaRequests == 0)

        await app.model.sendHeldIdeas()
        await app.queue.runThroughUploads()

        #expect(await ideas.ideas.map(\.media) == [["image:a.jpg/2"]])
        #expect(await tokensOfUploads == ["Bearer access-1", "Bearer access-2"])
        #expect(await store.all().map(\.status) == [.submitted])
    }

    /// With the page open, nothing goes, not even what's saved meanwhile. Once it's closed, all is as it was.
    @Test func cancellingGoesOnAsBefore() async throws {
        let store = store
        let ideas = ideas
        let queue = Later<SubmissionQueue>()
        let page = FakeWebAuthenticator { _ in
            await store.add([.text("Said meanwhile", at: 1)])
            await queue.value?.run()
            #expect(await ideas.ideaRequests == 0)
            throw AuthError.cancelled
        }
        let app = try await makeApp(page: page)
        await queue.set(app.queue)
        let uploads = await fixture.server.names.count

        await app.model.signInAgain()
        await app.queue.runThroughUploads()
        await app.list.load()

        #expect(app.model.isSignedIn)
        #expect(app.model.signInNotice == .cancelled)
        #expect(await ideas.ideaTexts == ["Said meanwhile"])
        #expect(await store.all().map(\.status) == [.pending, .submitted])
        #expect(await fixture.server.names.count == uploads)
        #expect(app.list.isMediaWaitingForSignIn)
        #expect(try oauth.store.load()?.accessToken == "access-1")
    }

    /// Nothing reaches the other account before a yes, not even what was saved while its page was open, and the files
    /// are uploaded to that account's organization.
    @Test func anotherAccountGetsOnlyWhatsConfirmed() async throws {
        let store = store
        let page = FakeWebAuthenticator { url in
            await store.add([.text("Said meanwhile", at: 1)])
            return try FakeWebAuthenticator.callback(
                "code=\(FakeBufferServer.validCode)&state=\(try #require(url.queryValue("state")))")
        }
        let app = try await makeApp(page: page)
        await ideas.setOrganizations(["org-9"])

        await app.model.signInAgain()
        await app.queue.runThroughUploads()
        #expect(app.model.ideasToConfirm == 2)
        #expect(await ideas.ideaRequests == 0)
        #expect(await fixture.server.names.count == 1)

        await app.model.sendHeldIdeas()
        await app.queue.runThroughUploads()

        #expect(await eventually { await ideas.ideas.count == 2 })
        #expect(await Set(ideas.ideas.map(\.organizationID)) == ["org-9"])
        #expect(await Set(ideas.ideas.map(\.media)) == [["image:a.jpg/2"], []])
    }

    /// They're signed in without it: text goes, and the list asks again once Buffer refuses a picture again.
    @Test func turningThePermissionDownKeepsTextGoing() async throws {
        let app = try await makeApp()
        await fixture.server.answer("a.jpg", with: .response(.missingScope))
        await app.model.signInAgain()
        #expect(app.model.isSignedIn)

        await app.model.sendHeldIdeas()
        await store.add([.text("Still goes", at: 1000)])
        await app.queue.runThroughUploads()
        await app.list.load()

        #expect(await ideas.ideaTexts == ["Still goes"])
        #expect(await store.all().map(\.status) == [.pending, .submitted])
        #expect(app.list.isMediaWaitingForSignIn)
        let prompt = AppModel.SignInPrompt(notice: nil, isSigningIn: false)
        #expect(app.model.signInAgainPrompt(isMediaWaiting: app.list.isMediaWaitingForSignIn) == prompt)
    }
}

/// Something a fake needs that can only be made after it.
private actor Later<Value: Sendable> {
    private(set) var value: Value?

    func set(_ value: Value) {
        self.value = value
    }
}
