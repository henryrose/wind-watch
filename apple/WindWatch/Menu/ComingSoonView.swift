import SwiftUI
import WindCore

/// Placeholder for a menu row whose screen has not landed yet (Sail Replays → `replays-ios` 1, Text
/// to Sail → `text-to-sail-subscribe` 1): the row's title, one line, and a button to the web page.
struct ComingSoonView: View {
    let route: MenuRoute

    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                BackHeader(title: route.title)
                Text(Copy.comingSoon)
                    .font(.system(size: 17))
                    .foregroundStyle(Tokens.inkBody(scheme))
                    .fixedSize(horizontal: false, vertical: true)
                if case .comingSoon(let web, let button) = route.destination {
                    Button { openURL(web) } label: {
                        Text(button)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Tokens.inkPrimary(scheme))
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Tokens.card(scheme), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .background(Tokens.ground(scheme))
        .toolbar(.hidden, for: .navigationBar)
    }
}
