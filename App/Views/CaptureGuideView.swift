import BufferSnapCore
import SwiftUI

/// The guide's first page: the three ways to capture, each opening its own page, and above them what makes them worth
/// having together, that pictures and words captured close together become one idea
/// (`docs/decisions/166-the-guide-starts-with-three-ways.md`).
///
/// Stateless: `CaptureGuideScreen` opens the pages.
struct CaptureGuideView: View {
    /// How close together captures must be to become one idea, in seconds. 0 is off.
    let batchWindow: TimeInterval
    /// Called when the user picks a way to capture.
    let onChoose: (CaptureMethod) -> Void
    /// Called when the user is done.
    let onDone: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        List {
            Section {
                ScreenTitle("How to Capture")
                GuideIntro(text: Text(BatchWindow.explanation(of: batchWindow, locale: locale)))
                if batchWindow > BatchWindow.off {
                    OneIdeaSketch()
                        .frame(maxWidth: .infinity)
                        .guideRow(top: 0, bottom: 8)
                }
            }
            Section {
                let methods = CaptureMethod.allCases
                ForEach(Array(methods.enumerated()), id: \.element) { index, method in
                    Button {
                        onChoose(method)
                    } label: {
                        CaptureMethodRow(method: method)
                    }
                    .buttonStyle(.plain)
                    .cardRow(CardPart(index: index, count: methods.count))
                }
            }
        }
        .paperInkScreen(title: "How to Capture")
        .toolbar {
            ChipToolbarItem(placement: .topBarTrailing) {
                Button("Done", action: onDone)
                    .buttonStyle(.paperInkChip)
            }
        }
    }
}

/// The guide's container: opens each way's page and closes the sheet.
struct CaptureGuideScreen: View {
    let batchWindow: TimeInterval

    @State private var path: [CaptureMethod] = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack(path: $path) {
            CaptureGuideView(batchWindow: batchWindow, onChoose: { path.append($0) }, onDone: close)
                .navigationDestination(for: CaptureMethod.self) { method in
                    if let control = method.control {
                        ControlGuideScreen(control: control, onDone: close)
                    } else {
                        SharingGuideView(animatesSketches: !reduceMotion, onDone: close)
                    }
                }
        }
        .tint(Theme.ink)
    }

    /// Closes the whole guide, from any page. A page's own `dismiss` would only go back.
    private func close() {
        dismiss()
    }
}

/// A way to capture: its symbol, its name and what it does. At the accessibility text sizes, the symbol goes above the
/// text, which needs the whole width by then.
private struct CaptureMethodRow: View {
    let method: CaptureMethod

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        badge
                        Spacer()
                        chevron
                    }
                    text
                }
            } else {
                HStack(spacing: 14) {
                    badge
                    text
                    chevron
                }
            }
        }
        .contentShape(.rect)
    }

    private var badge: some View {
        CaptureMethodBadge(method: method, diameter: 40)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(method.title)
                .font(.inter(.headline, weight: .bold))
                .foregroundStyle(Theme.ink)
            Text(method.summary)
                .font(.inter(.subheadline))
                .foregroundStyle(Theme.muted)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.inter(.footnote, weight: .bold))
            .foregroundStyle(Theme.ink)
            .accessibilityHidden(true)
    }
}

/// A way to capture's symbol, on Sun: its control's own, or iOS's for sharing. Decorative, next to text that names it.
struct CaptureMethodBadge: View {
    let method: CaptureMethod
    let diameter: CGFloat

    var body: some View {
        Badge(diameter: diameter) {
            symbol
                .font(.inter(diameter < 36 ? .footnote : .title3, weight: .bold))
        }
        .accessibilityHidden(true)
    }

    private var symbol: Image {
        if let control = method.control {
            Image(decorative: control.symbolName)
        } else {
            Image(systemName: "square.and.arrow.up")
        }
    }
}

/// A picture and words, then both in one idea. A fixed drawing, like the steps' sketches, and decorative: the text
/// above it says the same.
private struct OneIdeaSketch: View {
    var body: some View {
        HStack(spacing: 12) {
            part {
                picture
            }
            sign("plus")
            part {
                words
            }
            sign("arrow.right")
            card(width: 84) {
                HStack(spacing: 8) {
                    picture
                    words
                }
            }
        }
        .padding(.trailing, Theme.chipShadow)
        .accessibilityHidden(true)
    }

    private var picture: some View {
        Image(systemName: "photo")
            .font(.system(size: 22, weight: .semibold))
            .foregroundStyle(Theme.tomatoText)
            .frame(width: 30)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach([26, 20, 24], id: \.self) { width in
                Capsule()
                    .fill(Theme.ink)
                    .frame(width: CGFloat(width), height: 3.5)
            }
        }
        .frame(width: 28, alignment: .leading)
    }

    private func part(@ViewBuilder content: () -> some View) -> some View {
        card(width: 48, content: content)
    }

    private func card(width: CGFloat, @ViewBuilder content: () -> some View) -> some View {
        content()
            .frame(width: width, height: 48)
            .background {
                OutlinedShape(
                    shape: RoundedRectangle(cornerRadius: 10, style: .continuous),
                    shadow: Theme.chipShadow
                )
            }
    }

    private func sign(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 16, weight: .heavy))
            .foregroundStyle(Theme.ink)
    }
}
