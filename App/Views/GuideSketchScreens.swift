import BufferSnapCore
import SwiftUI

// What `GuideStepSketch` draws on a phone's screen, from iOS's own screens. In the same coordinates as
// `GuideSketchParts.swift`.

/// A grid of rounded squares, centered across the phone from `top` down: Control Center's controls or the Home
/// Screen's apps.
struct SketchTiles: View {
    let rows: Int
    let top: CGFloat
    var columns = 2
    var size: CGFloat = 14
    var spacing: CGFloat = 6

    var body: some View {
        VStack(spacing: spacing) {
            ForEach(0..<rows, id: \.self) { _ in
                HStack(spacing: spacing) {
                    ForEach(0..<columns, id: \.self) { _ in
                        OutlinedShape(
                            shape: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous),
                            fill: Theme.divider,
                            lineWidth: SketchMetrics.line
                        )
                        .frame(width: size, height: size)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, top)
    }
}

/// A Lock Screen: the date, the time and, unless they're drawn separately, the two buttons at the bottom. Drawn for
/// the full-size phone, then scaled.
struct SketchLockScreen: View {
    var scale: CGFloat = 1
    var ink: Color = Theme.ink
    var showsBottomButtons = true

    var body: some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            Capsule()
                .fill(ink.opacity(0.5))
                .frame(width: 16, height: 3)
                .position(x: 25, y: 14)
            Capsule()
                .fill(ink)
                .frame(width: 28, height: 9)
                .position(x: 25, y: 23)
            if showsBottomButtons {
                ForEach([13, 37], id: \.self) { centerX in
                    Circle()
                        .strokeBorder(ink, lineWidth: SketchMetrics.line)
                        .frame(width: 11, height: 11)
                        .position(x: CGFloat(centerX), y: 67)
                }
            }
        }
        .frame(width: 50, height: 82)
        .scaleEffect(scale, anchor: .topLeading)
        // Scaling only draws smaller: the frame says how much room it takes.
        .frame(width: 50 * scale, height: 82 * scale, alignment: .topLeading)
    }
}

/// The Lock Screen's row of widgets under the clock, as iOS outlines it while it's customized.
struct SketchWidgetRow: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .strokeBorder(Theme.ink, style: StrokeStyle(lineWidth: 1, dash: [2.5, 2]))
            .frame(width: 42, height: 20)
    }
}

/// Rows of settings or apps, as an icon and a line each, from `top` down. The `highlighted` one, if any, is Sun, with,
/// if `showsAppIcon`, BufSnap's bulb as its icon. While `editing`, each has what iOS adds to it.
struct SketchListRows: View {
    /// What each row gets while the share sheet's apps are edited.
    enum Editing {
        /// A + before the app.
        case add
        /// Lines after the app, to drag it by.
        case move
    }

    var top: CGFloat = 24
    let highlighted: Int?
    var showsAppIcon = false
    var editing: Editing?

    var body: some View {
        VStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { index in
                let isHighlighted = index == highlighted
                HStack(spacing: 4) {
                    if editing == .add {
                        Image(systemName: "plus.circle.fill")
                            .font(.system(size: 8, weight: .heavy))
                    }
                    icon(isHighlighted: isHighlighted)
                    Capsule()
                        .frame(height: 2.5)
                    if editing == .move {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 7, weight: .heavy))
                    }
                }
                .foregroundStyle(isHighlighted ? Theme.onColor : Theme.muted)
                .padding(.horizontal, 4)
                .frame(width: 42, height: 12)
                .background {
                    if isHighlighted {
                        OutlinedShape(
                            shape: RoundedRectangle(cornerRadius: 4, style: .continuous),
                            fill: Theme.sun,
                            lineWidth: 1
                        )
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, top - 6)
    }

    @ViewBuilder private func icon(isHighlighted: Bool) -> some View {
        if showsAppIcon && isHighlighted {
            SketchAppIcon(size: 8)
        } else {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .frame(width: 7, height: 7)
        }
    }
}

/// BufSnap's icon: the bulb on Tomato, like its control, but in an app's shape.
struct SketchAppIcon: View {
    let size: CGFloat

    var body: some View {
        Image(decorative: "bufsnap.dictate")
            .font(.system(size: size * 0.625, weight: .bold))
            .foregroundStyle(Theme.onColor)
            .frame(width: size, height: size)
            .background(Theme.tomato, in: RoundedRectangle(cornerRadius: size * 0.25, style: .continuous))
    }
}

/// The share sheet over the lower part of the phone: what's shared, and the row of apps.
struct SketchShareSheet: View {
    enum App {
        case bufSnap
        case other
        /// The last one in the row, which lists all of them.
        case more
    }

    let apps: [App]

    private let iconSize: CGFloat = 11

    var body: some View {
        VStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(Theme.divider)
                .frame(width: 36, height: 16)
            HStack(spacing: 3) {
                ForEach(Array(apps.enumerated()), id: \.offset) { _, app in
                    icon(app)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 7)
        .frame(width: 50, height: 70)
        .background {
            OutlinedShape(
                shape: RoundedRectangle(cornerRadius: 9, style: .continuous), fill: Theme.surface,
                lineWidth: SketchMetrics.line)
        }
        // Its lower edge is past the phone's.
        .offset(y: 20)
    }

    @ViewBuilder private func icon(_ app: App) -> some View {
        switch app {
        case .bufSnap:
            SketchAppIcon(size: iconSize)
                .overlay {
                    RoundedRectangle(cornerRadius: iconSize * 0.25, style: .continuous)
                        .strokeBorder(Theme.ink, lineWidth: 1)
                }
        case .other:
            RoundedRectangle(cornerRadius: iconSize * 0.25, style: .continuous)
                .fill(Theme.divider)
                .frame(width: iconSize, height: iconSize)
        case .more:
            Image(systemName: "ellipsis")
                .font(.system(size: 7, weight: .heavy))
                .foregroundStyle(Theme.onColor)
                .frame(width: iconSize, height: iconSize)
                .background {
                    OutlinedShape(
                        shape: RoundedRectangle(cornerRadius: iconSize * 0.25, style: .continuous), fill: Theme.sun,
                        lineWidth: 1)
                }
        }
    }
}

/// The Action button's settings: one action per page, with Controls in the middle, Sun, and the pages beside it
/// peeking in from the edges.
struct SketchCarousel: View {
    var top: CGFloat = 18

    var body: some View {
        HStack(spacing: 6) {
            page(fill: Theme.divider)
            Image(systemName: "switch.2")
                .font(.system(size: 11, weight: .heavy))
                .foregroundStyle(Theme.onColor)
                .frame(width: 26, height: 36)
                .background {
                    OutlinedShape(
                        shape: RoundedRectangle(cornerRadius: 6, style: .continuous),
                        fill: Theme.sun,
                        lineWidth: SketchMetrics.line
                    )
                }
            page(fill: Theme.divider)
        }
        .frame(width: 50)
        .padding(.top, top)
    }

    private func page(fill: Color) -> some View {
        OutlinedShape(
            shape: RoundedRectangle(cornerRadius: 6, style: .continuous),
            fill: fill,
            lineWidth: SketchMetrics.line
        )
        .frame(width: 26, height: 30)
    }
}

/// A control's Home Screen widget, as `CaptureWidgetFace` draws it: its symbol in a Tomato circle on Sun.
struct SketchWidget: View {
    let control: CaptureControl

    var body: some View {
        SketchControl(control: control, diameter: 18)
            .frame(width: 32, height: 32)
            .background {
                OutlinedShape(
                    shape: RoundedRectangle(cornerRadius: 8, style: .continuous),
                    fill: Theme.sun,
                    ink: Theme.onColor,
                    lineWidth: SketchMetrics.line
                )
            }
    }
}
