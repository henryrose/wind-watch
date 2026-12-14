import SwiftUI
import WidgetKit
import WindCore

@main
struct WindWatchApp: App {
    @State private var model: ForecastSession
    @State private var sync: PhoneWatchSession
    @State private var locator: CurrentLocationProvider
    @State private var sails: SailLibrary
    /// The text2sail sails account (replays-share 5): keychain token; unavailable without `WWT2SBase`.
    @State private var account: SailsAccount
    /// Universal links and `windwatch://` (app-awareness 2).
    @State private var router: AppLinkRouter
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let session = ForecastSession(bundleInfo: Bundle.main.infoDictionary ?? [:])
        #if DEBUG
        // `WW_SAVE_CUSTOM="Name,lat,lon"`: add and select a location at launch (sync tests).
        if let spec = ProcessInfo.processInfo.environment["WW_SAVE_CUSTOM"] {
            let parts = spec.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 3, let lat = Double(parts[1]), let lon = Double(parts[2]) {
                session.addLocation(SavedLocation(name: parts[0], lat: lat, lon: lon, tz: TimeZone.current.identifier))
            }
        }
        #endif
        let sails = SailLibrary.make(groupID: session.groupID)
        _model = State(initialValue: session)
        _sync = State(initialValue: PhoneWatchSession(session: session, sails: sails))
        _locator = State(initialValue: CurrentLocationProvider(session: session))
        _sails = State(initialValue: sails)
        _account = State(initialValue: SailsAccount.make(bundleInfo: Bundle.main.infoDictionary ?? [:]))
        _router = State(initialValue: AppLinkRouter(session: session, library: sails))
    }

    var body: some Scene {
        WindowGroup {
            // First launch: choose the location before the forecast (`WelcomeView`). A root swap,
            // not a cover presented at launch, which can leave a blank window on device.
            Group {
                if model.needsWelcome {
                    WelcomeView()
                } else {
                    MainView()
                }
            }
                .environment(model)
                .environment(locator)
                .environment(sails)
                .environment(account)
                .environment(router)
                .onOpenURL { router.open($0) }
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    if let url = activity.webpageURL { router.open(url) }
                }
                // A link that came in during the Welcome chooser is applied once it closes.
                .onChange(of: model.needsWelcome) { _, needs in if !needs { router.welcomeFinished() } }
                .task {
                    // `WW_OPEN_URL=<url>`: open that link a second after launch (screenshots, no simctl needed).
                    guard let s = ProcessInfo.processInfo.environment["WW_OPEN_URL"], let url = URL(string: s) else { return }
                    try? await Task.sleep(for: .seconds(1))
                    router.open(url)
                }
                .task { await sails.refresh() }
                // A revoked token or a rename on another device; offline keeps the keychain's copy.
                .task { await account.refresh() }
                // Share files older than an hour (a crash or a kill mid-share) are swept at launch (replays-ios §5 #4).
                .task(priority: .background) { SailShare.cleanTemp() }
                // Choosing "Current Location" (here or from the phone's sync) locates at once.
                .onChange(of: model.preferences.selectedID) { _, _ in locator.refresh(force: true) }
                .transformEnvironment(\.dynamicTypeSize) { size in
                    if let forced = model.typeSizeOverride { size = forced }
                }
                .task {
                    // One-minute clock so the trust line flips without a fetch.
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(60))
                        model.tick()
                    }
                }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active {
                        locator.refresh()
                        Task {
                            if await model.refreshIfNeeded() {
                                WidgetCenter.shared.reloadAllTimelines()
                            }
                        }
                        // The next Text to Sail sail (menu subtitle, Text to Sail block): cached 10 min, never blocks.
                        Task { await model.refreshNextSail() }
                        #if DEBUG
                        // `WW_LANDSCAPE=1` rotates the scene for landscape screenshots in a headless simulator.
                        if ProcessInfo.processInfo.environment["WW_LANDSCAPE"] != nil,
                           let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
                            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .landscapeRight))
                        }
                        #endif
                    }
                }
        }
    }
}
