import Foundation
import Testing
@testable import WindCore

/// SailBuilder + GPXParser against the web's own build (replays-swift §4.2 / §6 slice 3). The fixtures come from
/// `node web/tools/export-frames.mjs`: the raw fixes 7Q2K was built from, the same fixes as GPX, and what
/// build-sails.mjs publishes from that GPX.
@Suite struct SailBuilderTests {
    struct Raw: Decodable {
        let start: Date, dur: Double, pts: [[Double]], man: [SailTrack.Maneuver], max: SailTrack.Top, dist: Double, wind: SailTrack.Wind
    }

    static func resource(_ name: String, _ ext: String) throws -> Data {
        try Data(contentsOf: try #require(Bundle.module.url(forResource: name, withExtension: ext)))
    }
    static func raw() throws -> Raw {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try d.decode(Raw.self, from: resource("sail-7Q2K-raw", "json"))
    }
    static let meta = SailBuilder.Meta(id: "7Q2K", user: "henry", boat: "ILCA 7", no: "212946", tz: "America/Los_Angeles", venue: "Port Townsend Bay")

    static func recording(_ r: Raw) -> SailBuilder.Recording {
        let t0 = r.start.timeIntervalSince1970
        return .init(start: r.start, fixes: r.pts.map { .init(t: t0 + $0[4], lat: $0[0], lon: $0[1], kt: $0[2], heading: $0[3]) },
                     man: r.man, dur: r.dur, max: r.max, dist: r.dist, wind: r.wind)
    }
    static func gpxFixes() throws -> [SailBuilder.Fix] { try GPXParser.parse(resource("sail-7Q2K", "gpx")) }

    @Test func builderReproducesFixtureStats() throws {
        let built = try SailBuilder.build(recording: Self.recording(Self.raw()), meta: Self.meta)
        let web = try SailTrack.load(fixture: "sail-7Q2K")
        #expect(abs(built.stats.dist - web.stats.dist) <= 0.01)
        #expect(built.stats == web.stats)
        #expect(built.man?.count == web.man?.count)
        #expect(built.est == nil)
        #expect(built.start == web.start)
        #expect(built.dur == web.dur)
        #expect(built.max == web.max)
        #expect(built.topBefore == web.topBefore)
        #expect(built.lat0 == web.lat0)
        #expect(built.wind == web.wind)
        #expect(built.pts == web.pts)
        #expect(built.id == "7Q2K" && built.boat == "ILCA 7" && built.no == "212946" && built.venue == "Port Townsend Bay")
    }

    @Test func gpxEndToEnd() throws {
        let fixes = try Self.gpxFixes()
        let raw = try Self.raw()
        #expect(fixes.count == raw.pts.count)
        #expect(fixes.allSatisfy { $0.kt == nil && $0.heading == nil })
        let built = try SailBuilder.build(gpx: [fixes], meta: Self.meta)
        let web = try SailTrack.decode(Self.resource("sail-7Q2K-gpx", "json"))
        #expect(built.stats == web.stats)
        #expect(built.est == web.est)
        #expect(built.man == nil)
        #expect(built.start == web.start)
        #expect(built.dur == web.dur)
        #expect(built.max == web.max)
        #expect(built.topBefore == web.topBefore)
        #expect(built.lat0 == web.lat0)
        #expect(built.pts.count == web.pts.count)
        #expect(built.pts == web.pts)
    }

    @Test func gpxRejectsEntityExpansion() throws {
        // Billion laughs, padded to 1 MB: must fail before any expansion, and fast.
        var xml = "<?xml version=\"1.0\"?>\n<!DOCTYPE gpx [\n <!ENTITY a \"lol\">\n"
        for i in 1...9 { xml += " <!ENTITY \(Character(UnicodeScalar(97 + i)!)) \"\(String(repeating: "&\(Character(UnicodeScalar(96 + i)!));", count: 10))\">\n" }
        xml += "]>\n<gpx><trk><trkseg><trkpt lat=\"48.1\" lon=\"-122.7\"><time>2026-12-05T19:04:09Z</time><name>&j;</name></trkpt></trkseg></trk></gpx>\n"
        xml += "<!--" + String(repeating: "x", count: 1_048_576 - xml.utf8.count - 8) + "-->\n"
        #expect(xml.utf8.count == 1_048_576)
        let started = Date()
        #expect(throws: GPXParser.ParseError.doctypeNotAllowed) { try GPXParser.parse(Data(xml.utf8)) }
        #expect(Date().timeIntervalSince(started) < 1)
        // An external entity is refused the same way, whatever its case.
        let external = #"<?xml version="1.0"?><!doctype gpx SYSTEM "file:///etc/passwd"><gpx/>"#
        #expect(throws: GPXParser.ParseError.doctypeNotAllowed) { try GPXParser.parse(Data(external.utf8)) }
    }

    @Test func gpxLimitsAndShapes() throws {
        #expect(throws: GPXParser.ParseError.tooLarge) { try GPXParser.parse(Data(count: GPXParser.maxBytes + 1)) }
        #expect(throws: GPXParser.ParseError.noTrackPoints) { try GPXParser.parse(Data("<gpx><trk><trkseg/></trk></gpx>".utf8)) }
        #expect(throws: (any Error).self) { try GPXParser.parse(Data("<gpx><trk>".utf8)) }
        // Namespaced tags, fractional seconds, several segments, points without a time skipped, metadata time ignored.
        let xml = """
        <?xml version="1.0"?><g:gpx xmlns:g="http://www.topografix.com/GPX/1/1"><g:metadata><g:time>2020-01-01T00:00:00Z</g:time></g:metadata>
        <g:trk><g:trkseg><g:trkpt lat="48.1" lon="-122.7"><g:ele>1</g:ele><g:time>2026-12-05T19:04:09.500Z</g:time></g:trkpt>
        <g:trkpt lat="48.2" lon="-122.8"></g:trkpt></g:trkseg>
        <g:trkseg><g:trkpt lat="91" lon="0"><g:time>2026-12-05T19:04:10Z</g:time></g:trkpt><g:trkpt lat="48.3" lon="-122.9"><g:time>2026-12-05T19:04:11Z</g:time></g:trkpt></g:trkseg></g:trk></g:gpx>
        """
        let fixes = try GPXParser.parse(Data(xml.utf8))
        #expect(fixes.map(\.lat) == [48.1, 48.3])
        #expect(fixes[0].t == ISO8601DateFormatter().date(from: "2026-12-05T19:04:09Z")!.timeIntervalSince1970 + 0.5)
    }

    @Test func gpxCapsTrackPoints() throws {
        let one = "<trkpt lat=\"48.1\" lon=\"-122.7\"><time>2026-12-05T19:04:09Z</time></trkpt>"
        func doc(_ n: Int) -> Data { Data(("<gpx><trk><trkseg>" + String(repeating: one, count: n) + "</trkseg></trk></gpx>").utf8) }
        #expect(GPXParser.maxPoints == 200_000)
        #expect(try GPXParser.parse(doc(100), maxPoints: 100).count == 100)
        #expect(throws: GPXParser.ParseError.tooManyPoints) { try GPXParser.parse(doc(101), maxPoints: 100) }
    }

    @Test func builderNeverKeepsTheDock() throws {
        let raw = try Self.raw()
        let recorded = try SailBuilder.build(recording: Self.recording(raw), meta: Self.meta)
        let gpx = try SailBuilder.build(gpx: [Self.gpxFixes()], meta: Self.meta)
        let start = [raw.pts[0][0], raw.pts[0][1]], finish = [raw.pts.last![0], raw.pts.last![1]]
        for track in [recorded, gpx] {
            #expect(SailMath.distance(start, track.pts[0]) >= 100)
            #expect(SailMath.distance(finish, track.pts.last!) >= 100)
            #expect(track.pts.count < raw.pts.count)
        }
        // A recording that never got 100 m from the dock is refused, not drawn whole.
        let t0 = raw.start.timeIntervalSince1970
        let dock = (0..<300).map { i in SailBuilder.Fix(t: t0 + Double(i) * 2, lat: 48.10755 + Double(i % 7) * 0.00005, lon: -122.77474, kt: 1, heading: 0) }
        #expect(throws: SailBuilder.BuildError.neverLeftTheDock) {
            try SailBuilder.build(recording: .init(start: raw.start, fixes: dock, man: []), meta: Self.meta)
        }
    }

    @Test func twoFilesStitchIntoOneSession() throws {
        let fixes = try Self.gpxFixes()
        let one = try SailBuilder.build(gpx: [fixes], meta: Self.meta)
        let mid = fixes.count / 2
        let two = try SailBuilder.build(gpx: [Array(fixes[..<mid]), Array(fixes[mid...])], meta: Self.meta)
        #expect(two.start == one.start)
        #expect(abs(two.dur - one.dur) <= 20)
        #expect(abs(two.stats.dist - one.stats.dist) <= 0.05)
        #expect(two.pts.map { $0[4] } == two.pts.map { $0[4] }.sorted())
        // The second file's first 10 s (its GPS settling) are dropped: no fix within 10 s after the cut.
        let cut = fixes[mid].t - two.start.timeIntervalSince1970
        #expect(!two.pts.contains { $0[4] >= cut && $0[4] < cut + 10 })
        // Files given out of order stitch the same way.
        let swapped = try SailBuilder.build(gpx: [Array(fixes[mid...]), Array(fixes[..<mid])], meta: Self.meta)
        #expect(swapped.pts == two.pts)
    }

    @Test func recordingWithoutSummaryComputesIt() throws {
        var rec = Self.recording(try Self.raw())
        rec.dur = nil; rec.max = nil; rec.dist = nil; rec.man = nil
        let built = try SailBuilder.build(recording: rec, meta: Self.meta)
        #expect(built.stats.dist == 5.03)
        #expect(built.stats.top == 8.7)
        #expect(built.dur == 3184)
        #expect(built.est != nil && built.stats.tacks == nil)
    }
}
