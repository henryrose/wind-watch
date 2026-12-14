import Foundation
import Observation
import WindCore

/// Inbound links (docs/capabilities/app-awareness.md §4.2): universal links (`wind.watch/`, `/l/<lat>,<lon>`,
/// `/r/<id>`), the `windwatch://` scheme and the older `windwatch://replays/<id>`. Each becomes one `Request` that
/// `MainView` carries out on its navigation stack; nothing unknown gets further than "show main" (§5 S1).
///
/// A link that arrives during the Welcome chooser waits for it. While a naming sheet opened by a link is up, a
/// new link is ignored (S4). Fixture: `WW_OPEN_URL=<url>` opens that link a second after launch.
@MainActor @Observable
final class AppLinkRouter {
    enum Target: Equatable {
        /// Main, with sheets and pushed screens gone.
        case home
        /// A saved location within 300 m was selected; show main.
        case selected
        /// The Location screen with the naming sheet for this point.
        case name(lat: Double, lon: Double)
        /// The Sail Replays list, then this phone's sail.
        case localSail(String)
        /// The Sail Replays list, then a shared replay read from wind.watch.
        case remoteSail(String)
        /// The Sail Replays list alone.
        case sailList
    }

    struct Request: Equatable {
        let id = UUID()
        let target: Target
    }

    /// The next thing for `MainView` to do; it sets this back to nil once done.
    var request: Request?
    /// The point `LocationSettingsView` should open the naming sheet for (taken once).
    var candidate: (lat: Double, lon: Double)?
    /// True while a naming sheet opened by a link is up (S4).
    var linkSheetShowing = false
    /// `Couldn't open that replay.` over main for a moment.
    var toast: String?

    static let nearbyMetres = 300.0
    static let replayFailed = "Couldn't open that replay."

    @ObservationIgnored private let session: ForecastSession
    @ObservationIgnored private let library: SailLibrary
    @ObservationIgnored private var held: URL?

    init(session: ForecastSession, library: SailLibrary) {
        self.session = session
        self.library = library
    }

    /// Every inbound URL comes here (`onOpenURL`, `onContinueUserActivity`).
    func open(_ url: URL) {
        guard !linkSheetShowing else { return }
        if session.needsWelcome { held = url; return }
        Task { await route(url) }
    }

    /// The Welcome chooser closed: apply the link it held.
    func welcomeFinished() {
        guard let url = held else { return }
        held = nil
        open(url)
    }

    private func route(_ url: URL) async {
        // replays-ios 3's `windwatch://replays[/<id>]` stays as it was.
        if SailLink.resolve(url, known: []) != nil {
            await library.refresh()
            switch SailLink.resolve(url, known: library.summaries.map(\.id)) {
            case .detail(let id): send(.localSail(id))
            default: send(.sailList)
            }
            return
        }
        switch AppLink.parse(url) {
        case nil, .home:
            send(.home)
        case .location(let lat, let lon):
            let near = session.preferences.locations
                .filter { !$0.isCurrentLocation }
                .map { ($0, $0.distance(to: lat, lon: lon)) }
                .filter { $0.1 <= Self.nearbyMetres }
                .min { $0.1 < $1.1 }
            if let (spot, _) = near {
                session.select(spot.id)
                send(.selected)
            } else {
                candidate = (lat, lon)
                send(.name(lat: lat, lon: lon))
            }
        case .replay(let id):
            await library.refresh()
            if let mine = library.summaries.first(where: { $0.sharedId == id }) {
                send(.localSail(mine.id))
            } else {
                send(.remoteSail(id))
            }
        }
    }

    private func send(_ target: Target) { request = Request(target: target) }

    func showToast(_ text: String) {
        toast = text
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            if toast == text { toast = nil }
        }
    }
}
