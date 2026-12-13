import SwiftUI
import WidgetKit
import WindCore

@main
struct WindWatchWatchApp: App {
    @State private var session: ForecastSession
    @State private var sync: PhoneWatchSession
    @State private var locator: CurrentLocationProvider
    @State private var recorder: RecordModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let session = ForecastSession(bundleInfo: Bundle.main.infoDictionary ?? [:])
        _session = State(initialValue: session)
        _locator = State(initialValue: CurrentLocationProvider(session: session))
        // Sail recording (replays-record): offers a crashed recording on launch; saved sails go to the phone.
        let recorder = RecordFixture.model(environment: ProcessInfo.processInfo.environment)
        _recorder = State(initialValue: recorder)
        _sync = State(initialValue: PhoneWatchSession(session: session, recorder: recorder))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .environment(locator)
                .environment(recorder)
                // Choosing "Current Location" (here or from the phone's sync) locates at once.
                .onChange(of: session.preferences.selectedID) { _, _ in locator.refresh(force: true) }
                .task {
                    // One-minute clock so the trust line flips without a fetch.
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(60))
                        session.tick()
                    }
                }
                // A location or model picked on the wrist swaps the cache outside `refreshIfNeeded`'s
                // return value; any change to what is cached reaches the complications.
                .onChange(of: session.cached?.meta.savedAt) { _, _ in
                    WidgetCenter.shared.reloadAllTimelines()
                }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    if phase == .active {
                        locator.refresh()
                        sync.retry()
                        Task {
                            if await session.refreshIfNeeded() {
                                WidgetCenter.shared.reloadAllTimelines()
                            }
                        }
                    }
                }
        }
    }
}
