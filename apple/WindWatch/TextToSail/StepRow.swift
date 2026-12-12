import SwiftUI
import WindCore

/// One numbered step of `How it works` (the web's `ol.steps`): a 26 pt number disc, the title, the body.
struct StepRow: View {
    let number: Int
    let step: Copy.TextToSail.Step

    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .body) private var disc: CGFloat = 26

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)")
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(Tokens.inkPrimary(scheme))
                .frame(width: disc, height: disc)
                .background(Tokens.hairline(scheme), in: Circle())
                .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 6 }
            VStack(alignment: .leading, spacing: 4) {
                Text(step.title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Tokens.inkPrimary(scheme))
                Text(step.body)
                    .font(.subheadline)
                    .foregroundStyle(Tokens.inkBody(scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
