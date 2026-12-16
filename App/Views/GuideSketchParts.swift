import BufferSnapCore
import SwiftUI

// The parts `GuideStepSketch` draws its sketches from, in a phone's coordinates (50 × 82 points, origin at the top
// left). Only the sketches use them.

/// Sizes every sketch shares. A sketch is a fixed drawing: it doesn't grow with Dynamic Type, the step's text does.
enum SketchMetrics {
    /// The square each sketch is drawn in.
    static let canvas: CGFloat = 88
    /// The outlines of the phone and of what's in it.
    static let line: CGFloat = 1.5
}

/// A phone, front on, in ink outline, with what's on its screen drawn by `content` in its own coordinates
/// (`width` × `height`, origin at the top left). With `sideButton`, the Action button on its left side is Tomato.
struct SketchPhone<Content: View>: View {
    var width: CGFloat = 50
    var height: CGFloat = 82
    var fill: Color = Theme.surface
    var sideButton = false
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.22, style: .continuous)
        ZStack(alignment: .topLeading) {
            Color.clear
            content
        }
        .frame(width: width, height: height)
        .background(fill)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(Theme.ink, lineWidth: Theme.borderWidth)
        }
        .overlay(alignment: .top) {
            Capsule()
                .fill(Theme.ink)
                .frame(width: width * 0.3, height: 4)
                .padding(.top, 4)
        }
        .overlay(alignment: .topLeading) {
            if sideButton {
                Capsule()
                    .fill(Theme.tomato)
                    .overlay {
                        Capsule().strokeBorder(Theme.ink, lineWidth: 1)
                    }
                    .frame(width: 4, height: 11)
                    .offset(x: -3, y: 16)
            }
        }
        .background {
            shape
                .fill(Theme.ink)
                .offset(x: Theme.chipShadow, y: Theme.chipShadow)
        }
    }
}

/// Where to touch: a Tomato dot. Held, it has a ring around it.
struct SketchTouch: View {
    var isHeld = false

    var body: some View {
        ZStack {
            if isHeld {
                Circle()
                    .strokeBorder(Theme.tomato, lineWidth: SketchMetrics.line)
                    .frame(width: 26, height: 26)
                    .opacity(0.6)
            }
            Circle()
                .fill(Theme.tomato.opacity(0.45))
                .overlay {
                    Circle().strokeBorder(Theme.tomato, lineWidth: SketchMetrics.line)
                }
                .frame(width: 15, height: 15)
        }
    }
}

/// Which way to swipe.
struct SketchArrow: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 14, weight: .heavy))
            .foregroundStyle(Theme.tomatoText)
    }
}

/// A control: its symbol in a Tomato circle, as on the widget.
struct SketchControl: View {
    let control: CaptureControl
    let diameter: CGFloat

    var body: some View {
        Image(decorative: control.symbolName)
            .font(.system(size: diameter * 0.5, weight: .bold))
            .foregroundStyle(Theme.onColor)
            .frame(width: diameter, height: diameter)
            .background {
                OutlinedShape(shape: Circle(), fill: Theme.tomato, lineWidth: SketchMetrics.line)
            }
    }
}

extension CaptureControl {
    /// The control's own symbol, in `Shared/Theme.xcassets`.
    var symbolName: String {
        switch self {
        case .dictateAnIdea:
            "bufsnap.dictate"
        case .snapAnIdea:
            "bufsnap.snap"
        }
    }
}

/// A round button with a symbol, such as Control Center's +.
struct SketchRoundButton: View {
    let systemName: String
    var diameter: CGFloat = 14
    var fill: Color = Theme.surface

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: diameter * 0.55, weight: .heavy))
            .foregroundStyle(fill == Theme.surface ? Theme.ink : Theme.onColor)
            .frame(width: diameter, height: diameter)
            .background {
                OutlinedShape(shape: Circle(), fill: fill, lineWidth: SketchMetrics.line)
            }
    }
}

/// An empty round control, such as a Lock Screen button.
struct SketchCircle: View {
    let diameter: CGFloat

    var body: some View {
        OutlinedShape(shape: Circle(), fill: Theme.divider, lineWidth: SketchMetrics.line)
            .frame(width: diameter, height: diameter)
    }
}

/// A button, as a capsule with a line for its label and, if given, a symbol before it.
struct SketchPill: View {
    let width: CGFloat
    var height: CGFloat = 12
    var systemName: String?
    var fill: Color = Theme.surface

    var body: some View {
        HStack(spacing: 3) {
            if let systemName {
                Image(systemName: systemName)
                    .font(.system(size: height * 0.55, weight: .heavy))
            }
            Capsule()
                .frame(height: 2.5)
        }
        .foregroundStyle(fill == Theme.surface ? Theme.ink : Theme.onColor)
        .padding(.horizontal, height * 0.45)
        .frame(width: width, height: height)
        .background {
            OutlinedShape(shape: Capsule(style: .circular), fill: fill, lineWidth: SketchMetrics.line)
        }
    }
}

/// A search field.
struct SketchSearchField: View {
    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 6, weight: .heavy))
            Capsule()
                .frame(width: 16, height: 2.5)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.muted)
        .padding(.horizontal, 5)
        .frame(width: 40, height: 11)
        .background {
            OutlinedShape(shape: Capsule(style: .circular), fill: Theme.paper, lineWidth: 1)
        }
    }
}
