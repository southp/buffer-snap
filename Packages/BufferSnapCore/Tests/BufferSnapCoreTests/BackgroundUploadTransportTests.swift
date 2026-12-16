import BufferSnapCore
import Foundation
import Testing

/// Uploads that go on without the app, with iOS's side of it stood in: `docs/decisions/161-background-uploads.md`.
struct BackgroundUploadTransportTests {
    private let session = FakeUploadSession()
    private let folder = UploadRecordsFolder()
    private let clock = ManualSubmissionClock()
    private let upload = UploadRequest(
        id: UUID(),
        request: {
            var request = URLRequest(url: URL(filePath: "/"))
            request.setValue("Bearer secret-token", forHTTPHeaderField: "Authorization")
            return request
        }(),
        file: URL(filePath: "/picture.jpg")
    )
    /// With a header and a body, as both have to last.
    private let answer = UploadResponse(status: 429, headers: ["Retry-After": "30"], body: Data("Slow down".utf8))

    /// What each launch of the app does.
    private func launch() -> BackgroundUploadTransport {
        BackgroundUploadTransport(session: session, records: folder.records, clock: clock)
    }

    @Test func anAnswerStaysUntilItsDiscarded() async throws {
        defer { folder.remove() }
        let transport = launch()

        try await transport.start(upload)
        #expect(await transport.knownUploads() == [upload.id])
        session.end(upload.id, with: .success(answer))

        #expect(try await transport.response(to: upload.id) == answer)
        #expect(try await transport.response(to: upload.id) == answer)
        await transport.discard(upload.id)
        #expect(await transport.knownUploads().isEmpty)
        #expect(folder.names.isEmpty)
        #expect(session.cancelled.isEmpty)
        await #expect(throws: UploadTransportError.unknownUpload) {
            try await transport.response(to: upload.id)
        }
    }

    /// iOS started the app again for it: the whole answer is there, whoever asked before.
    @Test func anUploadThatEndsWithTheAppGoneIsAnsweredAfterTheRelaunch() async throws {
        defer { folder.remove() }
        try await launch().start(upload)
        session.appEnds()
        session.end(upload.id, with: .success(answer))

        let transport = launch()
        #expect(await transport.knownUploads() == [upload.id])
        async let response = transport.response(to: upload.id)
        session.tellEverything()

        #expect(try await response == answer)
        #expect(session.requests.count == 1)
    }

    /// iOS tells only once. So an answer that the app got, and had no time to act on, has to be there the next time.
    @Test func anAnswerOutlivesTheAppThatGotIt() async throws {
        defer { folder.remove() }
        let before = launch()
        try await before.start(upload)
        session.end(upload.id, with: .success(answer))
        session.appEnds()

        let transport = launch()

        #expect(await transport.knownUploads() == [upload.id])
        #expect(try await transport.response(to: upload.id) == answer)
    }

    @Test func anUploadThatsStillGoingAfterARelaunchIsWaitedFor() async throws {
        defer { folder.remove() }
        try await launch().start(upload)
        session.appEnds()

        let transport = launch()
        session.tellEverything()
        async let response = transport.response(to: upload.id)
        await transport.collectAnswers()
        session.end(upload.id, with: .success(answer))

        #expect(try await response == answer)
    }

    /// Such as after the app was force-quit, which stops its uploads, or after a day without a connection.
    @Test func anUploadThatFailedWithTheAppGoneIsAnError() async throws {
        defer { folder.remove() }
        try await launch().start(upload)
        session.appEnds()
        session.end(upload.id, with: .failure(URLError(.cancelled)))

        let transport = launch()
        session.tellEverything()

        await #expect(throws: URLError(.cancelled)) {
            try await transport.response(to: upload.id)
        }
    }

    /// The app died between writing it down and handing it over, or iOS lost it. Waiting for it would be for ever.
    @Test(arguments: [true, false])
    func anUploadThatIOSKnowsNothingOfIsGivenUp(saysItToldEverything: Bool) async throws {
        defer { folder.remove() }
        try await launch().start(upload)
        session.appEnds()
        let other = FakeUploadSession()

        let transport = BackgroundUploadTransport(session: other, records: folder.records, clock: clock)
        if saysItToldEverything {
            other.tellEverything()
        } else {
            #expect(await clock.waitForSleep(number: 1) == 10)
            clock.finishLatestSleep()
        }

        await #expect(throws: URLError(.networkConnectionLost)) {
            try await transport.response(to: upload.id)
        }
    }

    /// As before a sign-in, where nothing may go on for the account before.
    @Test func discardingReachesAnUploadFromAnEarlierRun() async throws {
        defer { folder.remove() }
        try await launch().start(upload)
        session.appEnds()

        let transport = launch()
        await transport.discard(upload.id)

        #expect(session.cancelled == [upload.id])
        #expect(await session.uploadsUnderWay().isEmpty)
        #expect(folder.names.isEmpty)
    }

    @Test func discardingEndsTheWaitForAnAnswer() async throws {
        defer { folder.remove() }
        let transport = launch()
        try await transport.start(upload)
        let waiting = Task { [upload] in
            try await transport.response(to: upload.id)
        }

        await transport.discard(upload.id)

        await #expect(throws: UploadTransportError.unknownUpload) {
            try await waiting.value
        }
        // A late word from iOS writes nothing down again.
        session.end(upload.id, with: .success(answer))
        #expect(folder.names.isEmpty)
    }

    /// The app died just after it forgot an upload, and before it could stop it.
    @Test func anUploadWithoutARecordIsStoppedAtLaunch() async throws {
        defer { folder.remove() }
        try session.start(upload)

        let transport = launch()

        #expect(await eventually { session.cancelled == [upload.id] })
        #expect(await transport.knownUploads().isEmpty)
    }

    /// A record that can't be read must not become an upload that nobody looks for.
    @Test func aBrokenRecordCountsAsUnderWay() async throws {
        defer { folder.remove() }
        try await launch().start(upload)
        let file = folder.records.directory.appending(path: upload.id.uuidString)
        try Data("not a record".utf8).write(to: file)

        #expect(await launch().knownUploads() == [upload.id])
    }

    /// iOS keeps the request, which has it. That's reason enough not to write it down once more.
    @Test func theTokenIsNeverWrittenDown() async throws {
        defer { folder.remove() }
        try await launch().start(upload)

        #expect(!folder.names.isEmpty)
        #expect(!folder.contents.contains("secret-token"))
    }

    @Test func theRecordsStayOutOfBackups() async throws {
        defer { folder.remove() }
        try await launch().start(upload)

        let values = try folder.records.directory.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    /// iOS takes the app's word for it that it's done, and may freeze it at once.
    @Test func collectingWaitsUntilIOSHasToldEverything() async throws {
        defer { folder.remove() }
        try await launch().start(upload)
        session.appEnds()
        session.end(upload.id, with: .success(answer))
        let transport = launch()

        let collecting = Task {
            await transport.collectAnswers()
            return folder.contents.contains("429")
        }
        session.tellEverything()

        #expect(await collecting.value)
    }
}
