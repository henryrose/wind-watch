import SwiftUI
import WindCore

/// The next sail at the top of Text to Sail (text-to-sail-upcoming §3, `Phone-Text2Sail`): `NEXT SAIL` 12 Semibold
/// caps, `Thu 3 pm · Point Hudson` 20 Semibold, `2 spots open` 15 secondary with the sail's wind line under it, and
/// `Text SAIL to join` → Messages with `SAIL J7`. Absent when there is no sail within 7 days.
struct NextSailBlock: View {
    let sail: NextSail
    let title: String
    let canSMS: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(NextSailCopy.blockLabel)
                .font(.system(size: 12, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Tokens.inkSecondary(scheme))
                .accessibilityAddTraits(.isHeader)
            Text(title)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Tokens.inkPrimary(scheme))
                .fixedSize(horizontal: false, vertical: true)
            Text(NextSailCopy.spots(sail.spotsOpen).prefix(1).uppercased() + NextSailCopy.spots(sail.spotsOpen).dropFirst())
                .font(.system(size: 15))
                .foregroundStyle(Tokens.inkSecondary(scheme))
            if let wind = sail.windSummary, !wind.isEmpty {
                Text(wind)
                    .font(.system(size: 15))
                    .foregroundStyle(Tokens.inkSecondary(scheme))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if canSMS {
                Link(destination: Copy.TextToSail.smsURL(body: sail.joinBody)) {
                    Label(NextSailCopy.joinButton, systemImage: "message.fill")
                        .font(.headline)
                        .foregroundStyle(Tokens.inkPrimary(scheme))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(Tokens.hairline(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .padding(.top, 6)
                .accessibilityHint("Opens Messages with \(sail.joinBody) filled in")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
