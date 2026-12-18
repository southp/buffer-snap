import BufferSnapCore
import Foundation
import Testing

/// The ways to capture that the guide starts with, and what it says about combining them.
struct CaptureMethodTests {
    private let locale = Locale(identifier: "en_US")

    @Test func thereAreThreeWaysInOrder() {
        #expect(CaptureMethod.allCases == [.say, .snap, .share])
        #expect(CaptureMethod.allCases.map { String(localized: $0.title) } == ["Say It", "Snap It", "Share It"])
        #expect(
            CaptureMethod.allCases.map { String(localized: $0.summary) } == [
                "Dictate an Idea listens without opening BufSnap.",
                "Snap an Idea opens BufSnap on its camera. Tap for a picture, hold for a clip.",
                "Send pictures and videos from Photos or another app.",
            ])
    }

    /// Each control has its way, and sharing needs none.
    @Test func everyControlHasItsWay() {
        #expect(CaptureMethod.allCases.map(\.control) == [.dictateAnIdea, .snapAnIdea, nil])
        #expect(CaptureMethod.allCases.compactMap(\.control) == CaptureControl.allCases)
    }

    /// It names the time that's set, not always 5 minutes.
    @Test func combiningNamesTheTimeThatsSet() {
        let texts = [BatchWindow.standard, 60, 15 * 60].map {
            String(localized: BatchWindow.explanation(of: $0, locale: locale))
        }

        #expect(
            texts == [
                "Pictures and words captured within 5 minutes of each other become one idea.",
                "Pictures and words captured within 1 minute of each other become one idea.",
                "Pictures and words captured within 15 minutes of each other become one idea.",
            ])
    }

    /// With batching off, nothing is combined, so it says how to change that instead of promising it.
    @Test func combiningIsntPromisedWhileItsOff() {
        #expect(
            String(localized: BatchWindow.explanation(of: BatchWindow.off, locale: locale))
                == """
                Batching is off, so each capture becomes its own idea. Turn it on in the account menu to combine \
                pictures and words.
                """)
    }
}
