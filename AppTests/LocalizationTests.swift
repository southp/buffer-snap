import BufferSnapCore
import Foundation
import Testing

@testable import BufferSnap

struct LocalizationTests {
    /// The String Catalog's English is what an iPhone in English shows, and Info.plist's is what's reviewed in
    /// `App/target.yml`. A catalog entry without English would show the key itself in iOS's prompt.
    @Test(arguments: [
        "NSCameraUsageDescription", "NSMicrophoneUsageDescription", "NSSpeechRecognitionUsageDescription",
    ])
    func thePromptsSayTheSameInTheCatalogAndInfoPlist(key: String) throws {
        let inInfoPlist = try #require(Bundle.main.infoDictionary?[key] as? String)
        let inCatalog = Bundle.main.localizedString(forKey: key, value: nil, table: "InfoPlist")

        #expect(inCatalog == inInfoPlist)
    }

    /// Two sentences that are put together have a space between them in English only.
    @Test func chineseSentencesHaveNoSpaceBetween() throws {
        let capture = Capture(
            kind: .photo,
            status: .failed,
            batchID: UUID(),
            media: [CaptureMedia(fileName: "a", kind: .gif, byteCount: 1)],
            failure: .mediaTooLarge
        )
        let batch = try #require(CaptureBatch.batches(of: [capture], window: 300).first)
        let detail = try #require(BatchFailureMessage(batch).detail)

        #expect(detail.text(in: .traditionalChinese) == "Buffer 接受的 GIF 上限為 15 MB。請分享較小的檔案。然後刪除這一筆。")
    }

    /// Markdown doesn't end a bold part after full-width punctuation, and then shows its asterisks.
    @Test func boldPartsEnd() throws {
        let url = try #require(
            Bundle.main.url(
                forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: "zh-Hant"))
        let texts = try #require(NSDictionary(contentsOf: url) as? [String: String])
        // The keys are the English texts.
        let bold = (Array(texts.keys) + Array(texts.values)).filter { $0.contains("**") }

        #expect(!bold.isEmpty)
        for text in bold {
            #expect(!String(try AttributedString(markdown: text).characters).contains("*"), "\(text)")
        }
    }
}
