import BufferSnapCore
import SwiftUI

/// How to put Dictate an Idea somewhere one press dictates: a picker of the places (`ControlPlacement`), then that
/// place's numbered steps, each with a sketch that acts out its gesture. iOS has no API that adds it for an app, so
/// this shows how (`docs/decisions/98-show-how-to-add-the-control.md`).
///
/// Stateless: `ControlGuideScreen` holds which place is picked, and whether the sketches move.
struct ControlGuideView: View {
    /// What to add.
    let control: CaptureControl
    /// The place whose steps show.
    let placement: ControlPlacement
    /// Whether the sketches act out their gestures, or stay still: still with Reduce Motion on, and in snapshots.
    let animatesSketches: Bool
    /// Called when the user picks another place.
    let onChoose: (ControlPlacement) -> Void
    /// Called when the user is done.
    let onDone: () -> Void

    var body: some View {
        List {
            Section {
                ScreenTitle("Add Dictate an Idea")
                GuideIntro(text: Text("Put it where one press starts dictating, without opening BufSnap."))
                PlacementPicker(placements: control.placements, selection: placement, onChoose: onChoose)
                    .guideRow(top: 0, bottom: 4, horizontal: Theme.cardMargin)
            }
            Section {
                GuideStepRows(steps: placement.steps(for: control), animatesSketches: animatesSketches)
            } header: {
                if let requirement = placement.requirement {
                    Pill(text: Text(requirement), fill: Theme.sun)
                        .paperInkSectionHeader()
                }
            }
        }
        .paperInkScreen(title: "Add Dictate an Idea")
        .toolbar {
            ChipToolbarItem(placement: .topBarTrailing) {
                Button("Done", action: onDone)
                    .buttonStyle(.paperInkChip)
            }
        }
    }
}

/// The guide's container: holds which place is picked, starting with Control Center, keeps the sketches still with
/// Reduce Motion on, and closes the sheet.
struct ControlGuideScreen: View {
    let control: CaptureControl
    @State private var placement = ControlPlacement.allCases[0]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ControlGuideView(
                control: control,
                placement: placement,
                animatesSketches: !reduceMotion,
                onChoose: { placement = $0 },
                onDone: { dismiss() }
            )
        }
        .tint(Theme.ink)
    }
}

/// The places, side by side, the picked one in Sun. VoiceOver gets a segmented picker of them instead.
private struct PlacementPicker: View {
    let placements: [ControlPlacement]
    let selection: ControlPlacement
    let onChoose: (ControlPlacement) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(placements) { placement in
                segment(placement)
            }
        }
        .padding(4)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            OutlinedShape(
                shape: RoundedRectangle(cornerRadius: Theme.cornerRadius, style: .continuous),
                shadow: Theme.chipShadow
            )
        }
        // Past this, the names would break inside words. VoiceOver reads the picker below, at any size.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityRepresentation {
            Picker("Where to Add It", selection: Binding(get: { selection }, set: onChoose)) {
                ForEach(placements) { placement in
                    Text(placement.title)
                        .tag(placement)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    private func segment(_ placement: ControlPlacement) -> some View {
        let isSelected = placement == selection
        return Button {
            onChoose(placement)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbolName(placement))
                    .font(.inter(.body, weight: .semibold))
                Text(placement.title)
                    .font(.inter(.caption, weight: .bold))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(isSelected ? Theme.onColor : Theme.ink)
            .padding(.vertical, 8)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isSelected {
                    OutlinedShape(
                        shape: RoundedRectangle(cornerRadius: Theme.cornerRadius - 4, style: .continuous),
                        fill: Theme.sun,
                        lineWidth: Theme.pillBorderWidth
                    )
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func symbolName(_ placement: ControlPlacement) -> String {
        switch placement {
        case .controlCenter:
            "switch.2"
        case .lockScreen:
            "lock"
        case .actionButton:
            "button.horizontal.top.press"
        case .homeScreen:
            "apps.iphone"
        }
    }
}
