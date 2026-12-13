import Foundation

// GPX import on the iPhone (docs/capabilities/replays-ios.md §3 "Import", §6 slice 3): the picked files become one
// stitched `SailTrack` preview (`GPXParser` + `SailBuilder.build(gpx:)`, hide-ends included), the venue is the
// nearest saved location within 5 nm, and every failure is one of the §3 strings. Pure: the sheet runs `prepare`
// off the main actor and hands `finish`'s track to `SailStore.insert(_:source: .gpx)`, which dedupes.

public enum SailImport {
    /// One picked file: its name (for the error line when several were picked) and its bytes.
    public struct File: Sendable {
        public var name: String
        public var data: Data
        public init(name: String, data: Data) { self.name = name; self.data = data }
    }

    /// What the sheet previews: the built track (venue, boat and sail number filled in by `finish`).
    public struct Draft: Sendable, Equatable {
        public var track: SailTrack
        public var fileCount: Int
        /// The nearest saved location's name within 5 nm of the track, else "".
        public var suggestedVenue: String
    }

    public enum Failure: Error, Equatable, Sendable {
        /// Not a GPX track: no `<trkpt>` with a time, unreadable XML, or a DTD (refused, replays-swift §5 #1).
        case noPositions(file: String?)
        /// Built nothing that looks like sailing: too few fixes, under 2 minutes moving, or never left the dock.
        case tooShort
        /// Over the parser's 20 MB / 200 000-point caps.
        case tooLarge(file: String?)

        /// The §3 strings (`No positions in this file`, `Too short to be a sail (under 2 minutes moving)`), with the
        /// file's name when several were picked.
        public var message: String {
            switch self {
            case .noPositions(let f): f.map { "No positions in \($0)" } ?? "No positions in this file"
            case .tooShort: "Too short to be a sail (under 2 minutes moving)"
            case .tooLarge(let f): f.map { "\($0) is too large to import" } ?? "This file is too large to import"
            }
        }
    }

    /// §6 slice 3: the venue is prefilled from a saved location within 5 nm.
    public static let venueRadius = 5 * 1852.0

    /// The nearest saved location (never the "Current Location" row) within `venueRadius` metres.
    public static func nearestVenue(lat: Double, lon: Double, in locations: [SavedLocation]) -> SavedLocation? {
        locations
            .filter { !$0.isCurrentLocation }
            .map { ($0, SailMath.distance([lat, lon], [$0.lat, $0.lon])) }
            .filter { $0.1 <= venueRadius }
            .min { $0.1 < $1.1 }?.0
    }

    /// Parse every file, stitch them into one sail and suggest a venue. `defaultTZ` is used when no saved location is
    /// near (the track's own clock is UTC; the zone only names the day on the card).
    public static func prepare(_ files: [File], locations: [SavedLocation],
                               defaultTZ: String = TimeZone.current.identifier) throws(Failure) -> Draft {
        guard !files.isEmpty else { throw .noPositions(file: nil) }
        let named = files.count > 1
        var fixes: [[SailBuilder.Fix]] = []
        for f in files {
            do { fixes.append(try GPXParser.parse(f.data)) } catch let e as GPXParser.ParseError {
                switch e {
                case .tooLarge, .tooManyPoints: throw .tooLarge(file: named ? f.name : nil)
                case .noTrackPoints, .doctypeNotAllowed, .malformed: throw .noPositions(file: named ? f.name : nil)
                }
            } catch { throw .noPositions(file: named ? f.name : nil) }
        }
        let all = fixes.flatMap { $0 }
        guard let anchor = all.first else { throw .noPositions(file: nil) }
        let lat = all.reduce(0) { $0 + $1.lat } / Double(all.count)
        let lon = all.reduce(0) { $0 + $1.lon } / Double(all.count)
        let near = nearestVenue(lat: lat, lon: lon, in: locations) ?? nearestVenue(lat: anchor.lat, lon: anchor.lon, in: locations)
        let tz = near.map(\.tz).flatMap { TimeZone(identifier: $0) != nil ? $0 : nil } ?? defaultTZ
        let track: SailTrack
        do { track = try SailBuilder.build(gpx: fixes, meta: .init(id: newId(), tz: tz, venue: near?.name ?? "")) }
        catch { throw .tooShort }
        return Draft(track: track, fileCount: files.count, suggestedVenue: near?.name ?? "")
    }

    /// The track to store: venue (trimmed; required by the sheet), boat ≤ 24 and sail number ≤ 8 (empty → nil),
    /// the same caps as `SailStore.update`.
    public static func finish(_ draft: Draft, venue: String, boat: String?, sailNo: String?) -> SailTrack {
        func clean(_ s: String?, _ cap: Int) -> String? {
            guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return String(t.prefix(cap))
        }
        var t = draft.track
        t.venue = venue.trimmingCharacters(in: .whitespacesAndNewlines)
        t.boat = clean(boat, SailStore.maxBoat)
        t.no = clean(sailNo, SailStore.maxSailNo)
        return t
    }

    /// A card id like the web's (`7Q2K`): 4 characters, no 0/O/1/I. It seeds the card's icon; the store keys rows by UUID.
    public static func newId() -> String {
        let alphabet = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        return String((0..<4).map { _ in alphabet.randomElement()! })
    }

    /// The preview's stats line: `Sat 5 Dec · 53 min · 5.0 nm · 8.7 kt`, in the track's zone.
    public static func previewLine(_ t: SailTrack) -> String {
        let tz = TimeZone(identifier: t.tz) ?? .current
        let day = SailText.formatter("EEE d MMM", tz: tz).string(from: t.start)
        return "\(day) · \(t.stats.mins) min · \(SailText.fmt1(t.stats.dist)) nm · \(SailText.fmt1(t.stats.top)) kt"
    }

    /// `Import 3 files as one sail?` / `Import this sail?`.
    public static func title(fileCount: Int) -> String {
        fileCount > 1 ? "Import \(fileCount) files as one sail?" : "Import this sail?"
    }
}

/// `windwatch://replays/<id>` (replays-ios §4.2): the list, or a sail's detail when this phone has that id. The
/// app-awareness capability later adds the universal links; this route stays as the store-side target.
public enum SailLink: Equatable, Sendable {
    case list
    case detail(String)

    /// `windwatch://replays` → `.list`; `windwatch://replays/<id>` → `.detail(id)` when `known` has it (any case),
    /// else `.list`. Any other URL → nil.
    public static func resolve(_ url: URL, known: [String]) -> SailLink? {
        guard url.scheme?.lowercased() == "windwatch", url.host()?.lowercased() == "replays" else { return nil }
        let parts = url.path().split(separator: "/").map(String.init)
        guard parts.count <= 1 else { return nil }
        guard let raw = parts.first?.removingPercentEncoding?.lowercased() else { return .list }
        return known.first { $0.lowercased() == raw }.map { .detail($0) } ?? .list
    }
}
