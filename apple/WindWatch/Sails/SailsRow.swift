import SwiftUI
import WindCore

/// The Main row under the Hourly table (docs/capabilities/replays-ios.md §3, `Phone-Main-Replays`): 44 pt thumbnail of
/// the last sail, `Sail Replays`, `Sat 5 Dec · 53 min · 8.7 kt top`, chevron. With no sails: `Record on your watch or
/// import a GPX`, still shown (it's how people find recording and import). Never above the chart.
struct SailsRow: View {
    let open: () -> Void
    @Environment(SailLibrary.self) private var library
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let last = library.summaries.first
        Button(action: open) {
            HStack(spacing: 12) {
                if let last {
                    SailThumb(summary: last, side: 44)
                } else {
                    Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Tokens.inkSecondary(scheme))
                        .frame(width: 44, height: 44)
                        .background(Tokens.ground(scheme), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Sail Replays")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Tokens.inkPrimary(scheme))
                    Text(last.map(SailText.mainLine) ?? "Record on your watch or import a GPX")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Tokens.inkSecondary(scheme))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(Tokens.inkSecondary(scheme))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(minHeight: 56)
            .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 12)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(last.map { "Sail Replays, last: \(SailText.accessibility($0))" } ?? "Sail Replays, nothing recorded yet")
    }
}
