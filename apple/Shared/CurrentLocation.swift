import CoreLocation
import Observation
import WindCore

/// Feeds the "Current Location" row: one-shot, kilometre-accuracy fixes from this device
/// (`CLLocationManager.requestLocation`) handed to `ForecastSession.updateCurrentFix`, then the
/// fix's place name from the reverse geocoder. Locates only while that row is selected: on
/// foreground, on selection, and when permission is granted. The phone and the watch each locate
/// themselves; fixes are never synced. Compiled into the two apps; the complications fetch the
/// last fix the watch app stored.
@MainActor
@Observable
final class CurrentLocationProvider: NSObject, CLLocationManagerDelegate {
    enum Status: Equatable {
        case idle
        case locating
        /// Permission refused or restricted: Settings is the only way back.
        case denied
        /// The fix is outside the HRRR grid; the last good fix (if any) is kept.
        case outsideCoverage
        case failed
    }

    private(set) var status: Status = .idle

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private let session: ForecastSession
    @ObservationIgnored private var lastRequest: Date?

    /// Foreground re-locates at most this often (selection and permission changes always do).
    static let minInterval: TimeInterval = 120

    init(session: ForecastSession) {
        self.session = session
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer
        if Self.isDenied(manager.authorizationStatus) { status = .denied }
    }

    var isDenied: Bool { status == .denied }

    /// Locates when "Current Location" is selected (foreground, selection change).
    func refresh(force: Bool = false) {
        guard session.preferences.selected.isCurrentLocation, !session.isFixture else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            status = .locating
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            status = .denied
        default:
            if !force, status != .failed, let last = lastRequest,
               Date.now.timeIntervalSince(last) < Self.minInterval { return }
            lastRequest = .now
            status = .locating
            manager.requestLocation()
        }
    }

    private static func isDenied(_ s: CLAuthorizationStatus) -> Bool { s == .denied || s == .restricted }

    private func handle(lat: Double, lon: Double) async {
        guard HRRRCoverage.contains(lat: lat, lon: lon) else {
            status = .outsideCoverage
            return
        }
        status = .idle
        // Store (and fetch) at once; the name follows when the geocoder answers.
        guard session.updateCurrentFix(CurrentFix(lat: lat, lon: lon)) || session.preferences.currentFix?.name == nil
        else { return }
        if let name = await Self.placeName(lat: lat, lon: lon) {
            session.updateCurrentFix(CurrentFix(lat: lat, lon: lon, name: name))
        }
    }

    /// The best nearby name (water, park, town: `GeocodedNames.suggestion`); nil when none.
    private static func placeName(lat: Double, lon: Double) async -> String? {
        #if os(iOS)
        return await PlaceNamer.reverse(lat: lat, lon: lon)?.names.suggestion
        #else
        guard let mark = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: lat, longitude: lon)).first
        else { return nil }
        return GeocodedNames(areasOfInterest: mark.areasOfInterest ?? [], inlandWater: mark.inlandWater,
                             ocean: mark.ocean, locality: mark.locality, subLocality: mark.subLocality,
                             administrativeArea: mark.administrativeArea).suggestion
        #endif
    }

    // MARK: - CLLocationManagerDelegate (main thread, since the manager was made there)

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let s = manager.authorizationStatus
        Task { @MainActor in
            if Self.isDenied(s) {
                self.status = .denied
            } else if s != .notDetermined {
                if self.status == .denied { self.status = .idle }
                self.refresh(force: true)
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        let (lat, lon) = (c.latitude, c.longitude)
        Task { @MainActor in await self.handle(lat: lat, lon: lon) }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        let denied = (error as? CLError)?.code == .denied
        Task { @MainActor in self.status = denied ? .denied : .failed }
    }
}
