import SwiftUI
import Testing
import UIKit

@testable import BufferSnap

/// What iOS keeps as its picture of the app, for the app switcher and for while it starts the app.
@MainActor
struct OffScreenCoverTests {
    @Test func splash() {
        assertScreenSnapshot(of: Splash().ignoresSafeArea(), named: "splash")
    }

    @Test func splashDark() {
        assertScreenSnapshot(of: Splash().ignoresSafeArea(), named: "splash-dark", appearance: .dark)
    }

    /// The two have to look the same, so the launch screen names the same color and picture.
    @Test func theLaunchScreenIsTheSame() {
        let launchScreen = Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen") as? [String: String]

        #expect(launchScreen == ["UIColorName": "Paper", "UIImageName": "DoodleBulb"])
    }

    private struct Splash: UIViewRepresentable {
        func makeUIView(context: Context) -> SplashView {
            SplashView()
        }

        func updateUIView(_ view: SplashView, context: Context) {}
    }
}
