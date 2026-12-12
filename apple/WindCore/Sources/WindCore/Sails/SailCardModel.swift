import CoreGraphics
import Foundation

// The pure model behind the Sail card (docs/design/sail-replays/HANDOFF.md §1–2; dossier
// docs/capabilities/replays-swift.md §4.1). `SailCardModel` holds everything that does not change with
// time; `frame(at:)` ports web/lib/sailcard.js `frameAt`. `SailCard` (Canvas) only draws a `SailFrame`;
// `SailReplayExporter` renders the same view. No Date(), no randomness: two inits give equal models.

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

/// Everything the card needs that does not change with time.
public struct SailCardModel: Sendable, Equatable {
    public struct Dot: Sendable, Equatable { public let index: Int; public let gybe: Bool }
    public let sail: SailTrack
    public let xy: [CGPoint]
    public let scale: Double
    public let projection: SailProjection
    /// Shore projected to card px, rounded to whole px like the web's `Math.round` in `shoreSVG`; empty without a shore.
    public let land: [[CGPoint]]
    public let coast: [[CGPoint]]
    public let dots: [Dot]
    /// Mean speed of segment i (fix i → i + 1), which picks its ramp colour on the track and the trace.
    public let segmentKt: [Double]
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
        segmentKt = zip(sail.pts, sail.pts.dropFirst()).map { ($0[2] + $1[2]) / 2 }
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
