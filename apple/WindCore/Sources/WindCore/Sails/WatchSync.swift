import Foundation

/// Watch → iPhone sail sync over WatchConnectivity (replays-record §4.2–4.3). The WCSession delegate lives in the apps
/// (`apple/Shared/PhoneWatchSession.swift`); everything it decides is here so it runs under `swift test`:
/// - `route(…)`: what an application context, message or file is (location list, pending count, sync request, recording).
/// - `SyncSender` (watch): which saved recordings still need sending, the `.sent` and `.done` markers, and the delete
///   after the phone's ack.
/// - `SyncReceiver` (iPhone): a received file → `SailStore.insert(fromRecording:)` → an `Ack` back to the watch; a bad
///   file is counted, never thrown.
///
/// A finished file transfer only means the file reached the phone's system, not that the phone kept a sail. So the
/// watch deletes its copy (and says `On your iPhone`) only when the phone's ack says `saved`; a `rejected` ack (a
/// recording too short to make a replay) carries the reason to the Saved screen. With no ack 5 min after the transfer
/// the watch sends it again; the phone dedupes by recording id, so a repeat is harmless.
/// - `Row`: the list's sync row (`Syncing from your watch…`, `Synced 2 min ago`, `1 sail waiting on your watch`).
public enum WatchSync {
    /// Watch → iPhone application context: sails saved on the watch and not yet acked.
    public static let pendingKey = "sailsPending"
    /// Watch → iPhone application context: the sail being sent now (`Sending` as JSON).
    public static let sendingKey = "sailsSending"
    /// iPhone → watch message: `Tap to sync now`.
    public static let syncNowKey = "sailsSyncNow"
    /// iPhone → watch user info (`transferUserInfo`, queued until delivered): the phone's answer for one recording.
    public static let ackKey = "sailsAck"
    public static let ackResultKey = "sailsAckResult"
    public static let ackReasonKey = "sailsAckReason"
    /// File metadata.
    public static let kindKey = "kind"
    public static let recordingKind = "recording"

    /// What one transfer carries, also shown on the phone while it is under way.
    public struct Sending: Codable, Equatable, Sendable {
        public var id: String
        public var start: Date
        public var tz: String
        public var seconds: Double
        public var bytes: Int
        public init(id: String, start: Date, tz: String, seconds: Double, bytes: Int) {
            self.id = id; self.start = start; self.tz = tz; self.seconds = seconds; self.bytes = bytes
        }
    }

    public enum Route: Equatable, Sendable {
        /// The phone's location list (`LocationSettings.applicationContext`).
        case locations
        /// The watch's pending count and the sail in flight.
        case pending(Int, Sending?)
        /// The phone asks the watch to retry now.
        case syncNow
        /// A recording file: its id and the forecast wind at Start.
        case recording(id: String, windFrom: Double?)
        /// The phone's answer for one recording.
        case ack(id: String, Ack)
        case ignore
    }

    /// What the phone did with a recording.
    public enum Ack: Equatable, Sendable {
        /// In the phone's Sail Replays: the watch may delete its copy.
        case saved
        /// Read, but too little track to make a replay (the reason, for the watch's Saved screen and the phone's row).
        case rejected(String)
    }

    /// Why a recording couldn't become a replay, in words; nil for an error that isn't about the track itself
    /// (an unreadable file: no ack, so the watch sends it again).
    public static func reason(for error: any Error) -> String? {
        switch error as? SailBuilder.BuildError {
        case .neverLeftTheDock: "It never got \(Int(SailCardLayout.hideRadius)) m from where you started"
        case .tooFewFixes: "It has almost no GPS fixes"
        case .noTimeOnTheWater: "It has no stretch at sailing speed"
        case nil: nil
        }
    }


    /// An application context from the other side. The phone sends the location list; the watch sends its pending count.
    public static func route(context: [String: Any]) -> [Route] {
        var out: [Route] = []
        if context[LocationSettings.locationsKey] != nil { out.append(.locations) }
        if let n = context[pendingKey] as? Int {
            let sending = (context[sendingKey] as? Data).flatMap { try? decoder.decode(Sending.self, from: $0) }
            out.append(.pending(n, sending))
        }
        return out
    }

    public static func route(message: [String: Any]) -> Route {
        (message[syncNowKey] as? Bool) == true ? .syncNow : .ignore
    }

    public static func route(userInfo u: [String: Any]) -> Route {
        guard let id = u[ackKey] as? String, !id.isEmpty else { return .ignore }
        switch u[ackResultKey] as? String {
        case "saved": return .ack(id: id, .saved)
        case "rejected": return .ack(id: id, .rejected(u[ackReasonKey] as? String ?? ""))
        default: return .ignore
        }
    }

    public static func userInfo(id: String, ack: Ack) -> [String: Any] {
        switch ack {
        case .saved: [ackKey: id, ackResultKey: "saved"]
        case .rejected(let why): [ackKey: id, ackResultKey: "rejected", ackReasonKey: why]
        }
    }

    public static func route(fileMetadata m: [String: Any]?) -> Route {
        guard let m, m[kindKey] as? String == recordingKind, let id = m["id"] as? String, !id.isEmpty else { return .ignore }
        return .recording(id: id, windFrom: m["windFrom"] as? Double)
    }

    public static func context(pending: Int, sending: Sending?) -> [String: Any] {
        var c: [String: Any] = [pendingKey: pending]
        if let sending, let d = try? encoder.encode(sending) { c[sendingKey] = d }
        return c
    }

    public static func metadata(for sail: RecordedSail, bytes: Int) -> [String: Any] {
        var m: [String: Any] = [kindKey: recordingKind, "id": sail.id, "start": sail.start.formatted(.iso8601), "bytes": bytes]
        if let w = sail.windFrom { m["windFrom"] = w }
        return m
    }

    static var encoder: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }
    static var decoder: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }

    // MARK: - The iPhone list row

    public enum Row: Equatable, Sendable {
        case syncing(title: String, detail: String)
        case synced(title: String, detail: String)
        case waiting(title: String, detail: String)
        case failed(title: String, detail: String)
    }

    /// Syncing beats waiting beats a recent failure beats synced; nil before the first sail from a watch.
    public static func row(_ s: SailStore.SyncState, now: Date) -> Row? {
        if s.pendingFromWatch > 0, let x = s.sending {
            return .syncing(title: "Syncing from your watch…", detail: sendingDetail(x))
        }
        if s.pendingFromWatch > 0 {
            let n = s.pendingFromWatch
            return .waiting(title: "\(n) \(n == 1 ? "sail" : "sails") waiting on your watch",
                            detail: "Open Wind Watch on the watch with your iPhone nearby")
        }
        if let f = s.lastFailure, f > (s.lastSync ?? .distantPast) {
            if let why = s.lastFailureReason { return .failed(title: rejectedTitle, detail: why) }
            return .failed(title: "Couldn't read a sail from your watch", detail: "Tap to sync now")
        }
        if let t = s.lastSync { return .synced(title: "Synced \(ago(t, now: now))", detail: "Tap to sync now") }
        return nil
    }

    /// A watch sail the phone read but couldn't make a replay from; the row's detail says why.
    public static let rejectedTitle = "A sail from your watch was too short for a replay"

    /// `Sat 5 Dec · 53 min · 1.2 MB · about 20 s` (≈ 60 KB/s over Bluetooth, rounded up to 10 s).
    public static func sendingDetail(_ x: Sending) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: x.tz) ?? .current
        f.dateFormat = "EEE d MMM"
        let mb = Double(x.bytes) / 1_000_000
        let size = mb >= 0.1 ? String(format: "%.1f MB", mb) : "\(max(1, x.bytes / 1000)) KB"
        let secs = max(10, Int((Double(x.bytes) / 60_000 / 10).rounded(.up)) * 10)
        return "\(f.string(from: x.start)) · \(Int((x.seconds / 60).rounded())) min · \(size) · about \(secs) s"
    }

    /// `just now`, `2 min ago`, `3 h ago`, `2 days ago`.
    public static func ago(_ t: Date, now: Date) -> String {
        let s = max(0, now.timeIntervalSince(t))
        if s < 60 { return "just now" }
        if s < 3600 { return "\(Int(s / 60)) min ago" }
        if s < 86_400 { return "\(Int(s / 3600)) h ago" }
        let d = Int(s / 86_400)
        return d == 1 ? "1 day ago" : "\(d) days ago"
    }
}

// MARK: - Watch side

/// The WCSession calls the sender needs (a fake in tests).
@MainActor public protocol RecordingTransport: AnyObject {
    /// Activated and paired with the Wind Watch iPhone app installed.
    var canSend: Bool { get }
    /// Recording ids with a transfer already queued (`outstandingFileTransfers`).
    var inFlight: Set<String> { get }
    func send(file: URL, metadata: [String: Any])
    func publish(context: [String: Any])
}

/// Sends every saved, un-acked recording in `directory` (the watch's `recordings/`). Retries on activation, reachability
/// changes, foreground and `Tap to sync now`; WatchConnectivity itself retries a queued transfer until it lands.
@MainActor public final class SyncSender {
    public let directory: URL
    public weak var transport: (any RecordingTransport)?
    /// The phone kept the sail: the Saved screen flips to `✓ On your iPhone`.
    public var onSynced: (@MainActor (String) -> Void)?
    /// The phone couldn't make a replay from it (the reason): the Saved screen says so.
    public var onRejected: (@MainActor (String, String) -> Void)?
    /// A transfer that finished without an ack is sent again after this long (the phone may have been killed before
    /// it saved the file).
    public static let resendAfter: TimeInterval = 300

    public init(directory: URL, transport: (any RecordingTransport)? = nil) {
        self.directory = directory
        self.transport = transport
    }

    /// Saved recordings the phone hasn't acked (sent or not), oldest first.
    public func waiting() -> [(url: URL, sail: RecordedSail)] {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == SailRecording.fileExtension }.compactMap { url in
            let base = url.deletingPathExtension()
            guard !fm.fileExists(atPath: base.appendingPathExtension("done").path),
                  let d = try? Data(contentsOf: base.appendingPathExtension("saved")),
                  let sail = try? WatchSync.decoder.decode(RecordedSail.self, from: d) else { return nil }
            return (url, sail)
        }.sorted { $0.sail.start < $1.sail.start }
    }

    /// Queue whatever isn't in flight or recently delivered, and tell the phone how many are waiting.
    public func retry(now: Date = Date()) {
        guard let transport, transport.canSend else { return }
        let items = waiting()
        let flying = transport.inFlight
        for item in items where !flying.contains(item.sail.id) {
            if let t = sentAt(item.sail.id), now.timeIntervalSince(t) < Self.resendAfter { continue }
            transport.send(file: item.url, metadata: WatchSync.metadata(for: item.sail, bytes: size(item.url)))
        }
        publish(items)
    }

    /// A transfer finished. Without an error the file reached the phone: `.sent` holds off a resend while the phone
    /// builds the sail; nothing is deleted until its ack. With an error it stays queued for the next retry.
    public func finished(id: String, error: (any Error)?, now: Date = Date()) {
        if error == nil {
            try? Data(String(now.timeIntervalSince1970).utf8).write(to: marker(id, "sent"), options: .atomic)
        }
        if transport?.canSend == true { publish(waiting()) }
    }

    /// The phone's answer. Either way the sail is finished on the watch: `.done`, and the raw file, `.saved` and
    /// `.sent` go (a rejected recording would only be rejected again).
    public func acked(id: String, _ ack: WatchSync.Ack) {
        guard !id.isEmpty, !id.contains("/") else { return }
        try? Data().write(to: marker(id, "done"), options: .atomic)
        for ext in [SailRecording.fileExtension, "saved", "sent"] { try? FileManager.default.removeItem(at: marker(id, ext)) }
        switch ack {
        case .saved: onSynced?(id)
        case .rejected(let why): onRejected?(id, why)
        }
        if transport?.canSend == true { publish(waiting()) }
    }

    private func marker(_ id: String, _ ext: String) -> URL {
        directory.appendingPathComponent(id).appendingPathExtension(ext)
    }

    private func sentAt(_ id: String) -> Date? {
        (try? String(contentsOf: marker(id, "sent"), encoding: .utf8)).flatMap(Double.init).map(Date.init(timeIntervalSince1970:))
    }

    private func publish(_ items: [(url: URL, sail: RecordedSail)]) {
        let first = items.first.map { WatchSync.Sending(id: $0.sail.id, start: $0.sail.start, tz: $0.sail.tz,
                                                         seconds: $0.sail.seconds, bytes: size($0.url)) }
        transport?.publish(context: WatchSync.context(pending: items.count, sending: first))
    }

    private func size(_ url: URL) -> Int {
        ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0
    }
}

// MARK: - iPhone side

public enum SyncReceiver {
    /// The venue for a watch sail: the nearest saved location within 5 nm of the first fix, else `fallback`.
    public static func venue(for url: URL, locations: [SavedLocation], fallback: String) -> String {
        guard let c = try? SailRecording.Reader.read(url), let f = c.fixes.first else { return fallback }
        return SailImport.nearestVenue(lat: f.lat, lon: f.lon, in: locations)?.name ?? fallback
    }

    public enum Outcome: Equatable, Sendable {
        /// Stored (or already there: a resend).
        case saved(SailSummary)
        /// Read, but no replay can be made from it (`WatchSync.reason(for:)`).
        case rejected(String)
        /// The file couldn't be read.
        case unreadable

        /// What to tell the watch; nil for an unreadable file, so the watch sends it again.
        public var ack: WatchSync.Ack? {
            switch self {
            case .saved: .saved
            case .rejected(let why): .rejected(why)
            case .unreadable: nil
            }
        }

        public var summary: SailSummary? { if case .saved(let s) = self { s } else { nil } }
    }

    /// Builds and stores the recording (the raw file is deleted either way). A file that can't be used is recorded as
    /// a failed sync, with the reason when it was too short; it never throws.
    /// `windFrom` comes from the file's metadata (`WatchSync.route(fileMetadata:)`).
    @discardableResult
    public static func receive(_ url: URL, windFrom: Double?, store: SailStore, locations: [SavedLocation],
                               fallbackVenue: String, now: Date = Date(),
                               thumbnail: @MainActor @Sendable (SailTrack) -> Data? = { SailThumbnail.png($0) }) async -> Outcome {
        let venue = venue(for: url, locations: locations, fallback: fallbackVenue)
        do {
            return .saved(try await store.insert(fromRecording: url, venue: venue, windFrom: windFrom, now: now, thumbnail: thumbnail))
        } catch {
            try? FileManager.default.removeItem(at: url)
            let why = WatchSync.reason(for: error)
            try? await store.recordSyncFailure(at: now, reason: why)
            return why.map(Outcome.rejected) ?? .unreadable
        }
    }
}
