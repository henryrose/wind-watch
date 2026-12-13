import SwiftUI
import WindCore

/// Vertical pages: Record (replays-record §3) → 12-h strip (the launch screen, HANDOFF §6.4d) → Now detail →
/// Settings (§7.2–7.4). `WW_PAGE=record|strip|now|settings` selects the initial page (screenshots).
enum Page: Hashable {
    case record
    case strip
    case now
    case settings
}

struct RootView: View {
    @State private var page: Page

    init() {
        switch ProcessInfo.processInfo.environment["WW_PAGE"] {
        case "record": _page = State(initialValue: .record)
        case "now": _page = State(initialValue: .now)
        case "settings": _page = State(initialValue: .settings)
        default: _page = State(initialValue: .strip)
        }
    }

    var body: some View {
        #if DEBUG
        if ProcessInfo.processInfo.environment["WW_PAGE"] == "complications" {
            ComplicationsDebugView()
        } else {
            pages
        }
        #else
        pages
        #endif
    }

    private var pages: some View {
        TabView(selection: $page) {
            RecordPageView().tag(Page.record)
            StripView().tag(Page.strip)
            NowView().tag(Page.now)
            SettingsView().tag(Page.settings)
        }
        .tabViewStyle(.verticalPage)
        .background(Tokens.groundWatch(.dark))
    }
}
