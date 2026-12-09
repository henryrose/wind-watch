import Foundation
import Testing
@testable import WindCore

@Suite("ForecastModel (HRRR / RRFS)")
struct ForecastModelTests {
    @Test func labelsAndQuery() {
        #expect(ForecastModel.hrrr.label == "HRRR")
        #expect(ForecastModel.rrfs.label == "RRFS")
        #expect(ForecastModel.hrrr.queryValue == nil)
        #expect(ForecastModel.rrfs.queryValue == "rrfs")
        #expect(ForecastModel(payloadModel: "ncep_rrfs_conus") == .rrfs)
        #expect(ForecastModel(payloadModel: "ncep_hrrr_conus") == .hrrr)
        #expect(ForecastModel(payloadModel: "something_new") == .hrrr)
    }

    @Test func hrrrURLsAreUnchangedAndRRFSAddsTheQuery() {
        let client = WindClient(baseURL: URL(string: "https://example.test")!)
        #expect(client.url(location: nil).absoluteString == "https://example.test/v1/wind")
        #expect(client.url(location: nil, model: .hrrr).absoluteString == "https://example.test/v1/wind")
        #expect(client.url(location: nil, model: .rrfs).absoluteString == "https://example.test/v1/wind?model=rrfs")
        let point = CustomLocation(lat: 47.6, lon: -122.3)
        #expect(client.url(location: point, model: .hrrr).query == "lat=47.60&lon=-122.30")
        #expect(client.url(location: point, model: .rrfs).query == "lat=47.60&lon=-122.30&model=rrfs")
    }

    @Test func preferencesStoredBeforeRRFSDecodeAsHRRR() throws {
        let id = SavedLocation.portTownsendBay.id
        let old = try JSONEncoder().encode(LocationSettings.Preferences.default)
        var json = try #require(JSONSerialization.jsonObject(with: old) as? [String: Any])
        json.removeValue(forKey: "model")
        let decoded = try JSONDecoder().decode(LocationSettings.Preferences.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.model == .hrrr)
        #expect(decoded.selectedID == id)
        // An unknown model (a newer build's) falls back to HRRR instead of losing the list.
        json["model"] = "gfs"
        let unknown = try JSONDecoder().decode(LocationSettings.Preferences.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(unknown.model == .hrrr)
        #expect(unknown.locations == LocationSettings.Preferences.default.locations)
    }

    @Test func modelRoundTripsThroughDefaultsAndTheWatchContext() throws {
        var prefs = LocationSettings.Preferences.default
        let first = prefs.setModel(.rrfs)
        let again = prefs.setModel(.rrfs)
        #expect(first)
        #expect(!again)
        let ctx = LocationSettings.applicationContext(prefs)
        #expect(LocationSettings.preferences(fromApplicationContext: ctx).model == .rrfs)
        #expect(prefs.fetchTarget == FetchTarget(location: nil, model: .rrfs))
    }

    @Test func forecastLabelsFollowThePayloadModel() {
        var payload = PreviewData.payload
        let hrrr = Forecast(payload: payload, isDefault: true)
        #expect(hrrr.modelLabel == "HRRR")
        #expect(hrrr.run.hasPrefix("HRRR "))
        #expect(Derivations.horizonLabel(forecast: hrrr).hasPrefix("HRRR ends "))

        payload.model = "ncep_rrfs_conus"
        let rrfs = Forecast(payload: payload, isDefault: true)
        #expect(rrfs.modelLabel == "RRFS")
        #expect(rrfs.run.hasPrefix("RRFS "))
        #expect(rrfs.runHour == hrrr.runHour)
        #expect(rrfs.runHour.hasSuffix("Z") && !rrfs.runHour.contains(" "))
        #expect(Derivations.horizonLabel(forecast: rrfs).hasPrefix("RRFS ends "))
        #expect(Derivations.weekSubtitle(forecast: rrfs).contains("RRFS"))
        #expect(!Derivations.weekSubtitle(forecast: rrfs).contains("HRRR"))
    }
}

@Suite("ForecastSession model switch")
@MainActor
struct ForecastSessionModelTests {
    @Test func switchingModelDropsTheCacheAndSyncs() throws {
        let prefix = "test.\(UUID().uuidString.lowercased())"
        let suite = AppGroupStore.groupID(bundlePrefix: prefix)
        let store = AppGroupStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("WindCoreModel-\(UUID().uuidString)", isDirectory: true))
        try store.save(payloadData: try PreviewData.payload.encoded(), etag: "\"e\"", at: .now)
        // No API base: the refetch after the switch is a no-op, so the dropped cache stays dropped.
        let session = ForecastSession(bundleInfo: ["WWBundlePrefix": prefix], environment: [:],
                                      mirrorFixtureToGroup: false, store: store)
        defer { session.defaults.removePersistentDomain(forName: suite); try? store.clear() }
        var pushed: [ForecastModel] = []
        session.onPreferencesChanged = { pushed.append($0.model) }

        #expect(session.forecast != nil)
        session.setModel(.hrrr) // already selected: nothing happens
        #expect(pushed.isEmpty)
        #expect(session.forecast != nil)

        session.setModel(.rrfs)
        #expect(pushed == [.rrfs])
        #expect(session.forecast == nil)
        #expect(store.load() == nil)
        #expect(LocationSettings.load(from: session.defaults).model == .rrfs)

        // The watch receiving the phone's switch back to HRRR reloads and reports a change.
        var back = session.preferences
        back.setModel(.hrrr)
        LocationSettings.save(back, to: session.defaults)
        #expect(session.reloadPreferences() == true)
        #expect(session.preferences.model == .hrrr)
    }
}
