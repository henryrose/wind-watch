import Foundation

// Sail Replays: raw fixes → the published `SailTrack` (docs/capabilities/replays-swift.md §4.1, slice 3).
// Port of web/tools/build-sails.mjs: `fromSailJS` (a watch recording: speed, heading and maneuvers come with
// the fixes) and `fromGPX` (positions and time only: settle each file, cut to the time on the water, derive
// speed and course over ±3 s, thin to 2 s), then `publish` (hide ends, rounding, stats, ≈ tacks). Pinned
// against the web's own output by SailBuilderTests (sail-7Q2K-raw.json, sail-7Q2K.gpx, sail-7Q2K-gpx.json).
//
// Security (replays-swift §5 #2): hide-ends is applied inside `build` and is not optional, and the result never
// carries the untrimmed fixes. A track that never got 100 m from where it started is refused rather than drawn
// whole (the web draws it whole; a card of the dock is a card of where someone keeps their boat).

public enum SailBuilder {
    /// One raw fix. `t` is seconds since 1970. `kt` and `heading` are nil when the source has positions only (GPX).
    public struct Fix: Equatable, Sendable {
        public var t: TimeInterval, lat: Double, lon: Double
        public var kt: Double?, heading: Double?
        public init(t: TimeInterval, lat: Double, lon: Double, kt: Double? = nil, heading: Double? = nil) {
            self.t = t; self.lat = lat; self.lon = lon; self.kt = kt; self.heading = heading
        }
    }

    /// Who and where: the parts of a sail the fixes don't say.
    public struct Meta: Equatable, Sendable {
        public var id: String, user: String?, boat: String?, no: String?, tz: String, venue: String
        public init(id: String, user: String? = nil, boat: String? = nil, no: String? = nil, tz: String, venue: String) {
            self.id = id; self.user = user; self.boat = boat; self.no = no; self.tz = tz; self.venue = venue
        }
    }

    /// A watch recording: the fixes plus what the watch measured itself. nil summary fields are computed from the fixes.
    public struct Recording: Sendable {
        public var start: Date
        public var fixes: [Fix]
        public var man: [SailTrack.Maneuver]?
        public var dur: Double?
        public var max: SailTrack.Top?
        /// The watch's own distance (nm); it integrates more often than the stored fixes, so it wins when present.
        public var dist: Double?
        public var wind: SailTrack.Wind?
        public init(start: Date, fixes: [Fix], man: [SailTrack.Maneuver]?, dur: Double? = nil, max: SailTrack.Top? = nil,
                    dist: Double? = nil, wind: SailTrack.Wind? = nil) {
            self.start = start; self.fixes = fixes; self.man = man; self.dur = dur; self.max = max; self.dist = dist; self.wind = wind
        }
    }

    public enum BuildError: Error, Equatable {
        case tooFewFixes
        /// No stretch where the next 2 min average 2–15 kt: nothing that looks like sailing.
        case noTimeOnTheWater
        /// The track never got `hideRadius` m from its start: drawing it would only show the dock.
        case neverLeftTheDock
    }

    /// The server's upload cap (replays-share §4.2).
    public static let maxPoints = 20_000
    static let knots = 1.94384

    // MARK: Entry points

    /// A watch recording (web `fromSailJS` + `publish`). Start and stop are deliberate, so no session window.
    public static func build(recording r: Recording, meta: Meta) throws -> SailTrack {
        let fixes = r.fixes.sorted { $0.t < $1.t }
        guard fixes.count >= 2 else { throw BuildError.tooFewFixes }
        let t0 = r.start.timeIntervalSince1970
        let derived = fixes.contains { $0.kt == nil || $0.heading == nil } ? derive(fixes) : []
        var pts: [[Double]] = []
        pts.reserveCapacity(fixes.count)
        var nm = 0.0
        for (i, f) in fixes.enumerated() {
            if i > 0 { nm += SailMath.distance([fixes[i - 1].lat, fixes[i - 1].lon], [f.lat, f.lon]) / 1852 }
            pts.append([f.lat, f.lon, f.kt ?? derived[i].kt, f.heading ?? derived[i].heading, f.t - t0, nm])
        }
        let top = r.max ?? {
            let i = pts.indices.max { pts[$0][2] < pts[$1][2] }!
            return SailTrack.Top(t: jsRound(pts[i][4]), kt: round(pts[i][2], 1))
        }()
        let full = Full(start: r.start, dur: r.dur ?? jsRound(pts.last![4]), pts: thinned(pts), man: r.man, max: top, dist: r.dist ?? nm, wind: r.wind)
        return try publish(meta, full)
    }

    /// One or more GPX files of the same outing (web `fromGPX` + `publish`): each file's first 10 s dropped, then one
    /// session window over them all. `window` overrides the detected time on the water.
    public static func build(gpx files: [[Fix]], meta: Meta, window: ClosedRange<Date>? = nil) throws -> SailTrack {
        var raw = files.flatMap(settle).sorted { $0.t < $1.t }
        guard raw.count >= 2 else { throw BuildError.tooFewFixes }
        let (from, to): (Double, Double)
        if let window { (from, to) = (window.lowerBound.timeIntervalSince1970, window.upperBound.timeIntervalSince1970) }
        else { (from, to) = try sessionWindow(raw) }
        raw = raw.filter { $0.t >= from && $0.t <= to }
        guard raw.count >= 2 else { throw BuildError.noTimeOnTheWater }
        let dv = derive(raw)
        let t0 = raw[0].t
        var pts: [[Double]] = []
        var nm = 0.0, last = -Double.infinity
        for i in raw.indices {
            if i > 0 { nm += dist(raw[i - 1], raw[i]) / 1852 }
            if raw[i].t - last >= 2 || i == raw.count - 1 {
                pts.append([raw[i].lat, raw[i].lon, dv[i].kt, dv[i].heading, raw[i].t - t0, nm])
                last = raw[i].t
            }
        }
        // Top speed held over three fixes: a single jumpy derived fix must not become the headline number.
        func held(_ i: Int) -> Double { Swift.min(pts[i][2], pts[Swift.max(0, i - 1)][2], pts[Swift.min(pts.count - 1, i + 1)][2]) }
        var im = 0
        for i in pts.indices where held(i) > held(im) { im = i }
        let full = Full(start: Date(timeIntervalSince1970: t0), dur: jsRound(raw.last!.t - t0), pts: thinned(pts), man: nil,
                        max: SailTrack.Top(t: jsRound(pts[im][4]), kt: round(held(im), 1)), dist: nm, wind: nil)
        return try publish(meta, full)
    }

    // MARK: Publish (hide ends, rounding, stats)

    struct Full {
        var start: Date, dur: Double, pts: [[Double]], man: [SailTrack.Maneuver]?, max: SailTrack.Top, dist: Double, wind: SailTrack.Wind?
    }

    static func publish(_ meta: Meta, _ full: Full) throws -> SailTrack {
        let all = full.pts
        let first = all[0]
        guard let i0 = all.firstIndex(where: { SailMath.distance(first, $0) >= SailCardLayout.hideRadius }) else { throw BuildError.neverLeftTheDock }
        let (_, i1) = SailMath.trimEnds(all)
        let pts = all[i0...i1].map { p in
            [round(p[0], 5), round(p[1], 5), round(p[2], 1), jsRound(p[3]).truncatingRemainder(dividingBy: 360), jsRound(p[4]), round(p[5], 3)]
        }
        let topBefore = i0 > 0 ? round(all[..<i0].map { $0[2] }.max()!, 1) : 0
        let lat0 = round(all.reduce(0) { $0 + $1[0] } / Double(all.count), 5)
        func count(_ k: SailTrack.Maneuver.Kind) -> Int? { full.man.map { $0.filter { $0.type == k }.count } }
        return SailTrack(
            id: meta.id, user: meta.user, boat: meta.boat, no: meta.no,
            start: full.start, dur: full.dur, tz: meta.tz, venue: meta.venue, lat0: lat0,
            stats: .init(dist: round(full.dist, 2), top: full.max.kt, mins: Int(jsRound(full.dur / 60)), tacks: count(.tack), gybes: count(.gybe)),
            est: full.man == nil ? .init(tacks: estimateTurns(all)) : nil,
            wind: full.wind, max: full.max, man: full.man, topBefore: topBefore, pts: pts, shore: nil)
    }

    // MARK: The web's helpers, ported

    /// Drop each file's first 10 s: the first fixes jump while the GPS settles.
    static func settle(_ fixes: [Fix]) -> [Fix] {
        guard let t0 = fixes.first?.t else { return [] }
        return fixes.filter { $0.t - t0 >= 10 }
    }

    static func dist(_ a: Fix, _ b: Fix) -> Double { SailMath.distance([a.lat, a.lon], [b.lat, b.lon]) }

    static func bearing(_ a: [Double], _ b: [Double]) -> Double {
        let dy = b[0] - a[0], dx = (b[1] - a[1]) * cos(a[0] * .pi / 180)
        return (atan2(dx, dy) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Speed (kt) and course (°) at each fix, over the fixes within ±`half` s.
    static func derive(_ raw: [Fix], half: Double = 3) -> [(kt: Double, heading: Double)] {
        var res: [(kt: Double, heading: Double)] = []
        res.reserveCapacity(raw.count)
        var a = 0, b = 0
        for i in raw.indices {
            while raw[i].t - raw[a].t > half { a += 1 }
            while b + 1 < raw.count && raw[b + 1].t - raw[i].t <= half { b += 1 }
            let dt = raw[b].t - raw[a].t
            if dt > 0 { res.append((dist(raw[a], raw[b]) / dt * knots, bearing([raw[a].lat, raw[a].lon], [raw[b].lat, raw[b].lon]))) }
            else { res.append((0, i > 0 ? res[i - 1].heading : 0)) }
        }
        return res
    }

    /// On the water: from the first fix whose next 2 min average 2–15 kt to the last fix whose previous 2 min do.
    /// A recording that ends with 4 s above 12 kt after the first minute is cut there (the drive home).
    static func sessionWindow(_ input: [Fix], lo: Double = 2, hi: Double = 15, span: Double = 120) throws -> (Double, Double) {
        var raw = input
        let dv = derive(raw)
        var run = -1
        for i in raw.indices {
            if dv[i].kt > 12 { if run < 0 { run = i } } else { run = -1 }
            if run >= 0 && raw[i].t - raw[run].t >= 4 && raw[run].t - raw[0].t > 60 { raw = Array(raw[..<run]); break }
        }
        func avg(_ i: Int, _ dir: Int) -> Double {
            var j = i, d = 0.0
            while j + dir >= 0 && j + dir < raw.count && abs(raw[j + dir].t - raw[i].t) <= span { d += dist(raw[j], raw[j + dir]); j += dir }
            let dt = abs(raw[j].t - raw[i].t)
            return dt >= span * 0.75 ? d / dt * knots : 0
        }
        func sailing(_ v: Double) -> Bool { v >= lo && v <= hi }
        var s = 0
        while s < raw.count && !sailing(avg(s, 1)) { s += 1 }
        guard s < raw.count else { throw BuildError.noTimeOnTheWater }
        var e = raw.count - 1
        while e > s && !sailing(avg(e, -1)) { e -= 1 }
        return (raw[s].t, raw[e].t)
    }

    /// Rough maneuver count for tracks without maneuvers (≈ on the card): course over the 10 s before a fix vs the
    /// 10 s after differs by 60–150°, both legs faster than 1.5 kt, 16 s cooldown. Works in seconds, on `pts`.
    static func estimateTurns(_ pts: [[Double]], leg: Double = 10, lo: Double = 60, hi: Double = 150, minKt: Double = 1.5, cool: Double = 16) -> Int {
        var n = 0, last = -Double.infinity, a = 0, b = 0
        for i in pts.indices {
            while pts[i][4] - pts[a][4] > leg { a += 1 }
            while b + 1 < pts.count && pts[b + 1][4] - pts[i][4] <= leg { b += 1 }
            let ta = pts[i][4] - pts[a][4], tb = pts[b][4] - pts[i][4]
            if ta < leg * 0.8 || tb < leg * 0.8 { continue }
            if SailMath.distance(pts[a], pts[i]) / ta * knots < minKt || SailMath.distance(pts[i], pts[b]) / tb * knots < minKt { continue }
            let d = abs((bearing(pts[i], pts[b]) - bearing(pts[a], pts[i]) + 540).truncatingRemainder(dividingBy: 360) - 180)
            if d >= lo && d <= hi && pts[i][4] - last > cool { n += 1; last = pts[i][4] }
        }
        return n
    }

    /// Even thinning to the upload cap, keeping the last fix.
    static func thinned(_ pts: [[Double]]) -> [[Double]] {
        guard pts.count > maxPoints else { return pts }
        let step = Double(pts.count - 1) / Double(maxPoints - 1)
        return (0..<maxPoints).map { pts[Int((Double($0) * step).rounded())] }
    }

    /// JavaScript `Math.round` (half up), and the web's `r(v, k)`.
    static func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }
    static func round(_ v: Double, _ k: Int) -> Double {
        let p = pow(10, Double(k))
        return jsRound(v * p) / p
    }
}
