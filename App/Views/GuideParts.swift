import BufferSnapCore
import SwiftUI

// What the guide's pages have in common.

/// The text under a page's title.
struct GuideIntro: View {
    let text: Text

    var body: some View {
        text
            .font(.inter(.body))
            .foregroundStyle(Theme.ink)
            .fixedSize(horizontal: false, vertical: true)
            .guideRow(top: 2, bottom: 12)
    }
}

/// Numbered steps in a card, a list row each.
struct GuideStepRows: View {
    let steps: [GuideStep]
    /// Whether the sketches act out their gestures, or stay still.
    let animatesSketches: Bool

    var body: some View {
        ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
            GuideStepRow(number: index + 1, step: step, isAnimated: animatesSketches)
                .cardRow(CardPart(index: index, count: steps.count))
        }
    }
}

/// One step: its sketch, with its number on the corner, and what to do. VoiceOver reads the number and the text.
private struct GuideStepRow: View {
    let number: Int
    let step: GuideStep
    let isAnimated: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack(alignment: .topLeading) {
                GuideStepSketch(step: step, isAnimated: isAnimated)
                    .padding([.top, .leading], 8)
                Badge(diameter: 26) {
                    Text(number, format: .number)
                        .font(.inter(.footnote, weight: .heavy))
                }
                // Past this, it would cover the sketch, which doesn't grow. VoiceOver reads the number with the text.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            }
            Text(step.text)
                .font(.inter(.body))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// A row of the guide drawn straight on the paper, lined up with the title.
    func guideRow(top: CGFloat, bottom: CGFloat, horizontal: CGFloat = Theme.cardMargin + 4) -> some View {
        self
            .listRowInsets(EdgeInsets(top: top, leading: horizontal, bottom: bottom, trailing: horizontal))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
