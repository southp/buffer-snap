import BufferSnapCore
import Foundation
import Testing

/// The support page (`site/support/index.html`) gives the same steps as the guide, word for word, so nobody who reads
/// both wonders which one is right. Read from the repo, next to this package.
struct SupportPageTests {
    /// The ways to capture, and the batching window as it is unless someone changes it.
    @Test func namesTheSameWaysToCapture() throws {
        let page = try supportPage()

        for method in CaptureMethod.allCases {
            let item = "<strong>\(String(localized: method.title)):</strong> \(String(localized: method.summary))"
            #expect(page.contains(item))
        }
        let explanation = BatchWindow.explanation(of: BatchWindow.standard, locale: Locale(identifier: "en_US"))
        #expect(page.contains(String(localized: explanation)))
    }

    @Test(arguments: ControlPlacement.allCases)
    func givesTheSameStepsForAControl(placement: ControlPlacement) throws {
        let steps = placement.steps(for: .dictateAnIdea)

        #expect(try supportPage().contains(sentences(steps)))
    }

    @Test(arguments: SharingGuide.allCases)
    func givesTheSameStepsForSharing(part: SharingGuide) throws {
        let page = try supportPage()

        #expect(page.contains(sentences(part.steps)))
        if let reason = part.reason {
            #expect(page.contains(String(localized: reason)))
        }
    }

    private func sentences(_ steps: [GuideStep]) -> String {
        steps.map { String(localized: $0.text) }.joined(separator: " ")
    }

    private func supportPage() throws -> String {
        // This file is five folders down: Packages/BufferSnapCore/Tests/BufferSnapCoreTests/.
        let repo = (0..<5).reduce(URL(filePath: #filePath)) { url, _ in
            url.deletingLastPathComponent()
        }
        return try String(contentsOf: repo.appending(path: "site/support/index.html"), encoding: .utf8)
    }
}
