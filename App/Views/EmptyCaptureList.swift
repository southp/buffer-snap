import BufferSnapCore
import SwiftUI

/// What the list shows while there's nothing in it: the three ways to capture, that they become one idea, and Show Me
/// How, which opens the guide with the steps. The same signed in or not: the offline row already says where ideas go.
struct EmptyCaptureList: View {
    /// Whether captures made close together become one idea. Nothing promises it while batching is off
    /// (`docs/decisions/166-say-the-batching-window-thats-set.md`).
    let combinesCaptures: Bool
    let onShowCaptureGuide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("No captures yet")
                .caveat(.title)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            ForEach(CaptureMethod.allCases) { method in
                EmptyCaptureListRow(method: method)
            }
            if combinesCaptures {
                Text("Pictures and words made close together become **one idea**.")
                    .font(.inter(.body))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button("Show Me How", action: onShowCaptureGuide)
                .buttonStyle(.paperInkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One way to capture, next to its symbol. Every row is as tall as the tallest, so the symbols are evenly spaced
/// whichever texts wrap. At the accessibility text sizes, where a text takes many lines, each row has its own height,
/// with the symbol next to its first line.
private struct EmptyCaptureListRow: View {
    let method: CaptureMethod

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    badge
                        .alignmentGuide(.firstTextBaseline) { dimensions in
                            dimensions[VerticalAlignment.center] + 5
                        }
                    styledText(method)
                }
            } else {
                HStack(spacing: 12) {
                    badge
                    ZStack(alignment: .leading) {
                        // All the texts, unseen, for the height of the tallest.
                        ForEach(CaptureMethod.allCases) { other in
                            styledText(other)
                                .hidden()
                        }
                        styledText(method)
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var badge: some View {
        CaptureMethodBadge(method: method, diameter: 30)
    }

    private func styledText(_ method: CaptureMethod) -> some View {
        text(method)
            .font(.inter(.body))
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The controls' names are their own, as the system lists them (`Widget/`). Each text is one literal, so it's a
    /// localized key and its Markdown renders.
    private func text(_ method: CaptureMethod) -> Text {
        switch method {
        case .say:
            Text("**Say it:** add **Dictate an Idea** to Control Center, press it and speak.")
        case .snap:
            Text("**Snap it:** add **Snap an Idea** there too.")
        case .share:
            Text("**Share it:** from Photos or another app.")
        }
    }
}
