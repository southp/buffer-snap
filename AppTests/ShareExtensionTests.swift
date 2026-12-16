import Foundation
import Testing

/// The share extension as it's embedded in the app.
struct ShareExtensionTests {
    /// The share extension must never sign in, talk to Buffer or write the captures, so none of that is in its code:
    /// `docs/decisions/164-the-extension-links-only-the-inbox.md`. The widget links all of BufferSnapCore, which shows
    /// that this would find it.
    @Test(arguments: ["OAuthAuthService", "GraphQLBufferClient", "JSONFileCaptureStore", "https://api.buffer.com"])
    func itHasNothingThatSendsOrWritesCaptures(type: String) throws {
        #expect(try !code(of: "BufferSnapShare").contains { $0.contains(Data(type.utf8)) })
        #expect(try code(of: "BufferSnapWidget").contains { $0.contains(Data(type.utf8)) })
    }

    /// Offered for pictures and videos, and nothing else.
    @Test func itTakesPicturesAndVideos() throws {
        let info = try #require(
            Bundle.appExtension("BufferSnapShare").object(forInfoDictionaryKey: "NSExtension") as? [String: Any])
        let attributes = try #require(info["NSExtensionAttributes"] as? [String: Any])
        let rule = try #require(attributes["NSExtensionActivationRule"] as? [String: Int])

        #expect(
            rule == [
                "NSExtensionActivationDictionaryVersion": 1,
                "NSExtensionActivationSupportsImageWithMaxCount": 30,
                "NSExtensionActivationSupportsMovieWithMaxCount": 30,
            ])
    }

    /// The executable, and the library that a Debug build puts the code in.
    private func code(of name: String) throws -> [Data] {
        let bundle = try Bundle.appExtension(name)
        let executable = try #require(bundle.executableURL)
        let library = bundle.bundleURL.appendingPathComponent("\(name).debug.dylib")
        return try [executable, library].filter { FileManager.default.fileExists(atPath: $0.path) }
            .map { try Data(contentsOf: $0, options: .mappedIfSafe) }
    }
}
