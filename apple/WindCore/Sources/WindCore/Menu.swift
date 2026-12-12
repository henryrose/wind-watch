import Foundation

/// The iPhone menu sheet's rows that lead somewhere (docs/capabilities/nav-and-menu.md §3–4). The ⋯
/// button opens the sheet; a row dismisses it and `MainView` pushes the route. Order is the sheet's:
/// Locations · Sail Replays · Text to Sail, a rule, then the two pickers and About.
public enum MenuRoute: String, Hashable, CaseIterable, Sendable {
    case locations
    case replays
    case textToSail
    case about

    /// Row title, and the pushed screen's title.
    public var title: String {
        switch self {
        case .locations: "Locations"
        case .replays: "Sail Replays"
        case .textToSail: "Text to Sail"
        case .about: "About"
        }
    }

    /// SF Symbol drawn 20 pt in `ink.secondary` at the row's start.
    public var systemImage: String {
        switch self {
        case .locations: "mappin.and.ellipse"
        case .replays: "point.topleft.down.to.point.bottomright.curvepath"
        case .textToSail: "message"
        case .about: "info.circle"
        }
    }

    /// What the route opens. Sail Replays and Text to Sail are placeholders that link to the web until
    /// `replays-ios` 1 and `text-to-sail-subscribe` 1 replace them.
    public enum Destination: Equatable, Sendable {
        case native
        case comingSoon(web: URL, button: String)
    }

    public var destination: Destination {
        switch self {
        case .locations, .about: .native
        case .replays: .comingSoon(web: URL(string: "https://wind.watch/replays/")!, button: "Open wind.watch/replays")
        case .textToSail: .comingSoon(web: URL(string: "https://wind.watch/text2sail/")!, button: "Open wind.watch/text2sail")
        }
    }

    /// The `WW_SCREEN` value that opens this route at launch (screenshots).
    public init?(screen: String?) {
        switch screen {
        case "location", "locations": self = .locations
        case "replays": self = .replays
        case "text2sail": self = .textToSail
        case "about": self = .about
        default: return nil
        }
    }
}

/// The grey line under a row title in the menu sheet. Inputs are optional so the sheet has no
/// dependency on the Sails store (`replays-ios`) or the next-sail feed (`text-to-sail-upcoming`).
public enum MenuSubtitle {
    public static func locations(selectedName: String) -> String { selectedName }

    /// `7 sails`, `1 sail`; `Nothing recorded yet` when there are none or the store is not there yet.
    public static func replays(count: Int?) -> String {
        guard let count, count > 0 else { return "Nothing recorded yet" }
        return count == 1 ? "1 sail" : "\(count) sails"
    }

    /// `Next sail Thu 3 pm` when known, else `Hear about sails by text`.
    public static func textToSail(nextSail: String?) -> String {
        guard let nextSail, !nextSail.isEmpty else { return "Hear about sails by text" }
        return "Next sail \(nextSail)"
    }
}

/// Fixed wording shared across screens (and, for `modelParagraph`, with `run-label`'s popover).
public enum Copy {
    /// About's model paragraph, verbatim from the pre-menu About card. `run-label` reuses its last two sentences.
    public static let modelParagraph = "HRRR is NOAA's 3 km hourly-updating forecast for the continental US; each run looks 18 hours ahead, and every 6 hours a run looks 48, so the chart's horizon moves between about 40 and 47 hours. RRFS is NOAA's newer 3 km model that replaces HRRR; it runs every 6 hours and looks about 3 days ahead. After either one's last hour the 7-day chart continues with NBM in 3-hour blocks. The run label (\"HRRR 15Z\") is the model's start time in UTC; \"as of\" is when this device last got new data."

    /// Body of the Sail Replays / Text to Sail placeholders.
    public static let comingSoon = "Coming to the app soon. For now it lives on the web."

    /// About's Privacy card.
    public static let privacy = "No account. No analytics. Forecasts are fetched from wind.watch."

    /// About's `What's a model run? →` target.
    public static let modelRunURL = URL(string: "https://wind.watch/compare.html#reading")!
    public static let privacyURL = URL(string: "https://wind.watch/privacy.html")!

    /// The last sentence of both the model paragraph and the run-label hint.
    public static let asOfSentence = "\"as of\" is when this device last got new data."

    /// What the run label means, for the trust line's popover (docs/capabilities/run-label.md). The same
    /// words as the web's `runHint` (device wording; fixtures/run-hints.json pins both):
    /// `HRRR is NOAA's 3 km hourly wind model. 17Z is the model run that started at 17:00 UTC (9 am PST). "as of" …`
    /// The local time and zone abbreviation are those of the run itself, so PST/PDT follows the run's date.
    public static func runHint(model: ForecastModel, runAt: Date, tz: TimeZone) -> String {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let hh = String(format: "%02d", utc.component(.hour, from: runAt))
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        f.dateFormat = "h a"
        f.amSymbol = "am"; f.pmSymbol = "pm"
        let zone = tz.abbreviation(for: runAt) ?? tz.identifier
        let words = switch model {
        case .hrrr: "NOAA's 3 km hourly wind model"
        case .rrfs: "NOAA's 3 km Rapid Refresh Forecast System, HRRR's successor"
        }
        return "\(model.label) is \(words). \(hh)Z is the model run that started at \(hh):00 UTC (\(f.string(from: runAt)) \(zone)). \(asOfSentence)"
    }

    /// `Wind Watch 1.4 (87) · wind.watch`, the menu sheet's footer.
    public static func versionLine(short: String, build: String) -> String { "Wind Watch \(short) (\(build)) · wind.watch" }
}
