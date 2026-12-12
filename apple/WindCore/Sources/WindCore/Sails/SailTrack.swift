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

    /// A sail bundled with WindCore for previews and tests: `load(fixture: "sail-7Q2K")` is the 5 Dec 2026 track
    /// (a copy of web/sails/7Q2K/sail.json).
    public static func load(fixture name: String) throws -> SailTrack {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "\(name).json"])
        }
        return try decode(try Data(contentsOf: url))
    }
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
