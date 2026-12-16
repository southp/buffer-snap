import BufferSnapCore
import Foundation
import Testing

/// Whatever moment the app or the share extension dies at, the next launch has every whole file exactly once.
struct MediaIntakeCrashTests {
    private static let steps: [Crash.Step] = [
        .closedTheEntries, .copiedFile(1), .copiedFile(10), .copiedFile(14), .aboutToSave, .saved, .removedTheEntry,
    ]

    private let fixture: MediaIntakeFixture

    init() throws {
        fixture = try MediaIntakeFixture()
    }

    /// Takes in again after a crash, and checks that it all ends up as if there had been none.
    private func expectEverythingOnce(_ expected: [[String]]) async throws {
        let app = fixture.launch()
        await app.intake.takeIn()
        await app.intake.takeIn()

        #expect(try await fixture.savedContents() == expected)
        #expect(try fixture.inboxFolders().isEmpty)
        // Copies from before the crash go too. These files aren't real pictures, so they have no thumbnails.
        await app.store.cleanUp()
        #expect(try fixture.savedFileCount() == expected.joined().count)
    }

    @Test(arguments: steps)
    func afterACrashTheNextLaunchFinishes(step: Crash.Step) async throws {
        defer { fixture.files.remove() }
        try await fixture.share(contents(14))

        await fixture.launchAndCrash(at: step)

        try await expectEverythingOnce([contents(10), ["a11", "a12", "a13", "a14"]])
    }

    /// Before the write nothing is saved, and after it everything is, so the second launch can crash there too.
    @Test(arguments: steps.dropLast(2), steps)
    func twoCrashesInARowAreNoDifferent(first: Crash.Step, second: Crash.Step) async throws {
        defer { fixture.files.remove() }
        try await fixture.share(contents(14))

        await fixture.launchAndCrash(at: first)
        await fixture.launchAndCrash(at: second)

        try await expectEverythingOnce([contents(10), ["a11", "a12", "a13", "a14"]])
    }

    /// With two shares, a crash after the first is saved leaves the second to do.
    @Test func aCrashBetweenTwoSharesLosesNeither() async throws {
        defer { fixture.files.remove() }
        try await fixture.share(contents(2, "a"), completedAt: fixture.now - 2)
        try await fixture.share(contents(3, "b"), completedAt: fixture.now - 1)

        await fixture.launchAndCrash(at: .copiedFile(4))

        #expect(try await fixture.savedContents() == [contents(2, "a")])
        try await expectEverythingOnce([contents(2, "a"), contents(3, "b")])
    }

    /// The parts are saved in one write, so a crash can't cause this. If it ever happens, only what's missing is added.
    @Test(arguments: [0, 1])
    func ifOnlyOnePartWasSavedTheOtherFollows(lost: Int) async throws {
        defer { fixture.files.remove() }
        try await fixture.share(contents(14))
        await fixture.launchAndCrash(at: .saved)
        let parts = try await fixture.captures.all().sorted { $0.createdAt < $1.createdAt }
        try await fixture.captures.delete(id: parts[lost].id)

        let app = fixture.launch()
        await app.intake.takeIn()

        #expect(try await fixture.savedContents() == [contents(10), ["a11", "a12", "a13", "a14"]])
        let after = try await fixture.captures.all().sorted { $0.createdAt < $1.createdAt }
        #expect(after.map(\.id) == parts.map(\.id))
        #expect(after[1 - lost] == parts[1 - lost])
    }

    /// Sent before the entry's deletion got its second chance: it's in Buffer, so it mustn't go again.
    @Test func aCaptureThatWasSentAfterACrashIsntMadeAgain() async throws {
        defer { fixture.files.remove() }
        try await fixture.share(contents(1))
        await fixture.launchAndCrash(at: .saved)
        try await fixture.captures.setStatus(.submitted, ids: Set(fixture.captures.all().map(\.id)))

        await fixture.launch().intake.takeIn()

        #expect(try await fixture.captures.all().map(\.status) == [.submitted])
        #expect(try fixture.inboxFolders().isEmpty)
    }

    /// The extension died with some files whole, one half written, and the rest still to come.
    @Test(arguments: [0, 1, 12])
    func aShareThatWasCutShortGivesItsWholeFiles(count: Int) async throws {
        defer { fixture.files.remove() }
        let whole = count == 0 ? [] : contents(count)
        let started = fixture.now - 60 * 60
        let writer = try await fixture.extensionInbox.start(from: .share, at: started)
        for content in whole {
            try writer.add(Data(content.utf8), fileExtension: "jpg")
        }
        let folder = fixture.inboxDirectory.appending(path: try #require(try fixture.inboxFolders().first))
        try Data("half".utf8).write(to: folder.appending(path: "\(count + 1).jpg.partial"))

        await fixture.launch().intake.takeIn()

        #expect(try await fixture.savedContents().joined().elementsEqual(whole))
        #expect(try await fixture.captures.all().map(\.createdAt).min() == (count == 0 ? nil : started))
        #expect(try fixture.inboxFolders().isEmpty)
    }

    /// The app died with the camera open. The next launch has the shots, and this one leaves them to the camera.
    @Test func aCameraSessionThatWasCutShortIsTakenInAtTheNextLaunch() async throws {
        defer { fixture.files.remove() }
        let app = fixture.launch()
        let camera = try await app.inbox.start(from: .camera, at: fixture.now - 10)
        try camera.add(Data("a1".utf8), fileExtension: "jpg")
        await app.intake.takeIn()
        #expect(try await fixture.captures.all().isEmpty)
        try camera.add(Data("a2".utf8), fileExtension: "jpg")

        try await expectEverythingOnce([["a1", "a2"]])
        #expect(try await fixture.captures.all().map(\.createdAt) == [fixture.now - 10])
    }
}
