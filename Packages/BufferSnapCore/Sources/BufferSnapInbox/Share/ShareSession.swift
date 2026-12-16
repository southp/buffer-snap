import Foundation
import OSLog
import Observation

/// One share, from the moment BufSnap is tapped in the share sheet until it says how that went:
/// `docs/decisions/164-what-a-share-says.md`.
///
/// It writes to the inbox and nothing else. What becomes of it there is up to the app.
@Observable @MainActor
public final class ShareSession {
    public enum Phase: Sendable, Equatable {
        /// It's at number `number` of `total`.
        case saving(number: Int, total: Int)
        /// Every picture and video is whole in the inbox, and the app can take them in.
        case saved(count: Int)
        /// The same, but only for some of them. `missing` has the numbers of the others, counted from 1 in the order
        /// they were selected, so that someone can share those again.
        case savedSome(saved: Int, total: Int, missing: [ClosedRange<Int>], ShareProblem)
        case notSaved(total: Int, ShareProblem)
        /// Nothing is left of it.
        case cancelled
    }

    public private(set) var phase: Phase
    /// The one it's at is taking long enough to say why.
    public private(set) var isTakingLong = false
    /// Something else came along that isn't saved, such as a link or text.
    public let leavesSomethingOut: Bool

    private let items: [any SharedItem]
    private let inbox: () throws -> any MediaInbox
    private let now: () -> Date
    private let wait: @Sendable () async throws -> Void
    private var task: Task<Void, Never>?

    /// - Parameters:
    ///   - items: In the order they were selected, which is the order they have in the idea.
    ///   - inbox: Makes the inbox, which can fail.
    ///   - wait: Returns once it's been long enough to say why a file takes so long.
    public init(
        items: [any SharedItem],
        leavesSomethingOut: Bool = false,
        inbox: @escaping () throws -> any MediaInbox,
        now: @escaping () -> Date = { .now },
        wait: @escaping @Sendable () async throws -> Void = { try await Task.sleep(for: .seconds(3)) }
    ) {
        self.items = items
        self.leavesSomethingOut = leavesSomethingOut
        self.inbox = inbox
        self.now = now
        self.wait = wait
        phase = .saving(number: 1, total: items.count)
    }

    /// Saves everything, and returns once `phase` says how it went.
    public func run() async {
        let task = Task {
            phase = await save()
            isTakingLong = false
        }
        self.task = task
        await task.value
    }

    /// Stops, and takes back what's there. Does nothing once `phase` says that something is saved.
    public func cancel() {
        task?.cancel()
    }

    private func save() async -> Phase {
        guard !items.isEmpty else {
            return .notSaved(total: 0, .unreadable)
        }
        let writer: any MediaInboxWriter
        do {
            writer = try await inbox().start(from: .share, at: now())
        } catch {
            return .notSaved(total: items.count, reported(error))
        }
        var files: [InboxFile] = []
        var missing = Set(1...items.count)
        var problems: [ShareProblem] = []
        // One at a time: each may be a large video, and they keep their order.
        for (index, item) in items.enumerated() {
            phase = .saving(number: index + 1, total: items.count)
            do {
                files.append(try await save(item, to: writer))
                missing.remove(index + 1)
            } catch {
                problems.append(reported(error))
            }
            if Task.isCancelled {
                return await Self.discard(files, in: writer, at: now()) ? .cancelled : .notSaved(total: 0, .unclear)
            }
            if problems.contains(.iPhoneFull) {
                // The next one may have to download first, only to find no room either.
                break
            }
        }
        return await complete(writer, with: files, missing: missing, problems)
    }

    private func save(_ item: any SharedItem, to writer: any MediaInboxWriter) async throws -> InboxFile {
        isTakingLong = false
        let wait = wait
        let timer = Task {
            try await wait()
            try Task.checkCancellation()
            isTakingLong = true
        }
        defer { timer.cancel() }
        return try await item.save(to: writer)
    }

    private func complete(
        _ writer: any MediaInboxWriter, with files: [InboxFile], missing: Set<Int>, _ problems: [ShareProblem]
    ) async -> Phase {
        // What someone can do something about comes first.
        let problem = ShareProblem.allCases.first(where: problems.contains)
        guard !files.isEmpty else {
            // With no files in it, nothing comes of the entry.
            _ = await Self.discard([], in: writer, at: now())
            return .notSaved(total: items.count, problem ?? .other)
        }
        do {
            try await Self.complete(writer, at: now())
        } catch {
            // The app would take these in an hour from now. Nobody can tell when or whether to share them again, so
            // it's all or nothing.
            guard await Self.discard(files, in: writer, at: now()) else {
                return .notSaved(total: items.count, .unclear)
            }
            return .notSaved(total: items.count, problem ?? reported(error))
        }
        guard let problem else {
            return .saved(count: files.count)
        }
        return .savedSome(
            saved: files.count, total: items.count, missing: missing.sorted().joinedIntoRanges(), problem)
    }

    /// Off the main actor, like everything else that touches the disk.
    private nonisolated static func complete(_ writer: any MediaInboxWriter, at date: Date) async throws {
        do {
            try writer.complete(at: date)
        } catch {
            try writer.complete(at: date)
        }
    }

    /// Takes back everything. Returns whether it's certain that nothing comes of the entry.
    private nonisolated static func discard(
        _ files: [InboxFile], in writer: any MediaInboxWriter, at date: Date
    ) async -> Bool {
        var isGone = true
        for file in files {
            do {
                try writer.remove(file)
            } catch {
                isGone = false
            }
        }
        // An entry without files that isn't complete is harmless too. The app throws it away later.
        try? writer.complete(at: date)
        return isGone
    }

    private func reported(_ error: any Error) -> ShareProblem {
        let problem = ShareProblem(error, otherwise: .other)
        if !(error is CancellationError) {
            Logger.media.error("A share isn't complete: \(String(describing: problem), privacy: .public)")
        }
        return problem
    }
}

extension [Int] {
    /// Sorted numbers with those that follow each other as one range, as a full iPhone can leave out the last 20.
    fileprivate func joinedIntoRanges() -> [ClosedRange<Int>] {
        reduce(into: []) { ranges, number in
            if let last = ranges.last, last.upperBound == number - 1 {
                ranges[ranges.count - 1] = last.lowerBound...number
            } else {
                ranges.append(number...number)
            }
        }
    }
}

extension ShareSession.Phase {
    /// Whether the app has something to take in.
    public var hasSaved: Bool {
        switch self {
        case .saved, .savedSome:
            true
        case .saving, .notSaved, .cancelled:
            false
        }
    }
}
