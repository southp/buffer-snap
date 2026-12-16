import BufferSnapCore
import SwiftUI

/// How to share to BufSnap, and how to put it at the front of the share sheet's apps: the parts of `SharingGuide`, each
/// with its numbered steps, like `ControlGuideView`'s.
struct SharingGuideView: View {
    /// Whether the sketches act out their gestures, or stay still: still with Reduce Motion on, and in snapshots.
    let animatesSketches: Bool
    /// Called when the user is done.
    let onDone: () -> Void

    var body: some View {
        List {
            Section {
                ScreenTitle("Share to BufSnap")
                GuideIntro(text: Text("Pictures and videos, from Photos or any other app that shares them."))
            }
            ForEach(SharingGuide.allCases) { part in
                Section {
                    GuideStepRows(steps: part.steps, animatesSketches: animatesSketches)
                } header: {
                    if let reason = part.reason {
                        Text(reason)
                            .font(.inter(.body))
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .paperInkSectionHeader()
                    }
                }
            }
        }
        .paperInkScreen(title: "Share to BufSnap")
        .toolbar {
            ChipToolbarItem(placement: .topBarTrailing) {
                Button("Done", action: onDone)
                    .buttonStyle(.paperInkChip)
            }
        }
    }
}
