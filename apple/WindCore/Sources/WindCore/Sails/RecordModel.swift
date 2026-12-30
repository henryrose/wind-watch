import Foundation
import Observation

/// The watch's Record page as a state machine (replays-record §3, §4.2; slice 2). Pure and clock-injected, so the
/// hold-to-stop and the auto-pause prompt are tested here; the watch target supplies the engine (HealthKit workout +
/// CoreLocation, or the 7Q2K fixture) and draws `phase`.
///
/// Files, in `directory` (the watch's App Group `recordings/`):
/// - `<id>.ndjson`: the raw recording (`SailRecording.Writer`), appended as fixes arrive.
/// - `<id>.saved`: written on save (the summary as JSON). A `.ndjson` with neither `.saved` nor `.done` beside it and no
///   live session is a crashed recording, offered for recovery on launch. Slice 3's `SyncSender` writes `.done` after the
///   phone acks and deletes the `.ndjson`.
/// - `last.json`: the last saved sail, for the idle page's "Last sail" line.

/// What the engine reports when it can't record.
public enum RecordDenial: Error, Equatable, Sendable {
    case health, location
}

/// Starts and stops the actual recording: a HealthKit Sailing workout with 1 Hz location on the watch, or a fixture.
@MainActor public protocol RecordEngine: AnyObject {
    /// Ask for HealthKit (share workouts, read nothing) and location, begin the workout, then deliver fixes
    /// (`t` = seconds since `start`) until `stop`. Throws `RecordDenial` when either is refused.
    func start(at start: Date, onFix: @escaping @MainActor (SailRecording.Fix) -> Void) async throws
    /// End the workout and save it to Health with the recorded distance (no route). Fixes stop arriving.
    func stop(distanceMeters: Double, end: Date) async
}

/// One saved sail as the watch shows it (idle "Last sail", Saved tiles).
public struct RecordedSail: Codable, Equatable, Sendable {
    public var id: String
    public var start: Date
    public var tz: String
    public var seconds: Double
    public var nm: Double
    public var top: Double
    /// Nil without a wind direction (the turns can't be split); then `turns` shows as `≈ N tacks`.
    public var tacks: Int?
    public var gybes: Int?
    public var turns: Int
    /// The forecast direction at Start (sent with the file so the phone splits tacks from gybes the same way).
    public var windFrom: Double?

    public init(id: String, start: Date, tz: String, seconds: Double, nm: Double, top: Double, tacks: Int?, gybes: Int?, turns: Int, windFrom: Double? = nil) {
        self.id = id; self.start = start; self.tz = tz; self.seconds = seconds
        self.nm = nm; self.top = top; self.tacks = tacks; self.gybes = gybes; self.turns = turns; self.windFrom = windFrom
    }

    public init(id: String, tz: String, stats: RecordingStats) {
        self.init(id: id, start: stats.start, tz: tz, seconds: stats.elapsed, nm: stats.nm, top: stats.top?.kt ?? 0,
                  tacks: stats.tacks, gybes: stats.gybes, turns: stats.turns, windFrom: stats.windFrom)
    }

    public var mins: Int { Int((seconds / 60).rounded()) }
}

@MainActor @Observable
public final class RecordModel {
    public enum Phase: Equatable {
        case idle
        case requesting
        case recording
        /// Under 0.5 kt for 10 min: Keep recording / Stop and save. Recording continues underneath.
        case pausedPrompt
        case saving
        case saved(RecordedSail, sync: SavedSync)
        /// A recording a crash or reboot cut short: Save / Discard.
        case recovered(RecordedSail)
        case denied
    }

    /// The Saved screen's sync line.
    public enum SavedSync: Equatable, Sendable {
        /// On the watch, not yet acked by the phone.
        case waiting
        /// The phone acked it: `✓ On your iPhone`.
        case synced
        /// The phone couldn't make a replay from it (the reason).
        case rejected(String)
    }

    public static let holdDuration: TimeInterval = 1.5
    /// Crashed recordings older than this are discarded on launch (§5 #5).
    public static let recoveryMaxAge: TimeInterval = 7 * 86_400

    public private(set) var phase: Phase = .idle
    public private(set) var stats: RecordingStats?
    public private(set) var last: RecordedSail?
    /// When the current press on Hold to stop began; nil when not pressed.
    public private(set) var holdStarted: Date?

    public let directory: URL
    private let engine: RecordEngine
    private let now: () -> Date
    private let tz: String
    private var writer: SailRecording.Writer?
    private var prompted = false
    private var recoveredURL: URL?

    public init(directory: URL, engine: RecordEngine, tz: String = TimeZone.current.identifier, now: @escaping () -> Date = Date.init) {
        self.directory = directory
        self.engine = engine
        self.tz = tz
        self.now = now
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        last = Self.loadLast(directory)
    }

    // MARK: Start

    /// Start tapped. `windFrom` (the forecast's direction now) lets the live count split tacks from gybes.
    public func start(windFrom: Double?) async {
        guard phase == .idle || phase == .denied else { return }
        phase = .requesting
        let t0 = now()
        let header = SailRecording.Header(start: t0, tz: tz)
        do {
            writer = try SailRecording.Writer(directory: directory, header: header)
        } catch {
            phase = .idle
            return
        }
        stats = RecordingStats(start: t0, windFrom: windFrom)
        prompted = false
        do {
            try await engine.start(at: t0) { [weak self] fix in self?.receive(fix) }
            if phase == .requesting { phase = .recording }
        } catch {
            try? writer?.close()
            if let url = writer?.url { try? FileManager.default.removeItem(at: url) }
            writer = nil
            stats = nil
            phase = .denied
        }
    }

    /// One fix from the engine: written, counted, and the still check.
    public func receive(_ fix: SailRecording.Fix) {
        guard stats != nil, phase == .recording || phase == .pausedPrompt || phase == .requesting else { return }
        if phase == .requesting { phase = .recording }
        try? writer?.append(fix)
        stats?.add(fix)
        guard let s = stats else { return }
        if s.stillSince == nil { prompted = false }
        if phase == .recording, !prompted, s.isStill() {
            prompted = true
            try? writer?.sync()
            phase = .pausedPrompt
        }
    }

    // MARK: Paused?

    public func keepRecording() {
        guard phase == .pausedPrompt else { return }
        stats?.resetStill()
        prompted = false
        phase = .recording
    }

    // MARK: Hold to stop

    public func holdBegan() {
        guard phase == .recording, holdStarted == nil else { return }
        holdStarted = now()
    }

    /// 0…1 of the red fill.
    public func holdProgress(at t: Date? = nil) -> Double {
        guard let h = holdStarted else { return 0 }
        return min(1, max(0, (t ?? now()).timeIntervalSince(h) / Self.holdDuration))
    }

    /// Released: before 1.5 s the press is cancelled and the fill snaps back.
    public func holdEnded() {
        holdStarted = nil
    }

    /// Called when 1.5 s may have passed (the view's timer). Stops only if the press is still held that long.
    @discardableResult
    public func holdCommitIfDue() async -> Bool {
        guard phase == .recording, holdProgress() >= 1 else { return false }
        holdStarted = nil
        await stop()
        return true
    }

    // MARK: Stop

    /// Stop and save: end the workout, close the file, mark it saved.
    public func stop() async {
        guard phase == .recording || phase == .pausedPrompt, var s = stats, let w = writer else { return }
        phase = .saving
        s.finish()
        stats = s
        try? w.close()
        writer = nil
        await engine.stop(distanceMeters: s.distance, end: s.start.addingTimeInterval(s.elapsed))
        let sail = RecordedSail(id: w.header.id, tz: w.header.tz, stats: s)
        markSaved(sail)
        phase = .saved(sail, sync: .waiting)
        onSaved?(sail)
    }

    /// The phone kept the sail (`SyncSender` after the phone's ack).
    public func markSynced(id: String) {
        if case .saved(let s, _) = phase, s.id == id { phase = .saved(s, sync: .synced) }
    }

    /// The phone couldn't make a replay from the sail.
    public func markRejected(id: String, reason: String) {
        if case .saved(let s, _) = phase, s.id == id { phase = .saved(s, sync: .rejected(reason)) }
    }

    /// Called after a save (stop or recovery), so the sender can start the transfer.
    @ObservationIgnored public var onSaved: (@MainActor (RecordedSail) -> Void)?

    /// Done on the Saved screen.
    public func done() {
        stats = nil
        phase = .idle
    }

    // MARK: Recovery

    /// On launch: a recording without `.saved`/`.done` (and no live session) is offered; past 7 days it is discarded.
    public func recover() {
        guard phase == .idle, writer == nil else { return }
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        for url in files where url.pathExtension == SailRecording.fileExtension {
            let base = url.deletingPathExtension()
            if fm.fileExists(atPath: base.appendingPathExtension("saved").path) || fm.fileExists(atPath: base.appendingPathExtension("done").path) { continue }
            guard let c = try? SailRecording.Reader.read(url), !c.fixes.isEmpty else {
                try? fm.removeItem(at: url)
                continue
            }
            if now().timeIntervalSince(c.header.start) > Self.recoveryMaxAge {
                try? fm.removeItem(at: url)
                continue
            }
            var s = RecordingStats(start: c.header.start)
            for f in c.fixes { s.add(f) }
            s.finish()
            recoveredURL = url
            phase = .recovered(RecordedSail(id: c.header.id, tz: c.header.tz, stats: s))
            return
        }
    }

    public func saveRecovered() {
        guard case .recovered(let sail) = phase else { return }
        markSaved(sail)
        recoveredURL = nil
        phase = .saved(sail, sync: .waiting)
        onSaved?(sail)
    }

    public func discardRecovered() {
        guard case .recovered = phase else { return }
        if let url = recoveredURL { try? FileManager.default.removeItem(at: url) }
        recoveredURL = nil
        phase = .idle
    }

    // MARK: Fixtures and files

    /// Screenshots: put the page straight into a state.
    public func setFixture(phase: Phase, stats: RecordingStats? = nil, last: RecordedSail? = nil) {
        self.phase = phase
        self.stats = stats
        if let last { self.last = last }
    }

    private func markSaved(_ sail: RecordedSail) {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        if let d = try? e.encode(sail) {
            try? d.write(to: directory.appendingPathComponent("\(sail.id).saved"), options: .atomic)
            try? d.write(to: directory.appendingPathComponent("last.json"), options: .atomic)
        }
        last = sail
    }

    static func loadLast(_ directory: URL) -> RecordedSail? {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return (try? Data(contentsOf: directory.appendingPathComponent("last.json"))).flatMap { try? d.decode(RecordedSail.self, from: $0) }
    }
}

// MARK: - Words (exact copy, §3)

public enum RecordCopy {
    public static let idleTitle = "Record"
    public static let start = "Start"
    public static let noSailsTitle = "No sails yet"
    public static let noSailsBody = "Start when you leave the dock"
    public static let denied = "Allow Health and Location in Settings to record"
    public static let recording = "Recording"
    public static let holdToStop = "Hold to stop"
    public static let pausedTitle = "Paused?"
    public static let pausedLead = "Under 0.5 kn for 10 minutes."
    public static let pausedBody = "Still sailing, or back at the dock?"
    public static let keepRecording = "Keep recording"
    public static let stopAndSave = "Stop and save"
    public static let saved = "Saved"
    public static let syncing = "Saved on watch · syncing when iPhone is near"
    public static let synced = "On your iPhone"
    /// The phone's answer when there's too little track; the reason follows on the next line.
    public static let rejected = "Too short for a replay"
    public static let done = "Done"
    public static let recoveredTitle = "Recovered sail"
    public static let save = "Save"
    public static let discard = "Discard"

    static func formatter(_ f: String, tz: String) -> DateFormatter {
        let d = DateFormatter()
        d.locale = Locale(identifier: "en_GB")
        d.timeZone = TimeZone(identifier: tz) ?? .current
        d.dateFormat = f
        return d
    }

    /// `Last sail Sat 5 Dec`
    public static func lastSail(_ s: RecordedSail) -> String { "Last sail " + formatter("EEE d MMM", tz: s.tz).string(from: s.start) }
    /// `53 min · 5.0 nm · 8.7 kt`
    public static func lastLine(_ s: RecordedSail) -> String { "\(s.mins) min · \(String(format: "%.1f", s.nm)) nm · \(String(format: "%.1f", s.top)) kt" }
    /// `Sat 5 Dec · 11:04`
    public static func savedDate(_ s: RecordedSail) -> String { formatter("EEE d MMM · HH:mm", tz: s.tz).string(from: s.start) }
    /// `Recovered sail · Sat 5 Dec`
    public static func recovered(_ s: RecordedSail) -> String { recoveredTitle + " · " + formatter("EEE d MMM", tz: s.tz).string(from: s.start) }

    /// `16 tacks · 1 gybe`, or `≈ 20 tacks` without the wind.
    public static func turns(tacks: Int?, gybes: Int?, turns: Int) -> String {
        func n(_ v: Int, _ one: String) -> String { "\(v) \(one)\(v == 1 ? "" : "s")" }
        guard let tacks else { return "≈ " + n(turns, "tack") }
        return n(tacks, "tack") + " · " + n(gybes ?? 0, "gybe")
    }

    /// `4 tacks` live (or `≈ 4 tacks`).
    public static func liveTacks(_ s: RecordingStats) -> String {
        guard let t = s.tacks else { return "≈ \(s.turns) tack\(s.turns == 1 ? "" : "s")" }
        return "\(t) tack\(t == 1 ? "" : "s")"
    }

    /// Elapsed as `11:21`, or `1:02:05` past the hour.
    public static func elapsed(_ seconds: TimeInterval) -> String {
        let s = Int(seconds)
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}

// MARK: - Fixture engine

/// Plays the 7Q2K raw fixes (`SailFixtures.rawFixes7Q2K`) at `speed`× as if they were the watch's GPS.
@MainActor public final class FixtureRecordEngine: RecordEngine {
    public var denial: RecordDenial?
    public let fixes: [SailRecording.Fix]
    public var speed: Double
    private var task: Task<Void, Never>?

    public init(fixes: [SailRecording.Fix] = SailFixtures.rawFixes7Q2K, speed: Double = 60, denial: RecordDenial? = nil) {
        self.fixes = fixes
        self.speed = speed
        self.denial = denial
    }

    public func start(at start: Date, onFix: @escaping @MainActor (SailRecording.Fix) -> Void) async throws {
        if let denial { throw denial }
        let fixes = self.fixes, speed = self.speed
        task = Task { @MainActor in
            var prev = 0.0
            for f in fixes {
                let wait = (f.t - prev) / speed
                prev = f.t
                if wait > 0 { try? await Task.sleep(for: .seconds(wait)) }
                if Task.isCancelled { return }
                onFix(f)
            }
        }
    }

    public func stop(distanceMeters: Double, end: Date) async {
        task?.cancel()
        task = nil
    }
}
