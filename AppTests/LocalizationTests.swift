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
}
