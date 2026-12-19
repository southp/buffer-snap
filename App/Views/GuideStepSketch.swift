import BufferSnapCore
import SwiftUI

/// A Paper & Ink drawing of one step of the guide: a phone in ink outline, the part to touch in Tomato, and the step's
/// control, if it has one, as its own symbol (`SketchControl`). It hints at iOS's screens rather than copying them, so
/// it holds no text to translate and doesn't go out of date with each iOS.
///
/// When `isAnimated`, the Tomato touch acts out the step's gesture in a loop (`SketchGestureTouch`). Otherwise the
/// sketch is still, as with Reduce Motion on and in every snapshot (`docs/decisions/109-snapshots-draw-the-still.md`).
///
/// Decorative: the step's text says what to do, so VoiceOver skips the drawing.
struct GuideStepSketch: View {
    let step: GuideStep
    let isAnimated: Bool

    var body: some View {
        drawing
            .frame(width: SketchMetrics.canvas, height: SketchMetrics.canvas)
            .background(Theme.paper, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityHidden(true)
    }

    @ViewBuilder private var drawing: some View {
        switch step.sketch {
        case .swipeDownFromTopRight:
            SketchPhone {
                SketchTiles(rows: 2, top: 46).opacity(0.35)
                SketchArrow(systemName: "arrow.down").position(x: 39, y: 28)
                touch(x: 39, y: 11)
            }
        case .tapPlusAtTopLeft:
            SketchPhone {
                SketchTiles(rows: 2, top: 36)
                SketchRoundButton(systemName: "plus").position(x: 11, y: 15)
                touch(x: 11, y: 15)
            }
        case .tapAddAControl:
            SketchPhone {
                SketchTiles(rows: 2, top: 20).opacity(0.35)
                SketchPill(width: 38, systemName: "plus").position(x: 25, y: 66)
                touch(x: 38, y: 70)
            }
        case .searchForTheControl:
            SketchPhone {
                SketchSearchField().position(x: 25, y: 15)
                control(diameter: 24).position(x: 23, y: 42)
                touch(x: 35, y: 55)
            }
        case .touchAndHoldLockScreen:
            SketchPhone {
                SketchLockScreen()
                touch(x: 25, y: 50)
            }
        case .tapCustomize:
            // The Lock Screen, drawn back, with Customize under it.
            VStack(spacing: 8) {
                SketchPhone(width: 32, height: 52, fill: Theme.sun) {
                    SketchLockScreen(scale: 0.64, ink: Theme.onColor)
                }
                SketchPill(width: 36)
                    .overlay(alignment: .topLeading) {
                        touch(x: 31, y: 7)
                    }
            }
        case .removeABottomButton:
            SketchPhone {
                SketchLockScreen(showsBottomButtons: false).opacity(0.35)
                SketchCircle(diameter: 14).position(x: 13, y: 67)
                SketchCircle(diameter: 14).position(x: 37, y: 67)
                SketchRoundButton(systemName: "minus", diameter: 12, fill: Theme.tomato).position(x: 19, y: 59)
                touch(x: 28, y: 51)
            }
        case .addABottomButton:
            SketchPhone {
                SketchLockScreen(showsBottomButtons: false).opacity(0.35)
                if isAnimated {
                    SketchCircle(diameter: 14).position(x: 13, y: 67)
                    SketchGestureTouch(gesture: step.sketch.gesture) {
                        addedControl
                    }
                    .position(x: 14, y: 66)
                } else {
                    addedControl.position(x: 14, y: 66)
                }
                SketchCircle(diameter: 14).position(x: 37, y: 67)
            }
        case .addAWidgetUnderTheClock:
            SketchPhone {
                SketchLockScreen().opacity(0.35)
                SketchWidgetRow().position(x: 25, y: 43)
                control(diameter: 14).position(x: 25, y: 43)
                touch(x: 32, y: 50)
            }
        case .openActionButtonSettings:
            SketchPhone(sideButton: true) {
                SketchListRows(highlighted: 1)
                touch(x: 38, y: 44)
            }
        case .swipeToControls:
            SketchPhone {
                SketchCarousel()
                SketchArrow(systemName: "arrow.left.and.right").position(x: 25, y: 70)
                // The still has only the arrow; the motion adds a finger swiping the way it points.
                if isAnimated {
                    touch(x: 36, y: 36)
                }
            }
        case .tapChooseAControl:
            SketchPhone(sideButton: true) {
                SketchCarousel(top: 10)
                SketchPill(width: 36).position(x: 25, y: 66)
                touch(x: 37, y: 70)
            }
        case .touchAndHoldHomeScreen:
            SketchPhone {
                SketchTiles(rows: 2, top: 12, columns: 3, size: 10, spacing: 5)
                touch(x: 25, y: 58)
            }
        case .tapEditThenAddWidget:
            SketchPhone {
                SketchTiles(rows: 3, top: 22, columns: 3, size: 10, spacing: 5).opacity(0.35)
                SketchPill(width: 18, height: 9).position(x: 13, y: 12)
                touch(x: 21, y: 17)
            }
        case .chooseBufSnap:
            SketchPhone {
                SketchSearchField().position(x: 25, y: 15)
                SketchListRows(top: 32, highlighted: 0, showsAppIcon: true)
                touch(x: 38, y: 36)
            }
        case .addTheWidget:
            SketchPhone {
                if let control = step.control {
                    SketchWidget(control: control).position(x: 25, y: 34)
                }
                SketchPill(width: 36, fill: Theme.tomato).position(x: 25, y: 66)
                touch(x: 37, y: 70)
            }
        case .tapShare:
            SketchPhone {
                SketchTiles(rows: 3, top: 14, columns: 3, size: 11, spacing: 3)
                SketchRoundButton(systemName: "square.and.arrow.up", diameter: 18).position(x: 14, y: 67)
                touch(x: 22, y: 60)
            }
        case .shareToBufSnap:
            SketchPhone {
                SketchShareSheet(apps: [.bufSnap, .other, .other])
                touch(x: 18, y: 61)
            }
        case .swipeToMore:
            SketchPhone {
                SketchShareSheet(apps: [.other, .other, .more])
                SketchArrow(systemName: "arrow.left").position(x: 20, y: 70)
                // As in `swipeToControls`, the still has only the arrow.
                if isAnimated {
                    touch(x: 40, y: 56)
                }
            }
        case .editTheApps:
            SketchPhone {
                SketchListRows(top: 38, highlighted: nil).opacity(0.35)
                SketchPill(width: 20, height: 11).position(x: 36, y: 18)
                touch(x: 41, y: 23)
            }
        case .addBufSnapToTheFavorites:
            SketchPhone {
                SketchListRows(top: 22, highlighted: 1, showsAppIcon: true, editing: .add)
                touch(x: 13, y: 43)
            }
        case .dragBufSnapToTheTop:
            SketchPhone {
                SketchListRows(top: 22, highlighted: 2, showsAppIcon: true, editing: .move)
                SketchArrow(systemName: "arrow.up").position(x: 25, y: 70)
                touch(x: 41, y: 54)
            }
        }
    }

    /// Where to touch: still, or acting out the step's gesture.
    @ViewBuilder private func touch(x centerX: CGFloat, y centerY: CGFloat) -> some View {
        if isAnimated {
            SketchGestureTouch(gesture: step.sketch.gesture)
                .position(x: centerX, y: centerY)
        } else {
            SketchTouch(isHeld: step.sketch.gesture == .touchAndHold)
                .position(x: centerX, y: centerY)
        }
    }

    /// The control in a Lock Screen button's place, on Sun.
    private var addedControl: some View {
        ZStack {
            Circle().fill(Theme.sun).frame(width: 24, height: 24)
            control(diameter: 17)
        }
    }

    @ViewBuilder private func control(diameter: CGFloat) -> some View {
        if let control = step.control {
            SketchControl(control: control, diameter: diameter)
        }
    }
}
