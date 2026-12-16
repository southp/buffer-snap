import BufferSnapCore
import Foundation
import Synchronization
import Testing

@testable import BufferSnap

/// What the app does once iOS has started it for a share's download. That iOS does is for an iPhone to show.
struct ShareWakeUpTests {
    private let inbox = InMemoryMediaInbox()

    private func makeEnvironment(window: TimeInterval = 300) -> AppEnvironment {
        AppEnvironment(
            captureStore: InMemoryCaptureStore(),
            mediaInbox: inbox,
            auth: MockAuthService(hasSavedSession: true),
            bufferClient: MockBufferClient(),
            connectivity: MockConnectivityMonitor(),
            batchWindow: InMemoryBatchWindowSetting(window: window)
        )
    }

    private func share(at date: Date) async throws {
        let writer = await inbox.start(from: .share, at: date)
        try writer.add(copying: URL(filePath: "/picture.jpg"))
        try writer.complete(at: date)
    }

    /// The share waits for its window like any capture, and the app is woken again when that ends.
    @Test func aShareIsTakenInAndTheNextWakeUpIsWhenItsDue() async throws {
        let environment = makeEnvironment()
        let shared = Date.now - 20
        try await share(at: shared)
        let asked = Mutex<[Date]>([])

        await BackgroundSubmission.takeInShare(
            to: environment, ask: { date in asked.withLock { $0.append(date) } }, finishDownload: {})

        let captures = try await environment.captureStore.all()
        #expect(captures.map(\.status) == [.pending])
        #expect(captures.first?.media?.count == 1)
        let last = try #require(asked.withLock { $0.last })
        #expect(abs(last.timeIntervalSince(shared + 300)) < 1)
    }

    /// iOS may let the app go at any time, so a wake-up is asked for before anything that takes time.
    @Test func withNothingToTakeInAWakeUpIsStillAskedFor() async throws {
        let environment = makeEnvironment()
        let asked = Mutex<[Date]>([])

        await BackgroundSubmission.takeInShare(
            to: environment, ask: { date in asked.withLock { $0.append(date) } }, finishDownload: {})

        #expect(asked.withLock { $0.count } == 1)
        #expect(try await environment.captureStore.all().isEmpty)
    }

    /// The download may have nothing to say. The share is in the list all the same, and the app stays awake until the
    /// session is let go of.
    @Test func theShareDoesntWaitForTheDownload() async throws {
        let environment = makeEnvironment()
        try await share(at: .now - 20)
        let wasTakenInFirst = Mutex(false)

        let finishDownload: @Sendable () async -> Void = {
            while (try? await environment.captureStore.all().isEmpty) == true, !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(5))
            }
            wasTakenInFirst.withLock { $0 = true }
        }

        await BackgroundSubmission.takeInShare(to: environment, ask: { _ in }, finishDownload: finishDownload)

        #expect(wasTakenInFirst.withLock { $0 })
    }
}
