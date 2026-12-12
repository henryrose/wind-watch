import Foundation
import Testing
@testable import WindCore

/// nav-and-menu 1/1 (docs/capabilities/nav-and-menu.md §4): every menu row lands somewhere, the two
/// placeholders link to the right web pages, and About's paragraph is unchanged.
struct MenuRouteTests {
    @Test func routesInSheetOrder() {
        #expect(MenuRoute.allCases.map(\.title) == ["Locations", "Sail Replays", "Text to Sail", "About"])
        #expect(MenuRoute.allCases.allSatisfy { !$0.systemImage.isEmpty })
    }

    @Test func everyRouteHasADestination() {
        for route in MenuRoute.allCases {
            switch route.destination {
            case .native: #expect(route == .locations || route == .about)
            case .comingSoon(let web, let button):
                #expect(web.scheme == "https" && web.host == "wind.watch" && web.query == nil)
                #expect(button.hasPrefix("Open wind.watch/"))
            }
        }
    }

    @Test func placeholdersCarryTheirWebPage() {
        #expect(MenuRoute.replays.destination == .comingSoon(web: URL(string: "https://wind.watch/replays/")!, button: "Open wind.watch/replays"))
        #expect(MenuRoute.textToSail.destination == .comingSoon(web: URL(string: "https://wind.watch/text2sail/")!, button: "Open wind.watch/text2sail"))
        #expect(Copy.comingSoon == "Coming to the app soon. For now it lives on the web.")
    }

    @Test func screenEnvOpensRoutes() {
        #expect(MenuRoute(screen: "location") == .locations)
        #expect(MenuRoute(screen: "about") == .about)
        #expect(MenuRoute(screen: "replays") == .replays)
        #expect(MenuRoute(screen: "text2sail") == .textToSail)
        #expect(MenuRoute(screen: "menu") == nil)
        #expect(MenuRoute(screen: nil) == nil)
    }

    @Test func subtitles() {
        #expect(MenuSubtitle.locations(selectedName: "Port Townsend Bay") == "Port Townsend Bay")
        #expect(MenuSubtitle.replays(count: nil) == "Nothing recorded yet")
        #expect(MenuSubtitle.replays(count: 0) == "Nothing recorded yet")
        #expect(MenuSubtitle.replays(count: 1) == "1 sail")
        #expect(MenuSubtitle.replays(count: 7) == "7 sails")
        #expect(MenuSubtitle.textToSail(nextSail: nil) == "Hear about sails by text")
        #expect(MenuSubtitle.textToSail(nextSail: "Thu 3 pm") == "Next sail Thu 3 pm")
        #expect(Copy.versionLine(short: "1.4", build: "87") == "Wind Watch 1.4 (87) · wind.watch")
    }

    /// The paragraph moved from AboutView to `Copy` unchanged (run-label quotes its last two sentences).
    @Test func modelParagraphUnchanged() {
        #expect(Copy.modelParagraph.hasPrefix("HRRR is NOAA's 3 km hourly-updating forecast for the continental US;"))
        #expect(Copy.modelParagraph.hasSuffix("The run label (\"HRRR 15Z\") is the model's start time in UTC; \"as of\" is when this device last got new data."))
        #expect(Copy.modelParagraph.count == 487)
        #expect(Copy.modelRunURL.absoluteString == "https://wind.watch/compare.html#reading")
        #expect(Copy.privacy == "No account. No analytics. Forecasts are fetched from wind.watch.")
    }
}
