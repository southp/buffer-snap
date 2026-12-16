import BufferSnapCore
import BufferSnapInbox
import Foundation
import Synchronization
import Testing

/// The download that starts the app after a share, short of what only iOS does.
struct WakeUpDownloadTests {
    private let start = Date(timeIntervalSinceReferenceDate: 1_000_000)

    // MARK: - The session

    @Test func iOSDoesItForTheAppRightAway() {
        let identifier = WakeUpDownload.newIdentifier()
        let configuration = WakeUpDownload.configuration(identifier: identifier)

        #expect(configuration.identifier == identifier)
        #expect(configuration.sharedContainerIdentifier == SharedStorage.groupID)
        #expect(configuration.sessionSendsLaunchEvents)
        #expect(!configuration.isDiscretionary)
    }

    @Test func nothingIsKept() {
        let configuration = WakeUpDownload.configuration(identifier: WakeUpDownload.newIdentifier())

        #expect(configuration.httpCookieStorage == nil)
        #expect(!configuration.httpShouldSetCookies)
        #expect(configuration.urlCredentialStorage == nil)
        #expect(configuration.urlCache == nil)
        #expect(configuration.requestCachePolicy == .reloadIgnoringLocalCacheData)
    }

    /// The same request for everyone, every time.
    @Test func theRequestSaysNothingAboutThePersonOrTheShare() throws {
        let configuration = WakeUpDownload.configuration(identifier: WakeUpDownload.newIdentifier())
        let address = try #require(URLComponents(string: WakeUpDownload.address))

        #expect(address.scheme == "https")
        #expect(address.query == nil)
        #expect(address.fragment == nil)
        #expect(address.user == nil)
        #expect(
            configuration.httpAdditionalHeaders as? [String: String]
                == ["User-Agent": "BufSnap", "Accept-Language": "en"])
    }

    /// Two processes must never use one session at once, and the app has an upload session too.
    @Test func eachShareHasASessionThatOnlyTheWakeUpAnswersTo() {
        let first = WakeUpDownload.newIdentifier()
        let second = WakeUpDownload.newIdentifier()

        #expect(first != second)
        #expect(WakeUpDownload.matches(first))
        #expect(WakeUpDownload.matches(second))
        #expect(!WakeUpDownload.matches(URLSessionConfiguration.uploadsIdentifier))
        #expect(!first.hasPrefix(URLSessionConfiguration.uploadsIdentifier))
    }

    // MARK: - The end of it

    /// Whatever iOS has to tell, or if it never does: the session is let go of, and nothing waits for long.
    @Test func finishingGivesUpOnIOSAfterAWhile() async {
        await WakeUpDownload.finish(.ephemeral, within: .milliseconds(10))
    }

    /// Such as without a connection, or if the file is gone. The share is in the inbox already.
    @Test func aDownloadThatFailsOnlyEnds() async {
        let (asked, isAsked) = AsyncStream<URLRequest>.makeStream()
        FailingSite.onRequest.withLock { $0 = { isAsked.yield($0) } }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FailingSite.self]

        WakeUpDownload.start(noSoonerThan: start, configuration: configuration)

        for await request in asked {
            #expect(request.url?.absoluteString == WakeUpDownload.address)
            #expect(request.httpMethod == "GET")
            #expect(request.httpBody == nil)
            break
        }
    }

    // MARK: - How often

    private func downloads() -> (WakeUpDownloads, starts: () -> [Date]) {
        let starts = Recorder()
        return (WakeUpDownloads { starts.add($0) }, { starts.dates })
    }

    /// Late enough for the extension to be suspended by then.
    @Test func itStartsALittleAfterTheShare() {
        let (downloads, starts) = downloads()

        downloads.ask(at: start)

        #expect(starts() == [start + 20])
    }

    /// The app takes in everything that's there, so one is enough. Closing the sheet asks again too.
    @Test func severalSharesInARowStartOne() {
        let (downloads, starts) = downloads()

        for seconds in [0, 1.2, 5, 9] {
            downloads.ask(at: start + seconds)
        }

        #expect(starts() == [start + 20])
    }

    /// The first one could end while the extension is still busy with this share.
    @Test func aShareJustBeforeItStartsGetsItsOwn() {
        let (downloads, starts) = downloads()

        downloads.ask(at: start)
        downloads.ask(at: start + 10)

        #expect(starts() == [start + 20, start + 30])
    }

    /// "Not all saved" stays until it's closed, and the extension runs all that time.
    @Test func closingTheSheetLateStartsAnother() {
        let (downloads, starts) = downloads()

        downloads.ask(at: start)
        downloads.ask(at: start + 60)

        #expect(starts() == [start + 20, start + 80])
    }

    @Test func aClockThatWasSetBackDoesntStopIt() {
        let (downloads, starts) = downloads()

        downloads.ask(at: start)
        downloads.ask(at: start - 3600)

        #expect(starts() == [start + 20, start - 3600 + 20])
    }
}

private final class Recorder: Sendable {
    private let all = Mutex<[Date]>([])

    var dates: [Date] {
        all.withLock { $0 }
    }

    func add(_ date: Date) {
        all.withLock { $0.append(date) }
    }
}

/// A site that can't be reached.
private final class FailingSite: URLProtocol {
    static let onRequest = Mutex<(@Sendable (URLRequest) -> Void)?>(nil)

    override static func canInit(with request: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        Self.onRequest.withLock { $0 }?(request)
        client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
    }

    override func stopLoading() {}
}
