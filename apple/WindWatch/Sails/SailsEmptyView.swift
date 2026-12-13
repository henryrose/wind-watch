import SwiftUI
import WindCore

/// No sails (§3, `Phone-Replays-Empty`): a card-sized placeholder with the track glyph, `Nothing recorded yet`, how to
/// record, and `Import GPX…` (opens the Files picker, replays-ios 3).
struct SailsEmptyView: View {
    var onImport: () -> Void = {}
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "point.topleft.down.to.point.bottomright.curvepath")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(Color(hex: "#3DD68C"))
                .frame(width: 72, height: 72)
                .background(Tokens.ground(scheme), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityHidden(true)
            Text("Nothing recorded yet")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Tokens.inkPrimary(scheme))
            Text("Start a sail from the Record page on your watch, or import a GPX file.")
                .font(.subheadline)
                .foregroundStyle(Tokens.inkBody(scheme))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: onImport) {
                Text("Import GPX…")
                    .font(.headline)
                    .foregroundStyle(Tokens.inkPrimary(scheme))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Tokens.ground(scheme), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Import GPX")
            .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
