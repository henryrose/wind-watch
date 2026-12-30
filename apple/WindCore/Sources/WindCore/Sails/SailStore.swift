import CryptoKit
import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// Sails on the phone (docs/capabilities/replays-ios.md §4.1): one directory in the App Group,
// `sails/index.json` ([SailSummary]) + `sail-<id>.json` (SailTrack) + `thumb-<id>.png` (120 px). The watch
// extension may read it (replays-record); only this store writes. Nothing here touches the network.

/// One row of the index: what the list and the Main row show without decoding a track.
public struct SailSummary: Codable, Equatable, Sendable, Identifiable {
    public enum Source: String, Codable, Sendable { case watch, gpx, other }

    public let id: String
    /// Dedupe key: SHA-256 of the start time and the fix count (first 16 hex).
    public let clientId: String
    public let start: Date
    public let tz: String
    public let dur: Double
    public let nm: Double
    public let top: Double
    public let mins: Int
    public let tacks: Int?
    /// Estimated tacks (no maneuvers recorded), shown with `≈`.
    public let estTacks: Int?
    public let venue: String
    public var boat: String?
    public var sailNo: String?
    public let source: Source
    /// The thumbnail file name in the store directory.
    public let thumb: String
    /// text2sail's id once shared (replays-share); nil until then.
    public var sharedId: String?
    /// The link text2sail returned (`https://wind.watch/r/7Q2K`), kept with `sharedId`.
    public var sharedURL: String? = nil
    /// Bytes on disk for this sail (track + thumbnail).
    public var bytes: Int
    /// The watch recording this sail was built from (replays-record), so a file that arrives twice is imported once.
    public var recordingId: String? = nil

    public var timeZone: TimeZone { TimeZone(identifier: tz) ?? .current }
}

public actor SailStore {
    public static let indexName = "index.json"
    public static let maxBoat = 24
    public static let maxSailNo = 8

    public nonisolated let directory: URL
    private var index: [SailSummary] = []
    private var loaded = false

    public init(directory: URL) { self.directory = directory }

    /// The iPhone list's sync rows (replays-record §3): sails the watch still holds, and when one last arrived.
    /// Kept beside the index in `sync.json` so `index.json` stays a plain array of rows.
    public struct SyncState: Codable, Equatable, Sendable {
        public var pendingFromWatch: Int = 0
        public var lastSync: Date?
        /// The sail the watch is sending now (its application context), for `Syncing from your watch…`.
        public var sending: WatchSync.Sending?
        /// The last file from the watch that couldn't be used (`Couldn't read a sail from your watch`).
        public var lastFailure: Date?
        /// Why, when it was read but too short for a replay (`WatchSync.reason(for:)`); nil for an unreadable file.
        public var lastFailureReason: String?
        public init(pendingFromWatch: Int = 0, lastSync: Date? = nil, sending: WatchSync.Sending? = nil, lastFailure: Date? = nil,
                    lastFailureReason: String? = nil) {
            self.pendingFromWatch = pendingFromWatch; self.lastSync = lastSync; self.sending = sending; self.lastFailure = lastFailure
            self.lastFailureReason = lastFailureReason
        }
    }
    public static let syncName = "sync.json"

    /// `<App Group>/WindWatch/sails/` (same container rules as `AppGroupStore`).
    public init(groupStore: AppGroupStore) {
        self.init(directory: groupStore.directory.appendingPathComponent("sails", isDirectory: true))
    }

    public nonisolated func trackURL(_ id: String) -> URL { directory.appendingPathComponent("sail-\(id).json") }
    public nonisolated func thumbURL(_ s: SailSummary) -> URL { directory.appendingPathComponent(s.thumb) }
    private var indexURL: URL { directory.appendingPathComponent(Self.indexName) }

    /// Newest first.
    public func all() -> [SailSummary] {
        loadIfNeeded()
        return index
    }

    public func track(_ id: String) -> SailTrack? {
        guard let data = try? Data(contentsOf: trackURL(id)) else { return nil }
        return try? SailTrack.decode(data)
    }

    /// Adds a sail, or returns the existing row when the same recording is already here (clientId).
    /// `thumbnail` renders the 120 px PNG (main actor, `ImageRenderer`).
    @discardableResult
    public func insert(_ track: SailTrack, source: SailSummary.Source,
                       thumbnail: @MainActor @Sendable (SailTrack) -> Data? = { SailThumbnail.png($0) }) async throws -> SailSummary {
        loadIfNeeded()
        let clientId = Self.clientId(track)
        if let existing = index.first(where: { $0.clientId == clientId }) { return existing }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let id = UUID().uuidString.lowercased()
        let trackData = try Self.encode(track)
        try trackData.write(to: trackURL(id), options: .atomic)
        let png = await thumbnail(track) ?? Data()
        let thumb = "thumb-\(id).png"
        try png.write(to: directory.appendingPathComponent(thumb), options: .atomic)
        let row = SailSummary(id: id, clientId: clientId, start: track.start, tz: track.tz, dur: track.dur,
                              nm: track.stats.dist, top: track.stats.top, mins: track.stats.mins,
                              tacks: track.man == nil ? nil : track.stats.tacks, estTacks: track.est?.tacks,
                              venue: track.venue, boat: track.boat, sailNo: track.no, source: source,
                              thumb: thumb, sharedId: nil, bytes: trackData.count + png.count)
        index.append(row)
        index.sort { $0.start > $1.start }
        try saveIndex()
        return row
    }

    /// A recording from the watch (`SailRecording` NDJSON): read, built (`SailBuilder`, hide ends included) and
    /// stored as `source: .watch`. The raw file is deleted afterwards, built or not (§5 #2): only the trimmed track
    /// stays. The same recording id twice returns the first row and changes nothing.
    @discardableResult
    public func insert(fromRecording url: URL, venue: String, boat: String? = nil, sailNo: String? = nil,
                       windFrom: Double? = nil, wind: SailTrack.Wind? = nil, now: Date = Date(), deleteFile: Bool = true,
                       thumbnail: @MainActor @Sendable (SailTrack) -> Data? = { SailThumbnail.png($0) }) async throws -> SailSummary {
        defer { if deleteFile { try? FileManager.default.removeItem(at: url) } }
        let contents = try SailRecording.Reader.read(url)
        loadIfNeeded()
        if let existing = index.first(where: { $0.recordingId == contents.header.id }) { return existing }
        // Tacks and gybes need the wind; without it the card shows ≈ turns (SailBuilder's estimate).
        var man: [SailTrack.Maneuver]?
        if let windFrom {
            var stats = RecordingStats(start: contents.header.start, windFrom: windFrom)
            for f in contents.fixes { stats.add(f) }
            stats.finish()
            man = stats.maneuvers
        }
        let meta = SailBuilder.Meta(id: contents.header.id, boat: Self.clean(boat, max: Self.maxBoat),
                                    no: Self.clean(sailNo, max: Self.maxSailNo), tz: contents.header.tz, venue: venue)
        let track = try SailBuilder.build(recording: contents.recording(man: man, wind: wind), meta: meta)
        var row = try await insert(track, source: .watch, thumbnail: thumbnail)
        if row.recordingId == nil, let i = index.firstIndex(where: { $0.id == row.id }) {
            index[i].recordingId = contents.header.id
            row = index[i]
            try saveIndex()
        }
        var s = syncState()
        s.lastSync = now
        try saveSync(s)
        return row
    }

    public func syncState() -> SyncState {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(Self.syncName)),
              let s = try? d.decode(SyncState.self, from: data) else { return SyncState() }
        return s
    }

    /// What the watch reports through its application context (`["pending": n]`).
    public func setPendingFromWatch(_ n: Int, sending: WatchSync.Sending? = nil) throws {
        var s = syncState()
        s.pendingFromWatch = max(0, n)
        s.sending = n > 0 ? sending : nil
        try saveSync(s)
    }

    /// A file from the watch that could not be built (discarded; the list says so, with `reason` when there is one).
    public func recordSyncFailure(at now: Date = Date(), reason: String? = nil) throws {
        var s = syncState()
        s.lastFailure = now
        s.lastFailureReason = reason
        try saveSync(s)
    }

    private func saveSync(_ s: SyncState) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        try e.encode(s).write(to: directory.appendingPathComponent(Self.syncName), options: .atomic)
    }

    /// Boat (≤ 24) and sail number (≤ 8), trimmed; empty clears. Rewrites the track so the card shows them.
    @discardableResult
    public func update(_ id: String, boat: String?, sailNo: String?) throws -> SailSummary? {
        loadIfNeeded()
        guard let i = index.firstIndex(where: { $0.id == id }), var t = track(id) else { return nil }
        let b = Self.clean(boat, max: Self.maxBoat), n = Self.clean(sailNo, max: Self.maxSailNo)
        t.boat = b
        t.no = n
        let data = try Self.encode(t)
        try data.write(to: trackURL(id), options: .atomic)
        index[i].boat = b
        index[i].sailNo = n
        index[i].bytes = data.count + ((try? Data(contentsOf: thumbURL(index[i])))?.count ?? 0)
        try saveIndex()
        return index[i]
    }

    /// The sail is shared (replays-share): text2sail's id and link, or nil for both after an unshare.
    @discardableResult
    public func setShared(_ id: String, sharedId: String?, url: String?) throws -> SailSummary? {
        loadIfNeeded()
        guard let i = index.firstIndex(where: { $0.id == id }) else { return nil }
        index[i].sharedId = sharedId
        index[i].sharedURL = sharedId == nil ? nil : url
        try saveIndex()
        return index[i]
    }

    /// The sails account was deleted: every link is gone, the sails stay on the phone.
    public func clearShared() throws {
        loadIfNeeded()
        for i in index.indices { index[i].sharedId = nil; index[i].sharedURL = nil }
        try saveIndex()
    }

    /// Removes the sail from this phone only (an unshare is `SailsAccount.unshare`).
    public func delete(_ id: String) throws {
        loadIfNeeded()
        guard let i = index.firstIndex(where: { $0.id == id }) else { return }
        let row = index.remove(at: i)
        try? FileManager.default.removeItem(at: trackURL(id))
        try? FileManager.default.removeItem(at: thumbURL(row))
        try saveIndex()
    }

    /// Every sail's files plus the index.
    public func bytesUsed() -> Int {
        loadIfNeeded()
        let size = { (u: URL) in (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        return index.reduce(size(indexURL)) { $0 + size(trackURL($1.id)) + size(thumbURL($1)) }
    }

    /// Re-reads the index from disk, dropping rows whose track is missing or does not decode.
    public func reload() {
        loaded = false
        loadIfNeeded()
    }

    // MARK: private

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: indexURL), let rows = try? d.decode([SailSummary].self, from: data) else {
            index = []
            return
        }
        let kept = rows.filter { track($0.id) != nil }
        index = kept.sorted { $0.start > $1.start }
        if kept.count != rows.count { try? saveIndex() }
    }

    private func saveIndex() throws {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        try e.encode(index).write(to: indexURL, options: .atomic)
    }

    static func encode(_ t: SailTrack) throws -> Data {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return try e.encode(t)
    }

    static func clean(_ s: String?, max: Int) -> String? {
        guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return String(t.prefix(max))
    }

    public static func clientId(_ t: SailTrack) -> String {
        let key = "\(ISO8601DateFormatter().string(from: t.start))|\(t.pts.count)"
        return SHA256.hash(data: Data(key.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }
}

/// The thumbnail: the track alone, speed-coloured, on the card ground, fitted into a square (the card's
/// still cropped to the track). 120 px PNG, metadata stripped.
public struct SailThumbnail: View {
    public let track: SailTrack
    public init(track: SailTrack) { self.track = track }

    public var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(hex: "#0B0E12")))
            let inset = size.width * 0.12
            let box = CGRect(x: inset, y: inset, width: size.width - 2 * inset, height: size.height - 2 * inset)
            let fit = SailMath.fit(track.pts, lat0: track.lat0, box: box)
            guard fit.xy.count > 1 else { return }
            let w = max(1.5, size.width / 60)
            for i in 0..<(fit.xy.count - 1) {
                var p = Path()
                p.move(to: fit.xy[i])
                p.addLine(to: fit.xy[i + 1])
                let kt = (track.pts[i][2] + track.pts[i + 1][2]) / 2
                let (r, g, b) = SailMath.speedRGB(kt)
                ctx.stroke(p, with: .color(Color(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)),
                           style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    @MainActor public static func png(_ track: SailTrack, side: CGFloat = 120) -> Data? {
        let r = ImageRenderer(content: SailThumbnail(track: track).frame(width: side, height: side))
        r.scale = 1
        guard let cg = r.cgImage else { return nil }
        #if canImport(UIKit)
        let png = UIImage(cgImage: cg).pngData()
        #else
        let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])
        #endif
        return png.map(SailPNG.strippingMetadata)
    }
}
