import SwiftUI
import WindCore

/// The sailable-wind nudge under the forecast summary (text-to-sail-upcoming §3, `Phone-Main-Catchup`): 44 pt row,
/// `sailboat` 16 pt, `Looks sailable Thu afternoon · 12–15 kn W` 15 Regular + `see who's going →` in the accent.
/// Tap → Text to Sail. The session decides when it shows (default location, numbers shown, not old, a window).
struct NudgeRow: View {
    let window: SailableWindow
    let action: () -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "sailboat")
                    .font(.system(size: 16))
                    .foregroundStyle(Tokens.inkSecondary(scheme))
                    .accessibilityHidden(true)
                (Text(window.text + " · ").foregroundColor(Tokens.inkBody(scheme))
                    + Text(SailableWindow.link).foregroundColor(Color(hex: "#9BB7D4")))
                    .font(.system(size: 15))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens Text to Sail")
    }
}
