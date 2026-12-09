import CoreGraphics
import Foundation

// Sail Replays (docs/design/sail-replays/HANDOFF.md §1–2): the data and the pure maths behind the
// card. Ports web/lib/sailcard.js, which ports reference/generators/sailcard2.py; web/test/sailcard.test.js
// and Tests/WindCoreTests/SailCardTests.swift pin the same numbers so the three stay in step.
// Per ADR 0001 the phone draws the card and text2sail stores it; nothing here talks to the Worker.

/// One shared sail as text2sail serves it (`GET /api/sails/<id>`; today `web/sails/<id>/sail.json`).
/// `pts` are already trimmed (hide ends): `[lat, lon, kt, headingDeg, t (s from start), nm from start]`.
public struct SailTrack: Codable, Equatable, Sendable {
    public struct Maneuver: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable { case tack, gybe, other }
        public let type: Kind
        public let t: Double
        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            type = (try? c.decode(Kind.self, forKey: .type)) ?? .other
            t = try c.decode(Double.self, forKey: .t)
        }
        public init(type: Kind, t: Double) { self.type = type; self.t = t }
    }
    public struct Stats: Codable, Equatable, Sendable {
        public let dist: Double, top: Double, mins: Int
        public let tacks: Int?, gybes: Int?
    }
    public struct Wind: Codable, Equatable, Sendable {
        public let dir: Double, lo: Int, hi: Int
        public let station: String?
    }
    public struct Top: Codable, Equatable, Sendable { public let t: Double, kt: Double }
    public struct Estimate: Codable, Equatable, Sendable { public let tacks: Int }
    /// Land behind the track (HANDOFF §1 "Shoreline"): NOAA ENC, baked per sail by web/tools/build-shore.mjs,
    /// clipped to the band. `land` rings fill nonzero (chart cells overlap); `coast` lines are coastline,
    /// breakwaters and piers. Points are `[lat, lon]`. Absent outside US chart coverage.
    public struct Shore: Codable, Equatable, Sendable {
        public let src: String?
        public let land: [[[Double]]]?
        public let coast: [[[Double]]]?
        public var isEmpty: Bool { (land ?? []).isEmpty && (coast ?? []).isEmpty }
    }

    public let id: String
    public let user: String?
    public let boat: String?
    public let no: String?
    public let start: Date
    public let dur: Double
    public let tz: String
    public let venue: String
    public let lat0: Double
    public let stats: Stats
    public let est: Estimate?
    public let wind: Wind?
    public let max: Top
    /// nil = the watch recorded no maneuvers (older recordings): no dots, no tacks/gybes tiles.
    public let man: [Maneuver]?
    public let topBefore: Double
    public let pts: [[Double]]
    public let shore: Shore?

    public static func decode(_ data: Data) throws -> SailTrack {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try d.decode(SailTrack.self, from: data)
    }

    public var timeZone: TimeZone { TimeZone(identifier: tz) ?? .current }
}

/// Layout constants of the 1080 card, in export pixels.
public enum SailCardLayout {
    public static let size: Double = 1080, pad: Double = 56
    public static let idY: Double = 118
    public static let trackTop: Double = 230, trackBot: Double = 820
    public static let traceTop: Double = 846, traceBot: Double = 906
    public static let statsY: Double = 950
    /// Replay: 14 s, furniture in by 0.6 s, the sail from 0.6 to 11.6 s, hold to 14 s.
    public static let duration: Double = 14, t0: Double = 0.6, t1: Double = 11.6
    public static let maxKt: Double = 9
    public static let hideRadius: Double = 100
    /// Where land may be drawn: full width, the track band plus 20 px each side (web `SHORE_BAND`).
    public static let shoreBand = CGRect(x: 0, y: trackTop - 20, width: size, height: trackBot - trackTop + 40)
    /// Share of the band's height over which land fades in at the top and out at the bottom.
    public static let shoreFade: Double = 0.14
}

/// The card's map projection (web `fit()`'s `at` / `inv`): equirectangular about `lat0`, card px.
public struct SailProjection: Sendable, Equatable {
    let kx: Double, ky: Double, minx: Double, miny: Double, ox: Double, oy: Double
    public let scale: Double
    /// `[lat, lon]` → card px (unrounded).
    public func at(_ lat: Double, _ lon: Double) -> CGPoint {
        CGPoint(x: ox + (lon * kx - minx) * scale, y: oy + (-lat * ky - miny) * scale)
    }
    /// Card px → `(lat, lon)`.
    public func inv(_ p: CGPoint) -> (lat: Double, lon: Double) {
        (-((p.y - oy) / scale + miny) / ky, ((p.x - ox) / scale + minx) / kx)
    }
}

public enum SailMath {
    /// `#4FA3D8 → #3FC2A0 → #8DD44A → #F2D13D → #F59A2B` over 0…9 kt.
    public static let ramp: [(Double, Double, Double)] = [
        (0x4F, 0xA3, 0xD8), (0x3F, 0xC2, 0xA0), (0x8D, 0xD4, 0x4A), (0xF2, 0xD1, 0x3D), (0xF5, 0x9A, 0x2B),
    ]

    /// Speed colour as 0…255 RGB, linear between stops, rounded like the web (`speedColor`).
    public static func speedRGB(_ kt: Double) -> (Int, Int, Int) {
        let x = Swift.max(0, Swift.min(1, kt / SailCardLayout.maxKt)) * Double(ramp.count - 1)
        let i = Swift.min(ramp.count - 2, Int(x.rounded(.down))), f = x - Double(i)
        let a = ramp[i], b = ramp[i + 1]
        func m(_ p: Double, _ q: Double) -> Int { Int((p + (q - p) * f).rounded(.toNearestOrAwayFromZero)) }
        return (m(a.0, b.0), m(a.1, b.1), m(a.2, b.2))
    }

    public static func speedHex(_ kt: Double) -> String {
        let (r, g, b) = speedRGB(kt)
        return String(format: "#%02x%02x%02x", r, g, b)
    }

    /// Metres between `[lat, lon, …]` fixes, equirectangular.
    public static func distance(_ a: [Double], _ b: [Double]) -> Double {
        let k = 111_320.0
        let dy = (b[0] - a[0]) * k, dx = (b[1] - a[1]) * k * cos(a[0] * .pi / 180)
        return (dx * dx + dy * dy).squareRoot()
    }

    /// Hide ends: the first fix ≥ radius from the start and the last ≥ radius from the finish.
    public static func trimEnds(_ pts: [[Double]], radius: Double = SailCardLayout.hideRadius) -> (Int, Int) {
        guard let first = pts.first, let last = pts.last else { return (0, 0) }
        var i0 = 0
        while i0 < pts.count && distance(first, pts[i0]) < radius { i0 += 1 }
        if i0 >= pts.count { return (0, pts.count - 1) }
        var i1 = pts.count - 1
        while i1 > i0 && distance(last, pts[i1]) < radius { i1 -= 1 }
        return (i0, i1)
    }

    static let points16 = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
    public static func compass16(_ deg: Double) -> String {
        let d = ((deg + 11.25).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        return points16[Int(d / 22.5)]
    }

    /// Project fixes into a box: equirectangular about `lat0`, aspect kept, centred, 0.1 px rounding.
    public static func fit(_ pts: [[Double]], lat0: Double, box: CGRect) -> (xy: [CGPoint], scale: Double, projection: SailProjection) {
        let kx = 111_320 * cos(lat0 * .pi / 180), ky = 111_320.0
        let xs = pts.map { $0[1] * kx }, ys = pts.map { -$0[0] * ky }
        let minx = xs.min() ?? 0, maxx = xs.max() ?? 0, miny = ys.min() ?? 0, maxy = ys.max() ?? 0
        let sc = Swift.min(box.width / Swift.max(1, maxx - minx), box.height / Swift.max(1, maxy - miny))
        let ox = box.minX + (box.width - (maxx - minx) * sc) / 2, oy = box.minY + (box.height - (maxy - miny) * sc) / 2
        func r1(_ v: Double) -> Double { (v * 10).rounded() / 10 }
        let proj = SailProjection(kx: kx, ky: ky, minx: minx, miny: miny, ox: ox, oy: oy, scale: sc)
        return (zip(xs, ys).map { CGPoint(x: r1(ox + ($0 - minx) * sc), y: r1(oy + ($1 - miny) * sc)) }, sc, proj)
    }

    /// Index of the last fix at or before `t` seconds, clamped to the drawn track.
    public static func index(_ pts: [[Double]], at t: Double) -> Int {
        guard let first = pts.first, let last = pts.last else { return 0 }
        if t <= first[4] { return 0 }
        if t >= last[4] { return pts.count - 1 }
        var lo = 0, hi = pts.count - 1
        while hi - lo > 1 { let m = (lo + hi) / 2; if pts[m][4] <= t { lo = m } else { hi = m } }
        return lo
    }
}

/// Everything the card needs that does not change with time.
public struct SailCardModel: Sendable {
    public struct Dot: Sendable { public let index: Int; public let gybe: Bool }
    public let sail: SailTrack
    public let xy: [CGPoint]
    public let scale: Double
    public let projection: SailProjection
    /// Shore projected to card px, rounded to whole px like the web's `Math.round` in `shoreSVG`; empty without a shore.
    public let land: [[CGPoint]]
    public let coast: [[CGPoint]]
    public let dots: [Dot]
    public let topIndex: Int
    /// Cumulative running max of speed (incl. the hidden start), per fix.
    let runningTop: [Double]

    public init(_ sail: SailTrack) {
        self.sail = sail
        let L = SailCardLayout.self
        let box = CGRect(x: L.pad + 20, y: L.trackTop + 20, width: L.size - 2 * L.pad - 40, height: L.trackBot - L.trackTop - 40)
        let fit = SailMath.fit(sail.pts, lat0: sail.lat0, box: box)
        xy = fit.xy; scale = fit.scale; projection = fit.projection
        let proj = fit.projection
        func px(_ ls: [[[Double]]]?) -> [[CGPoint]] {
            (ls ?? []).map { l in l.map { let q = proj.at($0[0], $0[1]); return CGPoint(x: (q.x + 0.5).rounded(.down), y: (q.y + 0.5).rounded(.down)) } }
        }
        land = px(sail.shore?.land); coast = px(sail.shore?.coast)
        dots = (sail.man ?? []).filter { $0.type != .other }
            .map { Dot(index: SailMath.index(sail.pts, at: $0.t), gybe: $0.type == .gybe) }
        topIndex = SailMath.index(sail.pts, at: sail.max.t)
        var top = sail.topBefore, rt: [Double] = []
        for p in sail.pts { top = Swift.max(top, p[2]); rt.append(top) }
        runningTop = rt
    }

    public var hasManeuvers: Bool { sail.man != nil }

    // MARK: words

    func formatter(_ format: String) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = sail.timeZone
        f.dateFormat = format
        f.amSymbol = "am"; f.pmSymbol = "pm"
        return f
    }
    /// `11:04 am`
    public func clock(plus seconds: Double = 0) -> String { formatter("h:mm a").string(from: sail.start.addingTimeInterval(seconds)) }
    /// `Sat 5 Dec 2026 · 11:04 am · Port Townsend Bay`
    public var header: String { "\(formatter("EEE d MMM yyyy").string(from: sail.start)) · \(clock()) · \(sail.venue)" }
    /// `wind ESE 14–23 kt`, nil without a station within 10 km.
    public var windLine: String? { sail.wind.map { "wind \(SailMath.compass16($0.dir)) \($0.lo)–\($0.hi) kt" } }
    /// `0–9 kt · 11:04 → 11:57`
    public var traceRange: String {
        let f = formatter("h:mm")
        return "0–9 kt · \(f.string(from: sail.start)) → \(f.string(from: sail.start.addingTimeInterval(sail.dur)))"
    }

    public struct Tile: Sendable, Equatable { public let id, label, unit: String }
    public var tiles: [Tile] {
        var t = [Tile(id: "dist", label: "DISTANCE", unit: "nm"), Tile(id: "top", label: "TOP SPEED", unit: "kt"), Tile(id: "time", label: "TIME", unit: "min")]
        if hasManeuvers { t += [Tile(id: "tacks", label: "TACKS", unit: ""), Tile(id: "gybes", label: "GYBES", unit: "")] }
        return t
    }

    // MARK: time

    /// x on the speed trace for fix i.
    public func traceX(_ i: Int) -> Double {
        let L = SailCardLayout.self, p = sail.pts
        let t0 = p.first?[4] ?? 0, t1 = p.last?[4] ?? 1
        return L.pad + (p[i][4] - t0) / Swift.max(1, t1 - t0) * (L.size - 2 * L.pad)
    }
    public func traceY(_ kt: Double) -> Double {
        let L = SailCardLayout.self
        return L.traceBot - Swift.max(0, Swift.min(1, kt / L.maxKt)) * (L.traceBot - L.traceTop)
    }

    /// The replay at `a` seconds (0…14). `frame(at: 14)` is the still.
    public func frame(at a: Double) -> SailFrame {
        let L = SailCardLayout.self, p = sail.pts, n = p.count - 1
        let a = Swift.max(0, Swift.min(L.duration, a))
        let f = Swift.max(0, Swift.min(1, (a - L.t0) / (L.t1 - L.t0)))
        let t0 = p[0][4], t1 = p[n][4]
        let idx = f >= 1 ? n : SailMath.index(p, at: t0 + f * (t1 - t0))
        let shown = dots.map { $0.index <= idx && f > 0 }
        let tacks = zip(dots, shown).filter { $1 && !$0.gybe }.count
        let gybes = zip(dots, shown).filter { $1 && $0.gybe }.count
        let playing = f > 0 && f < 1
        let cur = p[idx]
        let values: [String: String]
        if f >= 1 {
            values = ["dist": fmt1(sail.stats.dist), "top": fmt1(sail.stats.top), "time": "\(sail.stats.mins)",
                      "tacks": "\(sail.stats.tacks ?? 0)", "gybes": "\(sail.stats.gybes ?? 0)"]
        } else if f <= 0 {
            values = ["dist": "0.0", "top": "0.0", "time": "0", "tacks": "0", "gybes": "0"]
        } else {
            values = ["dist": fmt1(cur[5]), "top": fmt1(runningTop[idx]), "time": "\(Int((cur[4] / 60).rounded(.toNearestOrAwayFromZero)))",
                      "tacks": "\(tacks)", "gybes": "\(gybes)"]
        }
        return SailFrame(
            drawn: f <= 0 ? 0 : idx, furniture: Swift.min(1, a / 0.5),
            live: playing ? "\(clock(plus: cur[4])) · \(fmt1(cur[2])) kt" : nil,
            boat: playing ? idx : nil, heading: cur[3], playhead: playing ? traceX(idx) : nil,
            showTop: f > 0 && idx >= topIndex, dotsShown: shown, values: values)
    }
}

/// One frame of the replay (see `SailCardModel.frame(at:)`).
public struct SailFrame: Equatable, Sendable {
    /// Segments 0..<drawn are visible.
    public let drawn: Int
    public let furniture: Double
    public let live: String?
    public let boat: Int?
    public let heading: Double
    public let playhead: Double?
    public let showTop: Bool
    public let dotsShown: [Bool]
    public let values: [String: String]
}

/// One decimal, half away from zero, like JavaScript's toFixed(1) on these values.
func fmt1(_ v: Double) -> String { String(format: "%.1f", (v * 10).rounded(.toNearestOrAwayFromZero) / 10) }
