import Foundation
import Observation

/// The sail index for SwiftUI (docs/capabilities/replays-ios.md §4.1): mirrors `SailStore` on the main actor.
@MainActor @Observable
public final class SailLibrary {
    public let store: SailStore
    public private(set) var summaries: [SailSummary] = []
    public private(set) var bytesUsed = 0
    /// The watch sync row's state (replays-record §3): pending on the watch, in flight, last arrival, last failure.
    public private(set) var syncState = SailStore.SyncState()
    /// `Tap to sync now` (set by the app's `PhoneWatchSession`; nil without a watch session).
    @ObservationIgnored public var requestSync: (@MainActor () -> Void)?

    public init(store: SailStore) { self.store = store }

    /// The list's sync row, or nil before anything has come from a watch.
    public func syncRow(now: Date = Date()) -> WatchSync.Row? { WatchSync.row(syncState, now: now) }

    /// The watch's application context: how many sails wait, and the one being sent.
    public func watchReported(pending: Int, sending: WatchSync.Sending?) async {
        guard fixtureSync == nil else { return }
        try? await store.setPendingFromWatch(pending, sending: sending)
        await refresh()
    }

    /// A recording file from the watch (`SyncReceiver`; a bad file becomes the failed row, never a crash). The outcome's
    /// `ack` goes back to the watch.
    @discardableResult
    public func receiveFromWatch(_ url: URL, windFrom: Double?, locations: [SavedLocation], fallbackVenue: String) async -> SyncReceiver.Outcome {
        let outcome = await SyncReceiver.receive(url, windFrom: windFrom, store: store, locations: locations, fallbackVenue: fallbackVenue)
        await refresh()
        return outcome
    }

    /// `WW_SYNC=syncing|synced|waiting|failed|rejected` (screenshots): the row's state, held in memory.
    public static func fixtureSync(_ key: String?, now: Date = Date()) -> SailStore.SyncState? {
        let start = ISO8601DateFormatter().date(from: "2026-12-05T19:04:09Z")!
        let sending = WatchSync.Sending(id: "fixture", start: start, tz: "America/Los_Angeles", seconds: 53 * 60, bytes: 1_200_000)
        switch key {
        case "syncing": return .init(pendingFromWatch: 1, lastSync: now.addingTimeInterval(-86_400), sending: sending)
        case "synced": return .init(lastSync: now.addingTimeInterval(-120))
        case "waiting": return .init(pendingFromWatch: 1, lastSync: now.addingTimeInterval(-86_400))
        case "failed": return .init(lastSync: now.addingTimeInterval(-86_400), lastFailure: now.addingTimeInterval(-60))
        case "rejected": return .init(lastFailure: now.addingTimeInterval(-60),
                                      lastFailureReason: WatchSync.reason(for: SailBuilder.BuildError.neverLeftTheDock))
        default: return nil
        }
    }
    private var fixtureSync: SailStore.SyncState?

    /// The App Group store, or, with `WW_SAILS=<n>` (fixtures), a fresh temporary store seeded with `n` sample sails.
    public static func make(groupID: String, environment: [String: String] = ProcessInfo.processInfo.environment) -> SailLibrary {
        let screen = environment["WW_SCREEN"]
        let seed = screen == "replays-empty" ? 0 : environment["WW_SAILS"].flatMap(Int.init)
        guard let n = seed else {
            return SailLibrary(store: SailStore(groupStore: AppGroupStore(groupID: groupID)))
        }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("WindWatchSails-\(UUID().uuidString)", isDirectory: true)
        let lib = SailLibrary(store: SailStore(directory: dir))
        lib.pendingSeed = n
        lib.pendingLink = environment["WW_SAILS_LINK"].flatMap { $0.isEmpty ? nil : $0 }
        lib.fixtureSync = fixtureSync(environment["WW_SYNC"])
        return lib
    }

    private var pendingSeed: Int?
    private var pendingLink: String?
    /// Fixture seeding in progress: every refresh waits for it (several screens refresh at launch).
    private var seeding: Task<Void, Never>?

    /// Reads the index (seeding fixtures first when asked).
    public func refresh() async {
        if let n = pendingSeed {
            pendingSeed = nil
            let store = store
            let link = pendingLink
            seeding = Task {
                for t in SailFixtures.sample(n) { _ = try? await store.insert(t, source: .gpx) }
                // `WW_SAILS_LINK=7Q2K`: the newest sail is shared under that id.
                if let link, let first = await store.all().first {
                    _ = try? await store.setShared(first.id, sharedId: link, url: "https://wind.watch/r/\(link)")
                }
            }
        }
        await seeding?.value
        summaries = await store.all()
        bytesUsed = await store.bytesUsed()
        if let fixtureSync { syncState = fixtureSync } else { syncState = await store.syncState() }
    }

    public func summary(_ id: String) -> SailSummary? { summaries.first { $0.id == id } }

    /// Boat and sail number for one sail (the store trims and caps them), then re-reads the index.
    public func update(_ id: String, boat: String?, sailNo: String?) async throws {
        try await store.update(id, boat: boat, sailNo: sailNo)
        await refresh()
    }

    /// A GPX import (`SailImport.finish`'s track) as `source: .gpx`, then re-reads the index. `isNew` is false when the
    /// same sail was already here (`SailStore` dedupes by start + fix count): the existing row comes back.
    @discardableResult
    public func importSail(_ track: SailTrack,
                           thumbnail: @MainActor @Sendable (SailTrack) -> Data? = { SailThumbnail.png($0) }) async throws -> (summary: SailSummary, isNew: Bool) {
        let before = Set(await store.all().map(\.id))
        let row = try await store.insert(track, source: .gpx, thumbnail: thumbnail)
        await refresh()
        return (row, !before.contains(row.id))
    }

    /// Records (or, with nil, forgets) a sail's text2sail link, then re-reads the index.
    public func setShared(_ id: String, sharedId: String?, url: String?) async throws {
        try await store.setShared(id, sharedId: sharedId, url: url)
        await refresh()
    }

    /// Forgets every link (the sails account was deleted).
    public func clearShared() async throws {
        try await store.clearShared()
        await refresh()
    }

    /// Removes a sail from this phone, then re-reads the index.
    public func delete(_ id: String) async throws {
        try await store.delete(id)
        await refresh()
    }

    public func thumbnail(_ s: SailSummary) -> Data? { try? Data(contentsOf: store.thumbURL(s)) }

    /// `7 sails · 1.1 MB on this iPhone`.
    public var storageLine: String { SailText.storage(count: summaries.count, bytes: bytesUsed) }
}

/// Pushed Sail Replays screens below the list (`MenuRoute.replays`). `windwatch://replays/<id>` maps to `.detail`
/// through `SailLink.resolve`.
public enum SailRoute: Hashable, Sendable {
    case detail(String)
    /// A shared replay this phone doesn't hold, read from `wind.watch/v1/replays/<id>` (app-awareness 2).
    case remote(String)
}

/// Row text for the Main row and the list, in the sail's own time zone (pure; tested).
public enum SailText {
    static func formatter(_ format: String, tz: TimeZone) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = tz
        f.dateFormat = format
        return f
    }

    /// `Sat 5 Dec`
    public static func day(_ s: SailSummary) -> String { formatter("EEE d MMM", tz: s.timeZone).string(from: s.start) }

    /// Main row: `Sat 5 Dec · 53 min · 8.7 kt top`.
    public static func mainLine(_ s: SailSummary) -> String { "\(day(s)) · \(s.mins) min · \(fmt1(s.top)) kt top" }

    /// List title: `Sat 5 Dec · Port Townsend Bay`.
    public static func title(_ s: SailSummary) -> String { "\(day(s)) · \(s.venue)" }

    /// List line: `53 min · 5.0 nm · 8.7 kt · 16 tacks` (`≈14 tacks` when estimated, nothing when unknown).
    public static func statsLine(_ s: SailSummary) -> String {
        var parts = ["\(s.mins) min", "\(fmt1(s.nm)) nm", "\(fmt1(s.top)) kt"]
        if let t = s.tacks { parts.append("\(t) tack\(t == 1 ? "" : "s")") } else if let e = s.estTacks { parts.append("≈\(e) tacks") }
        return parts.joined(separator: " · ")
    }

    /// `ILCA 7 · 212946`, or nil when neither is set.
    public static func boatLine(_ s: SailSummary) -> String? {
        let parts = [s.boat, s.sailNo].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// VoiceOver: `Sail, Saturday 5 December, 53 minutes, top 8.7 knots`.
    public static func accessibility(_ s: SailSummary) -> String {
        "Sail, \(formatter("EEEE d MMMM", tz: s.timeZone).string(from: s.start)), \(s.mins) minutes, top \(fmt1(s.top)) knots"
    }

    /// `December 2026`
    public static func month(_ s: SailSummary) -> String { formatter("MMMM yyyy", tz: s.timeZone).string(from: s.start) }

    /// Newest month first, rows newest first within it.
    public static func byMonth(_ rows: [SailSummary]) -> [(title: String, rows: [SailSummary])] {
        var out: [(title: String, rows: [SailSummary])] = []
        for r in rows.sorted(by: { $0.start > $1.start }) {
            let m = month(r)
            if out.last?.title == m { out[out.count - 1].rows.append(r) } else { out.append((m, [r])) }
        }
        return out
    }

    /// `7 sails · 1.1 MB on this iPhone`
    public static func storage(count: Int, bytes: Int) -> String {
        let mb = Double(bytes) / 1_000_000
        let size = mb < 0.1 && bytes > 0 ? "\(max(1, bytes / 1000)) KB" : "\(fmt1(mb)) MB"
        return "\(count) sail\(count == 1 ? "" : "s") · \(size) on this iPhone"
    }

    static func fmt1(_ v: Double) -> String { String(format: "%.1f", v) }
}

/// Sample sails for previews, screenshots (`WW_SAILS`) and tests: 7Q2K moved to other days and venues.
public enum SailFixtures {
    static let daysBack: [Double] = [0, 6, 69, 70, 98, 132, 161]
    static let venues = ["Port Townsend Bay", "Port Townsend Bay", "Shilshole Bay", "Shilshole Bay", "Marrowstone Pt", "Port Townsend Bay", "Port Townsend Bay"]

    /// The untrimmed 5 Dec recording 7Q2K was built from (`sail-7Q2K-raw.json`, one fix every ~2 s) as the watch
    /// would have written it: for `FakeRecorder` (replays-record slice 2), previews and tests. Accuracy is set to 5 m.
    public static var rawRecording7Q2K: SailRecording.Contents? {
        struct Raw: Decodable { let start: Date; let pts: [[Double]] }
        guard let url = Bundle.module.url(forResource: "sail-7Q2K-raw", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        guard let raw = try? d.decode(Raw.self, from: data) else { return nil }
        let fixes = raw.pts.map { SailRecording.Fix(t: $0[4], lat: $0[0], lon: $0[1], kt: $0[2], heading: $0[3], hacc: 5) }
        return .init(header: .init(id: "7q2k-raw", start: raw.start, tz: "America/Los_Angeles"), fixes: fixes, skipped: 0)
    }
    public static var rawFixes7Q2K: [SailRecording.Fix] { rawRecording7Q2K?.fixes ?? [] }

    /// The 5 Dec sail's GPX export (`sail-7Q2K.gpx`, the file the web built `7Q2K` from): `WW_SCREEN=import` preloads it.
    public static var gpx7Q2K: Data? {
        Bundle.module.url(forResource: "sail-7Q2K", withExtension: "gpx").flatMap { try? Data(contentsOf: $0) }
    }

    public static func sample(_ n: Int) -> [SailTrack] {
        guard n > 0, let base = try? SailTrack.load(fixture: "sail-7Q2K") else { return [] }
        return (0..<min(n, daysBack.count)).map { i in
            var t = base
            t.start = base.start.addingTimeInterval(-daysBack[i] * 86400 - Double(i) * 1800)
            t.venue = venues[i]
            if i > 0 { t.id = "S\(i)\(base.id)"; t.boat = i % 3 == 0 ? nil : base.boat; t.no = i % 3 == 0 ? nil : base.no }
            return t
        }
    }
}
