import BufferSnapCore
import Foundation
import Testing

@testable import BufferSnap

/// The Chinese support page (`site/zh-Hant/support/index.html`) says what the app says in Chinese, word for word, like
/// the English one (`SupportPageTests`). Here and not in Core, whose tests have no String Catalog.
struct ChineseSupportPageTests {
    @Test func namesTheSameWaysToCapture() throws {
        let page = try supportPage()

        for method in CaptureMethod.allCases {
            #expect(page.contains("<strong>\(chinese(method.title))：</strong>\(chinese(method.summary))"))
        }
        #expect(
            page.contains(
                chinese(BatchWindow.explanation(of: BatchWindow.standard, locale: .traditionalChinese))))
    }

    @Test(arguments: ControlPlacement.allCases)
    func givesTheSameStepsForAControl(placement: ControlPlacement) throws {
        #expect(try supportPage().contains(sentences(placement.steps(for: .dictateAnIdea))))
    }

    @Test(arguments: SharingGuide.allCases)
    func givesTheSameStepsForSharing(part: SharingGuide) throws {
        let page = try supportPage()

        #expect(page.contains(sentences(part.steps)))
        if let reason = part.reason {
            #expect(page.contains(chinese(reason)))
        }
    }

    /// What the page quotes in 「」 is what the app shows, so that changing a text in the app changes it here too.
    @Test func quotesTheAppsTexts() throws {
        // iOS's own names, which the app doesn't use.
        let fromIOS = ["一般", "關於本機", "旁白"]
        let texts = try chineseTexts().map { $0.replacing("**", with: "") }

        let quotes = try supportPage().matches(of: /「([^」]+)」/).map { String($0.output.1) }

        #expect(quotes.count > 20)
        for quote in Set(quotes).subtracting(fromIOS) {
            // A whole text, a name in one, or the start of one, such as an error without what to do about it.
            let isInTheApp = texts.contains { text in
                text.hasPrefix(quote) || text.contains("「\(quote)」")
            }
            // An example of a text with a number in it.
            #expect(isInTheApp || quote == "缺少：#3", "\(quote)")
        }
    }

    /// The links in the catalog, such as Report a Problem's, open a page that's there, in both languages.
    @Test func linksOpenAPageOfTheSite() throws {
        let site = "https://southp.github.io/buffer-snap/"
        let links = try chineseTexts().filter { $0.hasPrefix(site) }

        #expect(links == ["\(site)zh-Hant/support/#report"])
        #expect(try supportPage().contains(#"id="report""#))
    }

    private func chineseTexts() throws -> [String] {
        let url = try #require(
            Bundle.main.url(
                forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: "zh-Hant"))
        return Array(try #require(NSDictionary(contentsOf: url) as? [String: String]).values)
    }

    private func chinese(_ resource: LocalizedStringResource) -> String {
        resource.text(in: .traditionalChinese)
    }

    private func sentences(_ steps: [GuideStep]) -> String {
        steps.map { chinese($0.text) }.joined()
    }

    private func supportPage() throws -> String {
        // This file is two folders down: AppTests/.
        let repo = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        return try String(contentsOf: repo.appending(path: "site/zh-Hant/support/index.html"), encoding: .utf8)
    }
}
