import Foundation
import Testing
@testable import WindCore

@Suite("Current Location row and fix")
struct CurrentLocationTests {
    typealias Preferences = LocationSettings.Preferences

    let here = CurrentFix(lat: 48.10, lon: -122.68, at: Date(timeIntervalSince1970: 1_000))

    @Test func rowIsNeverTheServerDefault() {
        #expect(SavedLocation.currentLocation.isCurrentLocation)
        #expect(!SavedLocation.currentLocation.isServerDefault)
        #expect(!SavedLocation.portTownsendBay.isCurrentLocation)
    }

    @Test func addInsertsAtTopSelectsAndIsIdempotent() {
        var p = Preferences.default
        let r1 = p.addCurrentLocation()
        #expect(r1)
        #expect(p.locations.map(\.id) == [SavedLocation.currentLocationID, SavedLocation.portTownsendBay.id])
        #expect(p.selected.isCurrentLocation && p.hasCurrentLocation)
        p.select(SavedLocation.portTownsendBay.id)
        let r2 = p.addCurrentLocation()
        #expect(r2)
        #expect(p.count == 2 && p.selected.isCurrentLocation)
    }

    @Test func addRefusedWhenFull() {
        var p = LocationSettings.fixture(count: 12)
        let r3 = p.addCurrentLocation()
        #expect(!r3)
        #expect(!p.hasCurrentLocation)
    }

    @Test func awaitsAFixThenFetchesIt() {
        var p = Preferences.default
        p.addCurrentLocation()
        #expect(p.awaitingFix && p.activeCustom == nil)
        #expect(p.selectedName == "Current Location")
        let r4 = p.setCurrentFix(here)
        #expect(r4)
        #expect(!p.awaitingFix)
        #expect(p.activeCustom == CustomLocation(lat: 48.10, lon: -122.68))
        #expect(p.selectedName == "Current Location") // no geocoded name yet
    }

    @Test func smallMovesAreIgnoredButANameIsTaken() {
        var p = Preferences.default
        p.addCurrentLocation()
        p.setCurrentFix(here)
        let nearby = CurrentFix(lat: 48.105, lon: -122.68) // ~550 m
        let r5 = p.setCurrentFix(nearby)
        #expect(!r5)
        #expect(p.currentFix == here)
        let r6 = p.setCurrentFix(CurrentFix(lat: 48.105, lon: -122.68, name: "Marrowstone Island"))
        #expect(r6)
        #expect(p.currentFix?.lat == 48.10 && p.selectedName == "Marrowstone Island")
        let far = CurrentFix(lat: 48.20, lon: -122.68) // ~11 km
        let r7 = p.setCurrentFix(far)
        #expect(r7)
        #expect(p.currentFix == far && p.selectedName == "Current Location")
    }

    @Test func renamedRowKeepsItsName() {
        var p = Preferences.default
        p.addCurrentLocation()
        p.setCurrentFix(CurrentFix(lat: 48.1, lon: -122.68, name: "Marrowstone Island"))
        p.rename(SavedLocation.currentLocationID, to: "Wherever I am")
        #expect(p.selectedName == "Wherever I am")
    }

    @Test func fixStaysOnDeviceButPersists() throws {
        var p = Preferences.default
        p.addCurrentLocation()
        p.setCurrentFix(here)
        let stored = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(p))
        #expect(stored == p)
        let synced = LocationSettings.preferences(fromApplicationContext: LocationSettings.applicationContext(p))
        #expect(synced.currentFix == nil && synced.selected.isCurrentLocation)
        var watch = Preferences.default
        watch.setCurrentFix(CurrentFix(lat: 47.6, lon: -122.3))
        #expect(synced.keepingFix(of: watch).currentFix?.lat == 47.6)
    }

    @Test func distance() {
        let a = CurrentFix(lat: 48.0, lon: -122.0), b = CurrentFix(lat: 49.0, lon: -122.0)
        #expect(abs(a.distance(to: b) - 111_195) < 50)
    }
}

@Suite("ForecastSession current location")
@MainActor
struct ForecastSessionCurrentLocationTests {
    @Test func fixUpdatesNameAndKeepsTheCacheWhileRefetching() throws {
        let h = try ForecastSessionSyncTests.Harness(fixture: false)
        defer { h.cleanup() }
        #expect(h.session.addCurrentLocation())
        #expect(h.session.preferences.awaitingFix)
        #expect(h.session.locationName == "Current Location")
        #expect(h.session.updateCurrentFix(CurrentFix(lat: 48.1, lon: -122.68, name: "Marrowstone Island")))
        #expect(h.session.locationName == "Marrowstone Island")
        #expect(LocationSettings.load(from: h.session.defaults).currentFix?.name == "Marrowstone Island")
        #expect(!h.session.updateCurrentFix(CurrentFix(lat: 48.1001, lon: -122.68)))
    }

    @Test func noFetchWhileAwaitingAFix() async throws {
        let h = try ForecastSessionSyncTests.Harness(fixture: false, seeded: false)
        defer { h.cleanup() }
        h.session.addCurrentLocation()
        #expect(await h.session.refreshIfNeeded(force: true) == false)
        #expect(!h.session.isUpdating)
    }
}
