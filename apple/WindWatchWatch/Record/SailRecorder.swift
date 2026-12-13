import CoreLocation
import Foundation
import HealthKit
import WindCore

/// The real `RecordEngine` (replays-record §4.2): a HealthKit Sailing workout, so watchOS keeps the app and GPS running
/// with the wrist down, plus `CLLocationManager` at best-for-navigation accuracy, about one fix a second.
///
/// HealthKit scope (§5 #1): shares the workout type only, reads nothing. No `HKWorkoutRouteBuilder` (§5 #3), so Health
/// holds the workout's time only. HealthKit has no sailing distance type; writing distance would mean asking to share
/// an unrelated one (paddle sports, rowing), so the workout carries no distance and the sail's distance lives in the
/// app.
@MainActor final class SailRecorder: NSObject, RecordEngine {
    /// Fixes less accurate than this are dropped (Watch-Record-Spec "Session").
    static let maxAccuracy: CLLocationAccuracy = 30
    private static let knots = 3600.0 / 1852.0

    private let health = HKHealthStore()
    private let location = CLLocationManager()
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?
    private var start = Date()
    private var onFix: (@MainActor (SailRecording.Fix) -> Void)?
    private var authWaiters: [CheckedContinuation<CLAuthorizationStatus, Never>] = []

    /// What `start` asks HealthKit for: share workouts, read nothing.
    static let shareTypes: Set<HKSampleType> = [HKObjectType.workoutType()]
    static let readTypes: Set<HKObjectType> = []

    override init() {
        super.init()
        location.delegate = self
        location.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        location.activityType = .otherNavigation
        location.distanceFilter = kCLDistanceFilterNone
    }

    func start(at start: Date, onFix: @escaping @MainActor (SailRecording.Fix) -> Void) async throws {
        guard HKHealthStore.isHealthDataAvailable() else { throw RecordDenial.health }
        do {
            try await health.requestAuthorization(toShare: Self.shareTypes, read: Self.readTypes)
        } catch {
            throw RecordDenial.health
        }
        guard health.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized else { throw RecordDenial.health }

        var status = location.authorizationStatus
        if status == .notDetermined {
            location.requestWhenInUseAuthorization()
            status = await withCheckedContinuation { authWaiters.append($0) }
        }
        guard status == .authorizedWhenInUse || status == .authorizedAlways else { throw RecordDenial.location }

        let config = HKWorkoutConfiguration()
        config.activityType = .sailing
        config.locationType = .outdoor
        let session: HKWorkoutSession
        do {
            session = try HKWorkoutSession(healthStore: health, configuration: config)
        } catch {
            throw RecordDenial.health
        }
        let builder = session.associatedWorkoutBuilder()
        self.session = session
        self.builder = builder
        self.start = start
        self.onFix = onFix
        session.startActivity(with: start)
        try? await builder.beginCollection(at: start)
        location.startUpdatingLocation()
    }

    func stop(distanceMeters: Double, end: Date) async {
        location.stopUpdatingLocation()
        onFix = nil
        session?.end()
        if let builder {
            try? await builder.endCollection(at: end)
            _ = try? await builder.finishWorkout()
        }
        session = nil
        builder = nil
    }

    fileprivate func deliver(_ locations: [CLLocation]) {
        guard let onFix else { return }
        for l in locations where l.horizontalAccuracy >= 0 && l.horizontalAccuracy <= Self.maxAccuracy {
            let t = l.timestamp.timeIntervalSince(start)
            guard t >= 0 else { continue }
            onFix(.init(t: t, lat: l.coordinate.latitude, lon: l.coordinate.longitude,
                        kt: l.speed >= 0 ? l.speed * Self.knots : nil,
                        heading: l.course >= 0 ? l.course : nil,
                        hacc: l.horizontalAccuracy))
        }
    }

    fileprivate func authorizationChanged(_ status: CLAuthorizationStatus) {
        guard status != .notDetermined else { return }
        let waiters = authWaiters
        authWaiters.removeAll()
        for w in waiters { w.resume(returning: status) }
    }
}

extension SailRecorder: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        MainActor.assumeIsolated { self.deliver(locations) }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated { self.authorizationChanged(status) }
    }
}
