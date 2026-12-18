import SwiftUI
import Testing
import WidgetKit

/// The widgets' faces, rendered to AppTests/__Snapshots__/WidgetViewTests/ at their size on the pinned iPhone 16, on
/// their own background with the Home Screen's corners. This shows a widget, not a whole Home Screen.
@MainActor
struct WidgetViewTests {
    /// The dictation widget: one button, with BufSnap's dictate symbol, that starts listening without opening the app.
    @Test func dictate() {
        assertScreenSnapshot(of: dictateWidget, named: "dictate")
    }

    /// Sun stays Sun in dark mode, and so does the ink on it.
    @Test func dictateDark() {
        assertScreenSnapshot(of: dictateWidget, named: "dictate-dark", appearance: .dark)
    }

    /// A tinted or clear Home Screen draws the face in one color, by its shapes' opacity, without its Sun background.
    /// The circle is only an outline there, so the symbol stays visible. Rendered in ink on a light stand-in, before
    /// the system tints it.
    @Test func dictateTinted() {
        let tinted = DictateWidgetView()
            .environment(\.widgetRenderingMode, .accented)
        assertScreenSnapshot(of: framed(tinted, background: Color(white: 0.9)), named: "dictate-tinted")
    }

    /// StandBy and the Lock Screen draw the face vibrant: one color by opacity too, so it takes the same outline path.
    @Test func dictateVibrant() {
        let vibrant = DictateWidgetView()
            .environment(\.widgetRenderingMode, .vibrant)
        assertScreenSnapshot(of: framed(vibrant, background: Color(white: 0.9)), named: "dictate-vibrant")
    }

    /// The Snap an Idea widget: the same face, with BufSnap's snap symbol, that opens the camera.
    @Test func snap() {
        assertScreenSnapshot(of: snapWidget, named: "snap")
    }

    /// Like the dictation widget, it stays Sun in dark mode.
    @Test func snapDark() {
        assertScreenSnapshot(of: snapWidget, named: "snap-dark", appearance: .dark)
    }

    /// On a tinted or clear Home Screen, the camera stays visible inside the circle's outline.
    @Test func snapTinted() {
        let tinted = SnapWidgetView()
            .environment(\.widgetRenderingMode, .accented)
        assertScreenSnapshot(of: framed(tinted, background: Color(white: 0.9)), named: "snap-tinted")
    }

    /// Vibrant, as in StandBy, it takes the same outline path.
    @Test func snapVibrant() {
        let vibrant = SnapWidgetView()
            .environment(\.widgetRenderingMode, .vibrant)
        assertScreenSnapshot(of: framed(vibrant, background: Color(white: 0.9)), named: "snap-vibrant")
    }

    /// The Lock Screen's round face, vibrant over a wallpaper. The Lock Screen draws its widgets light on dark,
    /// whatever the iPhone's appearance, and blends them with the wallpaper itself, which only a screenshot shows.
    @Test func snapLockScreen() {
        assertScreenSnapshot(
            of: lockScreen(SnapLockScreenView(), wallpaper: Color(white: 0.15)), named: "snapLockScreen",
            appearance: .dark)
    }
    private var dictateWidget: some View {
        framed(DictateWidgetView(), background: CaptureWidgetBackground())
    }

    private var snapWidget: some View {
        framed(SnapWidgetView(), background: CaptureWidgetBackground())
    }

    /// A Lock Screen's round widget, 72 points on iPhone 16, on a patch of wallpaper. `AccessoryWidgetBackground` draws
    /// nothing outside the Lock Screen, so a translucent circle stands in for it.
    private func lockScreen(_ face: some View, wallpaper: Color) -> some View {
        face
            .environment(\.widgetRenderingMode, .vibrant)
            .frame(width: 72, height: 72)
            .background(.white.opacity(0.25), in: .circle)
            .clipShape(.circle)
            .padding(43)
            .background(wallpaper, in: .rect(cornerRadius: 22, style: .continuous))
    }

    private func framed(_ face: some View, background: some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return
            face
            .padding(16)
            .frame(width: 158, height: 158)
            .background {
                background
            }
            .containerShape(shape)
            .clipShape(shape)
    }
}
