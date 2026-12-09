import Foundation

/// The short-range model behind the hourly forecast (DESIGN §4.2b). HRRR is the default and is
/// fetched with no `model` query, so its URLs, ETags and caches are the same as before RRFS.
///
/// - HRRR: a new run every hour; the chart reaches about 40–47 hours.
/// - RRFS: NOAA's successor to HRRR, a new run every 6 hours; the chart reaches about 3 days.
public enum ForecastModel: String, Codable, Sendable, CaseIterable, Hashable {
    case hrrr
    case rrfs

    /// Short display name: `HRRR`, `RRFS`.
    public var label: String { rawValue.uppercased() }

    /// The value sent as `?model=`, nil for HRRR (the server's default).
    public var queryValue: String? { self == .hrrr ? nil : rawValue }

    /// One line for the settings caption; short enough for a 41 mm watch plate.
    public var detail: String {
        switch self {
        case .hrrr: "Hourly runs · ~2 days"
        case .rrfs: "6-hourly runs · ~3 days"
        }
    }

    /// The model named by a payload's `model` (`ncep_rrfs_conus` → `.rrfs`); HRRR for anything else.
    public init(payloadModel: String) {
        self = payloadModel.lowercased().contains("rrfs") ? .rrfs : .hrrr
    }
}

/// What a device fetches: a point (nil = the server default) from one model. When it changes, the
/// cached payload belongs to something else and is dropped.
public struct FetchTarget: Sendable, Hashable {
    public var location: CustomLocation?
    public var model: ForecastModel

    public init(location: CustomLocation?, model: ForecastModel) {
        self.location = location
        self.model = model
    }
}
