import SwiftUI
import UIKit

extension View {
    /// Covers the whole app with the Doodle Bulb on paper while it's off screen, sheets and alerts included.
    ///
    /// iOS takes a picture of an app as it leaves the screen, and shows it in the app switcher and while it starts the
    /// app. With the list in it, a press of Snap an Idea started with the list
    /// (`docs/decisions/165-doodle-bulb-off-screen.md`).
    func coveredOffScreen() -> some View {
        modifier(OffScreenCover())
    }
}

private struct OffScreenCover: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @State private var cover: SplashView?

    func body(content: Content) -> some View {
        content
            .onChange(of: scenePhase) { _, phase in
                // Gone as soon as the app is on its way back, so whoever opens it never sees it go.
                cover?.removeFromSuperview()
                cover = phase == .background ? Self.coverWindow() : nil
            }
    }

    /// On top of everything in the app's window, as a sheet is drawn above all that SwiftUI could put over the list.
    private static func coverWindow() -> SplashView? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let window = scenes.lazy.compactMap(\.keyWindow).first else {
            return nil
        }
        let cover = SplashView(frame: window.bounds)
        cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(cover)
        return cover
    }
}

/// The same as the launch screen in `App/Info.plist`, so nothing moves when one takes over from the other. In UIKit,
/// which has it drawn by the time iOS takes its picture.
final class SplashView: UIView {
    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = UIColor(named: "Paper")
        isAccessibilityElement = false
        let bulb = UIImageView(image: UIImage(named: "DoodleBulb"))
        bulb.translatesAutoresizingMaskIntoConstraints = false
        addSubview(bulb)
        NSLayoutConstraint.activate([
            bulb.centerXAnchor.constraint(equalTo: centerXAnchor),
            bulb.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Never in a storyboard")
    }
}
