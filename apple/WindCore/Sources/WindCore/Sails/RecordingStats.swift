import Foundation

/// What the watch shows while it records (docs/capabilities/replays-record.md §4.1): distance, top speed, elapsed,
/// turns so far, and how long the boat has been still. Pure and incremental: feed it each fix as it arrives.
///
/// - Distance: haversine over fixes with `hacc ≤ 30 m` only.
/// - Top: the highest median of three consecutive speeds, so one GPS spike never becomes the headline number.
/// - Turns: `SailBuilder.estimateTurns`'s rule (course over the 10 s before vs the 10 s after differs by 60–150°,
///   both legs over 1.5 kt, 16 s apart), evaluated once the 10 s after a fix have arrived: a turn shows about 10 s
///   late, and the count over a whole recording equals `estimateTurns` over the same fixes. With `windFrom` (the
///   forecast's direction at the time) each turn is a tack when the bow crossed the wind, a gybe when the stern did.
/// - Still: since when the speed has been under 0.5 kt (`stillSince`); the auto-pause prompt fires at 600 s.
public struct RecordingStats: Sendable {
    public static let maxAccuracy = 30.0
    public static let stillKt = 0.5
    public static let stillPrompt: TimeInterval = 600

    public let start: Date
    public var windFrom: Double?

    public private(set) var elapsed: TimeInterval = 0
    /// Metres.
    public private(set) var distance: Double = 0
    public private(set) var top: SailTrack.Top?
    public private(set) var speed: Double?
    public private(set) var heading: Double?
    public private(set) var turns = 0
    public private(set) var maneuvers: [SailTrack.Maneuver] = []
    public private(set) var stillSince: Date?
    public private(set) var fixes = 0

    /// Counted only when `windFrom` is known; nil otherwise (show `turns` with ≈).
    public var tacks: Int? { windFrom == nil ? nil : maneuvers.filter { $0.type == .tack }.count }
    public var gybes: Int? { windFrom == nil ? nil : maneuvers.filter { $0.type == .gybe }.count }
    public var nm: Double { distance / 1852 }

    // Turn detection window (estimateTurns' parameters).
    let leg = 10.0, lo = 60.0, hi = 150.0, minKt = 1.5, cool = 16.0
    private var buf: [[Double]] = []        // [lat, lon, kt, heading, t] like SailTrack.pts, trimmed behind the pivot
    private var pivot = 0, a = 0            // indices into buf
    private var lastTurn = -Double.infinity
    private var lastGood: SailRecording.Fix?
    private var recent: [Double] = []       // last three speeds

    public init(start: Date, windFrom: Double? = nil) {
        self.start = start
        self.windFrom = windFrom
    }

    public mutating func add(_ f: SailRecording.Fix) {
        fixes += 1
        elapsed = max(elapsed, f.t)

        // Speed: the watch's, or derived from the last good fix.
        var kt = f.kt
        if f.hacc <= Self.maxAccuracy {
            if let g = lastGood {
                let m = SailMath.distance([g.lat, g.lon], [f.lat, f.lon])
                distance += m
                if kt == nil, f.t > g.t { kt = m / (f.t - g.t) * SailBuilder.knots }
            }
            lastGood = f
        }
        heading = f.heading ?? heading
        if let kt {
            speed = kt
            recent.append(kt)
            if recent.count > 3 { recent.removeFirst() }
            if recent.count == 3 {
                let med = recent.sorted()[1]
                if med > (top?.kt ?? -1) { top = .init(t: SailBuilder.jsRound(f.t), kt: SailBuilder.round(med, 1)) }
            }
            if kt < Self.stillKt { if stillSince == nil { stillSince = start.addingTimeInterval(f.t) } } else { stillSince = nil }
        }

        buf.append([f.lat, f.lon, kt ?? 0, f.heading ?? 0, f.t])
        // Every pivot whose 10 s after-window is now complete.
        while pivot < buf.count - 1, buf[buf.count - 1][4] - buf[pivot][4] > leg {
            evaluate(pivot, b: lastIndex(within: buf[pivot][4] + leg))
            pivot += 1
        }
        trim()
    }

    /// At stop: evaluate the last fixes with the window they have (as `estimateTurns` does at the end of a track).
    public mutating func finish() {
        while pivot < buf.count {
            evaluate(pivot, b: lastIndex(within: buf[pivot][4] + leg))
            pivot += 1
        }
    }

    /// The boat has been under 0.5 kt for `seconds` as of the latest fix.
    public func isStill(for seconds: TimeInterval = stillPrompt) -> Bool {
        guard let s = stillSince else { return false }
        return start.addingTimeInterval(elapsed).timeIntervalSince(s) >= seconds
    }

    /// "Keep recording": the next still period starts counting from scratch.
    public mutating func resetStill() { stillSince = nil }

    // MARK: private

    private func lastIndex(within t: Double) -> Int {
        var b = pivot
        while b + 1 < buf.count && buf[b + 1][4] <= t { b += 1 }
        return b
    }

    private mutating func evaluate(_ i: Int, b: Int) {
        while buf[i][4] - buf[a][4] > leg { a += 1 }
        let ta = buf[i][4] - buf[a][4], tb = buf[b][4] - buf[i][4]
        guard ta >= leg * 0.8, tb >= leg * 0.8 else { return }
        guard SailMath.distance(buf[a], buf[i]) / ta * SailBuilder.knots >= minKt,
              SailMath.distance(buf[i], buf[b]) / tb * SailBuilder.knots >= minKt else { return }
        let before = SailBuilder.bearing(buf[a], buf[i]), after = SailBuilder.bearing(buf[i], buf[b])
        let signed = (after - before + 540).truncatingRemainder(dividingBy: 360) - 180
        let d = abs(signed)
        guard d >= lo, d <= hi, buf[i][4] - lastTurn > cool else { return }
        turns += 1
        lastTurn = buf[i][4]
        if let w = windFrom {
            maneuvers.append(.init(type: Self.kind(from: before, turn: signed, windFrom: w), t: SailBuilder.jsRound(buf[i][4])))
        }
    }

    /// A turn of `turn` degrees (signed, clockwise positive) from `from`: a tack if the bow swept through the wind, a
    /// gybe if the stern did, otherwise other (a bear-away or a round-up that crossed neither).
    static func kind(from: Double, turn: Double, windFrom: Double) -> SailTrack.Maneuver.Kind {
        func crossed(_ x: Double) -> Bool {
            let rel = (x - from + 540).truncatingRemainder(dividingBy: 360) - 180
            return turn > 0 ? (rel > 0 && rel < turn) : (rel < 0 && rel > turn)
        }
        if crossed(windFrom) { return .tack }
        if crossed(windFrom + 180) { return .gybe }
        return .other
    }

    /// Keep only what the pending pivots and the before-window can still reach.
    private mutating func trim() {
        let keepFrom = min(a, pivot)
        guard keepFrom > 256 else { return }
        buf.removeFirst(keepFrom)
        a -= keepFrom
        pivot -= keepFrom
    }
}
