import Foundation
import Testing
@testable import WindCore

/// Sail Replays card maths. The same numbers as web/test/sailcard.test.js, which were checked against
/// docs/design/sail-replays/reference/sail-replay-1080.mp4 (frames at 0.7 s and 6 s).
/// `sail-7Q2K.json` is a copy of web/sails/7Q2K/sail.json (the 5 Dec 2026 track, ends hidden).
struct SailCardTests {
    static func track() throws -> SailTrack { try SailTrack.load(fixture: "sail-7Q2K") }

    /// WindCore bundles a copy for previews (`SailTrack.load(fixture:)`); it must stay the test fixture.
    @Test func fixtureCopiesMatch() throws {
        let url = try #require(Bundle.module.url(forResource: "sail-7Q2K", withExtension: "json"))
        #expect(try SailTrack.decode(try Data(contentsOf: url)) == (try Self.track()))
    }

    @Test func modelIsDeterministic() throws {
        let t = try Self.track()
        let a = SailCardModel(t), b = SailCardModel(t)
        #expect(a == b)
        #expect(a.xy == b.xy && a.segmentKt == b.segmentKt)
        #expect(a.segmentKt.count == t.pts.count - 1)
        for s in stride(from: 0.0, through: SailCardLayout.duration, by: 0.5) { #expect(a.frame(at: s) == b.frame(at: s)) }
    }

    /// The still (the default `time`, 14 s) is the whole track with every dot and no boat, playhead or live line.
    @Test func stillHasNoBoat() throws {
        let m = SailCardModel(try Self.track())
        let still = m.frame(at: SailCard(model: m).time)
        #expect(still.boat == nil && still.playhead == nil && still.live == nil)
        #expect(still.drawn == m.sail.pts.count - 1 && still.furniture == 1 && still.showTop)
        #expect(still.dotsShown.allSatisfy { $0 })
    }

    @Test func ramp() {
        #expect(SailMath.speedHex(0) == "#4fa3d8")
        #expect(SailMath.speedHex(9) == "#f59a2b")
        #expect(SailMath.speedHex(14) == "#f59a2b")
        #expect(SailMath.speedHex(4.5) == "#8dd44a")
        #expect(SailMath.speedHex(1.125) == "#47b3bc")
    }

    @Test func compass() {
        #expect(SailMath.compass16(110) == "ESE")
        #expect(SailMath.compass16(359) == "N")
        #expect(SailMath.compass16(225) == "SW")
    }

    @Test func trimEnds() {
        let pts = (0..<50).map { [48 + Double($0) * 0.0002, -122, 4, 0, Double($0) * 2, 0] }
        let (i0, i1) = SailMath.trimEnds(pts)
        #expect(SailMath.distance(pts[0], pts[i0]) >= 100)
        #expect(SailMath.distance(pts[0], pts[i0 - 1]) < 100)
        #expect(SailMath.distance(pts[49], pts[i1]) >= 100)
        #expect(SailMath.distance(pts[49], pts[i1 + 1]) < 100)
    }

    @Test func words() throws {
        let m = SailCardModel(try Self.track())
        #expect(m.header == "Sat 5 Dec 2026 · 11:04 am · Port Townsend Bay")
        #expect(m.windLine == "wind ESE 14–23 kt")
        #expect(m.traceRange == "0–9 kt · 11:04 → 11:57")
        #expect(m.tiles.map(\.id) == ["dist", "top", "time", "tacks", "gybes"])
        #expect(m.dots.count == 17)
        #expect(m.dots.filter(\.gybe).count == 1)
    }

    @Test func replayMatchesReference() throws {
        let m = SailCardModel(try Self.track())
        let a = m.frame(at: 0.3)
        #expect(a.drawn == 0 && a.live == nil && a.values["dist"] == "0.0")
        let b = m.frame(at: 0.7)
        #expect(b.live == "11:06 am · 1.5 kt")
        #expect(b.values == ["dist": "0.1", "top": "4.6", "time": "2", "tacks": "1", "gybes": "0"])
        let c = m.frame(at: 6)
        #expect(c.live == "11:30 am · 5.6 kt")
        #expect(c.values == ["dist": "2.6", "top": "8.7", "time": "26", "tacks": "8", "gybes": "0"])
        let end = m.frame(at: SailCardLayout.t1)
        #expect(end.boat == nil && end.playhead == nil)
        #expect(end.drawn == m.sail.pts.count - 1)
        #expect(end.values == ["dist": "5.0", "top": "8.7", "time": "53", "tacks": "16", "gybes": "1"])
        #expect(m.frame(at: SailCardLayout.duration) == end)
    }

    @Test func countersStepWithDots() throws {
        let m = SailCardModel(try Self.track())
        var a = SailCardLayout.t0
        while a < SailCardLayout.t1 {
            let f = m.frame(at: a)
            let on = f.dotsShown.filter { $0 }.count
            #expect((Int(f.values["tacks"]!)! + Int(f.values["gybes"]!)!) == on)
            a += 1.0 / 30
        }
    }

    @Test func geometryFitsTheBand() throws {
        let m = SailCardModel(try Self.track())
        let xs = m.xy.map(\.x), ys = m.xy.map(\.y)
        #expect(xs.min()! >= SailCardLayout.pad + 20 - 0.1 && xs.max()! <= SailCardLayout.size - SailCardLayout.pad - 20 + 0.1)
        #expect(ys.min()! >= SailCardLayout.trackTop + 20 - 0.1 && ys.max()! <= SailCardLayout.trackBot - 20 + 0.1)
    }

    /// Same numbers as web `fit()`'s `at`/`inv` and `shoreBounds`: the baked shore lands in the band.
    @Test func shoreDecodesAndProjectsIntoTheBand() throws {
        let t = try Self.track()
        let shore = try #require(t.shore)
        #expect(shore.src == "NOAA ENC")
        #expect(shore.land?.count == 3 && shore.coast?.count == 46)
        let m = SailCardModel(t)
        #expect(m.land.count == 3 && m.coast.count == 46)
        let band = SailCardLayout.shoreBand
        // Baked clipped to the band plus a margin (tools/build-shore.mjs), so every point projects into or just
        // beyond it; the draw clips to the band. 7Q2K's bake reaches x −15, y 189 (band 0…1080 × 210…840).
        let pts = Array((m.land + m.coast).joined())
        #expect(pts.count == 79 + t.shore!.coast!.map(\.count).reduce(0, +))
        for q in pts {
            #expect(q.x >= band.minX - 24 && q.x <= band.maxX + 24 && q.y >= band.minY - 24 && q.y <= band.maxY + 24)
        }
        #expect(pts.filter { band.insetBy(dx: -1, dy: -1).contains($0) }.count * 10 >= pts.count * 9)
        // at and inv invert each other, and at agrees with the track's own projection.
        let p = m.projection
        let ll = p.inv(CGPoint(x: 123, y: 456)), back = p.at(ll.lat, ll.lon)
        #expect(abs(back.x - 123) < 1e-6 && abs(back.y - 456) < 1e-6)
        let f = t.pts[0], q = p.at(f[0], f[1])
        #expect(abs(q.x - m.xy[0].x) <= 0.05 && abs(q.y - m.xy[0].y) <= 0.05)
    }

    @Test func noShoreIsFine() throws {
        let url = try #require(Bundle.module.url(forResource: "sail-7Q2K", withExtension: "json"))
        var obj = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        obj["shore"] = nil
        let m = SailCardModel(try SailTrack.decode(try JSONSerialization.data(withJSONObject: obj)))
        #expect(m.sail.shore == nil && m.land.isEmpty && m.coast.isEmpty)
    }
}

#if os(macOS)
import AppKit
import SwiftUI

/// Opt-in: `WW_SAIL_SNAPSHOT=1 swift test --filter SailCardSnapshot` writes the still (1080²) to
/// docs/screenshots/replays-swift/still-1080.png, for comparing with
/// docs/design/sail-replays/reference/renders/Sail-Card.png. `WW_SAIL_SNAPSHOT=/some/dir` writes `<id>.png` there.
@MainActor
struct SailCardSnapshot {
    @Test(.enabled(if: ProcessInfo.processInfo.environment["WW_SAIL_SNAPSHOT"] != nil))
    func writeStill() throws {
        let env = ProcessInfo.processInfo.environment["WW_SAIL_SNAPSHOT"]!
        let t = try SailCardTests.track()
        let r = ImageRenderer(content: SailCard(model: SailCardModel(t)).frame(width: 1080, height: 1080))
        r.scale = 1
        let cg = try #require(r.cgImage)
        let png = SailPNG.strippingMetadata(try #require(NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])))
        let out: URL
        if env == "1" {
            let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../").standardized
            let dir = repo.appendingPathComponent("docs/screenshots/replays-swift")
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            out = dir.appendingPathComponent("still-1080.png")
        } else {
            out = URL(fileURLWithPath: env).appendingPathComponent("\(t.id).png")
        }
        try png.write(to: out)
    }
}
#endif
