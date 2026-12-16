import BufferSnapCore
import Foundation
import Testing

/// What the uploader sends, and what it makes of each answer.
struct MediaUploaderTests {
    private let fixture = UploaderFixture()
    private var server: FakeUploadServer {
        fixture.server
    }

    /// Uploads `batch` and waits until nothing more happens by itself.
    private func upload(_ uploader: BufferMediaUploader) async {
        await uploader.upload([fixture.batch], organizationID: "org-1")
        await uploader.waitUntilIdle()
    }

    private func metadata(of request: URLRequest) -> [String: String] {
        let pairs = (request.value(forHTTPHeaderField: "Upload-Metadata") ?? "").split(separator: ",")
        return pairs.reduce(into: [:]) { values, pair in
            let parts = pair.split(separator: " ").map(String.init)
            values[parts[0]] = Data(base64Encoded: parts[1]).map { String(bytes: $0, encoding: .utf8) ?? "" }
        }
    }

    // MARK: - Sending

    @Test func everyFileIsUploadedAndItsAssetIDSaved() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg", "b.gif", "c.mov", "d.png")])
        let uploader = fixture.makeUploader(store: store)
        var events = uploader.events().makeAsyncIterator()

        await upload(uploader)

        #expect(try await store.assetIDs() == ["a.jpg/1", "b.gif/1", "c.mov/1", "d.png/1"])
        #expect(await store.all().flatMap { $0.media ?? [] }.map(\.uploadedKind) == [.picture, .gif, .video, .picture])
        while let event = await events.next(), event != .batchReady {
            #expect(event == .progressChanged)
        }
        #expect(await uploader.progress.isEmpty)
    }

    /// As Buffer's guide has it. The name says what the file is and nothing else.
    @Test func theRequestIsWhatBuffersGuideAsksFor() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("Our house.JPG")])

        await upload(fixture.makeUploader(store: store))

        let request = try #require(await server.requests.first?.request)
        #expect(request.url?.absoluteString == "https://uploads.buffer.com/uploads")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer stub-access-token")
        #expect(request.value(forHTTPHeaderField: "Tus-Resumable") == "1.0.0")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/offset+octet-stream")
        #expect(request.value(forHTTPHeaderField: "Upload-Length") == "1")
        #expect(metadata(of: request) == ["filename": "media.jpg", "organizationId": "org-1"])
    }

    /// What's sent is the copy without a location, under the name of what it really is, and nothing is left of it.
    @Test func thePreparedCopyIsWhatsSent() async throws {
        let files = try MediaFixtures()
        defer {
            files.remove()
        }
        // A PNG that's called a video: Buffer would take it for one.
        let misnamed = try files.picture("wrong.mov", type: .png)
        let file = try await fixture.media.add(copying: misnamed)
        let capture = Capture(kind: .photo, batchID: fixture.batch, media: [file])
        let store = InMemoryCaptureStore(seed: [capture])
        let copies = files.folder.appending(path: "copies")
        let uploader = fixture.makeUploader(store: store, preparer: FileMediaPreparer(directory: copies))

        await upload(uploader)

        let sent = try #require(await server.requests.first)
        #expect(sent.file != misnamed)
        #expect(metadata(of: sent.request)["filename"] == "media.png")
        #expect(await store.all().first?.media?.first?.uploadedKind == .picture)
        #expect(!FileManager.default.fileExists(atPath: copies.path))
    }

    @Test func aFewPicturesGetPastALongVideo() async throws {
        let video = try await fixture.capture("long.mov", batch: UUID())
        let pictures = try await fixture.capture("a.jpg", "b.jpg", "c.jpg", at: 1)
        let store = InMemoryCaptureStore(seed: [video, pictures])
        let uploader = fixture.makeUploader(store: store)
        await server.hold("long.mov")

        await uploader.upload([try #require(video.batchID), fixture.batch], organizationID: "org-1")

        #expect(try await eventually { try await store.assetIDs() == [nil, "a.jpg/1", "b.jpg/1", "c.jpg/1"] })
        await server.release("long.mov")
    }

    @Test func noMoreThanThreeGoAtOnce() async throws {
        let capture = try await fixture.capture("a.jpg", "b.jpg", "c.jpg", "d.jpg")
        let uploader = fixture.makeUploader(store: InMemoryCaptureStore(seed: [capture]))
        for name in ["a.jpg", "b.jpg", "c.jpg"] {
            await server.hold(name)
        }

        await uploader.upload([fixture.batch], organizationID: "org-1")
        for name in ["a.jpg", "b.jpg", "c.jpg"] {
            await server.waitForHeld(name)
        }
        #expect(await server.names.count == 3)
        await server.release("b.jpg")

        #expect(await eventually { await server.names.last == "d.jpg" })
        await server.release("a.jpg")
        await server.release("c.jpg")
    }

    /// "Sending 1 of 3", for the list.
    @Test func progressCountsTheFilesThatAreIn() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg", "b.jpg", "c.jpg")])
        let uploader = fixture.makeUploader(store: store)
        await server.hold("b.jpg")
        await server.hold("c.jpg")

        await uploader.upload([fixture.batch], organizationID: "org-1")

        #expect(await eventually { await uploader.progress == [fixture.batch: UploadProgress(done: 1, total: 3)] })
        await server.release("b.jpg")
        #expect(await eventually { await uploader.progress == [fixture.batch: UploadProgress(done: 2, total: 3)] })
        await server.release("c.jpg")
        #expect(await eventually { await uploader.progress.isEmpty })
    }

    /// Deleting a capture mustn't keep its video going.
    @Test func aDeletedCaptureStopsUploading() async throws {
        let capture = try await fixture.capture("a.jpg")
        let store = InMemoryCaptureStore(seed: [capture])
        let transport = fixture.makeTransport()
        let uploader = fixture.makeUploader(store: store, transport: transport)
        await server.hold("a.jpg")
        await uploader.upload([fixture.batch], organizationID: "org-1")
        await server.waitForHeld("a.jpg")

        await store.delete(id: capture.id)
        await uploader.recheck()

        #expect(await eventually { await transport.knownUploads().isEmpty })
        #expect(await uploader.progress.isEmpty)
        await server.release("a.jpg")
        await uploader.waitUntilIdle()
        #expect(await store.all().isEmpty)
    }

    // MARK: - Answers

    /// It stays pending, waits, and goes again. There's no limit: sending a file twice does no harm.
    @Test(arguments: [
        FakeUploadServer.Answer.noConnection, .response(UploadResponse(status: 408)),
        .response(UploadResponse(status: 500)), .response(UploadResponse(status: 503)),
        .response(UploadResponse(status: 201, body: Data("not JSON".utf8))),
    ])
    func aPassingProblemBacksOffAndTriesAgain(answer: FakeUploadServer.Answer) async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let uploader = fixture.makeUploader(store: store)
        await server.answer("a.jpg", with: answer, answer, answer, answer, answer, answer)

        await upload(uploader)
        for (index, delay) in [5.0, 10, 20, 40, 80, 160].enumerated() {
            #expect(await store.all().map(\.status) == [.pending])
            #expect(await fixture.clock.waitForSleep(number: index + 1) == delay)
            #expect(await server.names.count == index + 1)
            fixture.clock.finishLatestSleep()
            let count = index + 2
            #expect(await eventually { await server.names.count == count })
            await uploader.waitUntilIdle()
        }

        #expect(try await store.assetIDs() == ["a.jpg/7"])
    }

    /// Such as the connection coming back, or Sync now.
    @Test func askingAgainEndsABackoff() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg", "b.jpg")])
        let uploader = fixture.makeUploader(store: store)
        await server.answer("a.jpg", with: .noConnection)
        await server.answer("b.jpg", with: .response(UploadResponse(status: 500)))
        await upload(uploader)
        #expect(await uploader.canStart([fixture.batch]))

        await upload(uploader)

        #expect(try await store.assetIDs() == ["a.jpg/2", "b.jpg/2"])
        #expect(await !uploader.canStart([UUID()]) == false)
    }

    @Test func aRejectedTokenIsRefreshedAndTheFileSentAgain() async throws {
        let oauth = OAuthFixture()
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let auth = try await oauth.makeRestoredService(lifetime: 3600)
        await server.answer("a.jpg", with: .response(UploadResponse(status: 401)))

        await upload(fixture.makeUploader(store: store, auth: auth))

        #expect(await oauth.refreshRequests().count == 1)
        let tokens = await server.requests.map { $0.request.value(forHTTPHeaderField: "Authorization") }
        #expect(tokens.count == 2 && tokens[0] != tokens[1])
        #expect(try await store.assetIDs() == ["a.jpg/2"])
    }

    /// A brand new token being rejected too won't change in a moment, so don't spin on it.
    @Test func aTokenRejectedTwiceBacksOff() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let rejected = FakeUploadServer.Answer.response(UploadResponse(status: 401))
        await server.answer("a.jpg", with: rejected, rejected)

        await upload(fixture.makeUploader(store: store))

        #expect(await server.names.count == 2)
        #expect(await fixture.clock.waitForSleep(number: 1) == 5)
        #expect(await store.all().map(\.status) == [.pending])
    }

    /// Not a failure: the pictures wait for a new sign-in (#162), and nothing is asked of Buffer until then.
    @Test func aMissingScopeNeedsANewSignIn() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let uploader = fixture.makeUploader(store: store)
        var events = uploader.events().makeAsyncIterator()
        await server.answer("a.jpg", with: .response(.missingScope))

        await upload(uploader)

        #expect(await uploader.needsNewSignIn)
        while let event = await events.next(), event != .signInNeedChanged {
            #expect(event == .progressChanged)
        }
        #expect(await store.all().map(\.status) == [.pending])
        #expect(await uploader.canStart([UUID()]) == false)
        await upload(uploader)
        #expect(await server.names.count == 1)
        #expect(fixture.clock.sleeps.isEmpty)

        await uploader.sessionChanged()
        #expect(await !uploader.needsNewSignIn)
        await upload(uploader)
        #expect(try await store.assetIDs() == ["a.jpg/2"])
    }

    /// A hold comes before every sign-in, and that sign-in may still be cancelled.
    @Test func aHoldAloneDoesntSettleTheNeedForASignIn() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let uploader = fixture.makeUploader(store: store)
        await server.answer("a.jpg", with: .response(.missingScope))
        await upload(uploader)

        await uploader.cancelAll()

        #expect(await uploader.needsNewSignIn)
    }

    @Test(arguments: [
        (403, Capture.Failure.refused), (400, .refused), (413, .refusedMedia), (415, .refusedMedia),
        (422, .refusedMedia),
    ])
    func aRefusalFailsTheIdea(status: Int, failure: Capture.Failure) async throws {
        let note = Capture.text("What a flower", at: 1, batch: fixture.batch)
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg", "b.jpg"), note])
        let uploader = fixture.makeUploader(store: store)
        var events = uploader.events().makeAsyncIterator()
        await server.answer("a.jpg", with: .response(UploadResponse(status: status)))

        await upload(uploader)

        #expect(await store.all().map(\.status) == [.failed, .failed])
        #expect(await store.all().map(\.failure) == [failure, failure])
        while let event = await events.next(), event != .batchFailed {
            #expect(event == .progressChanged)
        }
    }

    /// Sync now and the connection coming back can't shorten what Buffer asked for.
    @Test func aRateLimitHoldsEveryFileForAsLongAsBufferSays() async throws {
        let store = InMemoryCaptureStore(seed: [try await fixture.capture("a.jpg")])
        let uploader = fixture.makeUploader(store: store)
        let limited = UploadResponse(status: 429, headers: ["Retry-After": "90"])
        await server.answer("a.jpg", with: .response(limited))

        await upload(uploader)
        #expect(await uploader.canStart([fixture.batch]) == false)
        await upload(uploader)

        #expect(await server.names.count == 1)
        #expect(await fixture.clock.waitForSleep(number: 1) == 90)
        fixture.clock.finishLatestSleep()
        #expect(try await eventually { try await store.assetIDs() == ["a.jpg/2"] })
    }
}
