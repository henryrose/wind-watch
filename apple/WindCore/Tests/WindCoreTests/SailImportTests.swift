import Foundation
import Testing
@testable import WindCore

/// replays-ios 3/3 (dossier §3 "Import", §6 slice 3): GPX files → one sail, the §3 error strings, the store's dedupe,
/// and the `windwatch://replays/<id>` route.
struct SailImportTests {
    static func gpx() throws -> Data { try #require(SailFixtures.gpx7Q2K) }
    static let pt = SavedLocation.portTownsendBay
    static let shilshole = SavedLocation(name: "Shilshole Bay", lat: 47.68, lon: -122.41, tz: "America/Los_Angeles")

    /// A GPX of `fixes` (lat, lon, seconds since `start`).
    static func gpxText(_ fixes: [(Double, Double, Double)], start: Date = Date(timeIntervalSince1970: 1_796_000_000)) -> Data {
        let f = ISO8601DateFormatter()
        var s = #"<?xml version="1.0" encoding="UTF-8"?><gpx version="1.1"><trk><trkseg>"#
        for (lat, lon, t) in fixes {
            s += #"<trkpt lat="\#(lat)" lon="\#(lon)"><time>\#(f.string(from: start.addingTimeInterval(t)))</time></trkpt>"#
        }
        return Data((s + "</trkseg></trk></gpx>").utf8)
    }

    @Test func importPreviewsTheSevenQ2KFile() throws {
        let draft = try SailImport.prepare([.init(name: "sail-7Q2K.gpx", data: Self.gpx())], locations: [.currentLocation, Self.shilshole, Self.pt])
        // The same build as SailBuilderTests.gpxEndToEnd, which matches the web's sail-7Q2K-gpx.json.
        let direct = try SailBuilder.build(gpx: [GPXParser.parse(Self.gpx())], meta: .init(id: "X", tz: "America/Los_Angeles", venue: ""))
        #expect(draft.track.stats == direct.stats)
        #expect(draft.track.pts == direct.pts)
        #expect(draft.fileCount == 1)
        #expect(draft.suggestedVenue == "Port Townsend Bay")
        #expect(draft.track.tz == "America/Los_Angeles")
        #expect(draft.track.id.count == 4 && draft.track.id.allSatisfy { "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".contains($0) })
        #expect(SailImport.previewLine(draft.track) == "Sat 5 Dec · \(direct.stats.mins) min · \(String(format: "%.1f", direct.stats.dist)) nm · \(String(format: "%.1f", direct.stats.top)) kt")
        #expect(SailImport.title(fileCount: 1) == "Import this sail?")
        #expect(SailImport.title(fileCount: 3) == "Import 3 files as one sail?")
    }

    @Test func venueIsEmptyWithNoSavedLocationWithinFiveNauticalMiles() throws {
        let draft = try SailImport.prepare([.init(name: "a.gpx", data: Self.gpx())], locations: [Self.shilshole], defaultTZ: "UTC")
        #expect(draft.suggestedVenue == "")
        #expect(draft.track.tz == "UTC")
        // 5 nm is the line: Marrowstone Pt (~4 nm off) counts, Seattle does not.
        let marrowstone = SavedLocation(name: "Marrowstone Pt", lat: 48.1015, lon: -122.6880, tz: "America/Los_Angeles")
        #expect(SailImport.nearestVenue(lat: 48.11, lon: -122.77, in: [Self.shilshole, marrowstone])?.name == "Marrowstone Pt")
        #expect(SailImport.nearestVenue(lat: 48.11, lon: -122.77, in: [Self.shilshole]) == nil)
    }

    @Test func twoFilesOfOneOutingStitchIntoOneSail() throws {
        let fixes = try GPXParser.parse(Self.gpx())
        let start = Date(timeIntervalSince1970: fixes[0].t)
        let mid = fixes.count / 2
        let a = Self.gpxText(fixes[..<mid].map { ($0.lat, $0.lon, $0.t - fixes[0].t) }, start: start)
        let b = Self.gpxText(fixes[mid...].map { ($0.lat, $0.lon, $0.t - fixes[0].t) }, start: start)
        let one = try SailImport.prepare([.init(name: "all.gpx", data: Self.gpx())], locations: [Self.pt])
        let two = try SailImport.prepare([.init(name: "b.gpx", data: b), .init(name: "a.gpx", data: a)], locations: [Self.pt])
        #expect(two.fileCount == 2)
        #expect(two.track.start == one.track.start)
        #expect(abs(two.track.stats.dist - one.track.stats.dist) < 0.05)
        #expect(abs(two.track.dur - one.track.dur) <= 2)
    }

    @Test func importDedupesSameFile() async throws {
        let store = SailStoreTests.tempStore()
        let lib = await SailLibrary(store: store)
        for _ in 0..<2 {
            let draft = try SailImport.prepare([.init(name: "sail-7Q2K.gpx", data: Self.gpx())], locations: [Self.pt])
            _ = try await lib.importSail(SailImport.finish(draft, venue: draft.suggestedVenue, boat: nil, sailNo: nil), thumbnail: SailStoreTests.fakeThumb)
        }
        let rows = await store.all()
        #expect(rows.count == 1)
        #expect(rows.first?.source == .gpx && rows.first?.venue == "Port Townsend Bay")
        let again = try SailImport.prepare([.init(name: "copy.gpx", data: Self.gpx())], locations: [])
        let r = try await lib.importSail(SailImport.finish(again, venue: "Elsewhere", boat: nil, sailNo: nil), thumbnail: SailStoreTests.fakeThumb)
        #expect(r.isNew == false && r.summary.id == rows.first?.id)
        #expect(await store.all().count == 1)
    }

    @Test func importRejectsShortTrack() throws {
        // 90 s heading out at ~5 kt: moving, but under the 2 minutes a sail needs.
        let short = Self.gpxText((0..<46).map { i in (48.11 + Double(i) * 0.00007, -122.77, Double(i) * 2) })
        #expect(throws: SailImport.Failure.tooShort) { try SailImport.prepare([.init(name: "s.gpx", data: short)], locations: []) }
        // Ten minutes tied to the dock: never moving.
        let dock = Self.gpxText((0..<300).map { i in (48.11, -122.77, Double(i) * 2) })
        #expect(throws: SailImport.Failure.tooShort) { try SailImport.prepare([.init(name: "d.gpx", data: dock)], locations: []) }
        #expect(SailImport.Failure.tooShort.message == "Too short to be a sail (under 2 minutes moving)")
    }

    @Test func unreadableFilesSayNoPositions() throws {
        let empty = Data(#"<?xml version="1.0"?><gpx version="1.1"><trk><trkseg></trkseg></trk></gpx>"#.utf8)
        #expect(throws: SailImport.Failure.noPositions(file: nil)) { try SailImport.prepare([.init(name: "e.gpx", data: empty)], locations: []) }
        #expect(SailImport.Failure.noPositions(file: nil).message == "No positions in this file")
        // A truncated file never crashes the importer (§5 #3).
        let gpx = try Self.gpx()
        let truncated = gpx.prefix(gpx.count / 3)
        #expect(throws: SailImport.Failure.noPositions(file: "cut.gpx")) {
            try SailImport.prepare([.init(name: "ok.gpx", data: gpx), .init(name: "cut.gpx", data: Data(truncated) + Data("<<".utf8))], locations: [])
        }
        #expect(SailImport.Failure.noPositions(file: "cut.gpx").message == "No positions in cut.gpx")
        let dtd = Data(#"<?xml version="1.0"?><!DOCTYPE gpx [<!ENTITY a "b">]><gpx/>"#.utf8)
        #expect(throws: SailImport.Failure.noPositions(file: nil)) { try SailImport.prepare([.init(name: "x.gpx", data: dtd)], locations: []) }
        #expect(throws: SailImport.Failure.noPositions(file: nil)) { try SailImport.prepare([], locations: []) }
    }

    @Test func finishTrimsAndCapsLikeTheEditSheet() throws {
        let draft = try SailImport.prepare([.init(name: "a.gpx", data: Self.gpx())], locations: [Self.pt])
        let t = SailImport.finish(draft, venue: "  Port Townsend Bay ", boat: " ILCA 7 with a name far too long ", sailNo: "2129461234")
        #expect(t.venue == "Port Townsend Bay")
        #expect(t.boat == "ILCA 7 with a name far t")
        #expect(t.no == "21294612")
        #expect(SailImport.finish(draft, venue: "PT", boat: "  ", sailNo: nil).boat == nil)
    }

    @Test func deepLinkRoutesToDetail() throws {
        let known = ["3f2a9c1e-0000-4000-8000-000000000001", "b7"]
        func r(_ s: String) -> SailLink? { SailLink.resolve(URL(string: s)!, known: known) }
        #expect(r("windwatch://replays/3f2a9c1e-0000-4000-8000-000000000001") == .detail(known[0]))
        #expect(r("windwatch://replays/3F2A9C1E-0000-4000-8000-000000000001/") == .detail(known[0]))
        #expect(r("WindWatch://Replays/b7") == .detail("b7"))
        #expect(r("windwatch://replays/unknown") == .list)
        #expect(r("windwatch://replays") == .list)
        #expect(r("windwatch://replays/") == .list)
        #expect(r("windwatch://replays/b7/extra") == nil)
        #expect(r("windwatch://r/7Q2K") == nil)
        #expect(r("https://wind.watch/replays/b7") == nil)
        #expect(r("windwatch://about") == nil)
    }
}
