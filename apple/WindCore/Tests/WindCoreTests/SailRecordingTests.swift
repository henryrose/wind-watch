import Foundation
import Testing
@testable import WindCore

/// replays-record 1/3 (dossier §4.1, §4.5): the watch's raw recording format, live stats, and the phone's import.
@Suite struct SailRecordingTests {
    static func tempDir() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("SailRecordingTests-\(UUID().uuidString)", isDirectory: true)
    }
    static func raw() throws -> SailRecording.Contents { try #require(SailFixtures.rawRecording7Q2K) }

    /// Writes the fixture as the watch would and returns the file.
    static func writeFixture(to dir: URL, id: String = "7q2k-raw") throws -> URL {
        let r = try raw()
        let w = try SailRecording.Writer(directory: dir, header: .init(id: id, start: r.header.start, tz: r.header.tz))
        for f in r.fixes { try w.append(f) }
        try w.close()
        return w.url
    }

    // MARK: Format

    @Test func writerReaderRoundTrip() throws {
        let dir = Self.tempDir()
        let r = try Self.raw()
        let url = try Self.writeFixture(to: dir)
        #expect(url.lastPathComponent == "7q2k-raw.ndjson")
        let text = try String(contentsOf: url, encoding: .utf8)
        let lines = text.split(separator: "\n")
        #expect(lines.count == r.fixes.count + 1)
        #expect(lines[0] == #"{"id":"7q2k-raw","start":"2026-12-05T19:04:09Z","tz":"America/Los_Angeles","v":1}"#)
        #expect(lines[1].hasPrefix("[0.0,48.") && lines[1].hasSuffix(",5.0]"))

        let back = try SailRecording.Reader.read(url)
        #expect(back.header == r.header)
        #expect(back.skipped == 0)
        #expect(back.fixes.count == r.fixes.count)
        for (a, b) in zip(back.fixes, r.fixes) {
            #expect(abs(a.t - b.t) < 0.051 && abs(a.lat - b.lat) < 1e-6 && abs(a.lon - b.lon) < 1e-6)
            #expect(abs((a.kt ?? -1) - (b.kt ?? -1)) < 0.006 && abs((a.heading ?? -1) - (b.heading ?? -1)) < 0.051)
        }
    }

    @Test func nullSpeedAndHeadingSurvive() throws {
        let dir = Self.tempDir()
        let w = try SailRecording.Writer(directory: dir, header: .init(id: "n", start: Date(timeIntervalSince1970: 1_765_000_000), tz: "UTC"))
        try w.append(.init(t: 0, lat: 48.1, lon: -122.7, hacc: 12))
        try w.append(.init(t: 1, lat: 48.10001, lon: -122.70001, kt: 3.25, heading: 214, hacc: 4.5))
        try w.close()
        let back = try SailRecording.Reader.read(w.url)
        #expect(back.fixes[0].kt == nil && back.fixes[0].heading == nil && back.fixes[0].hacc == 12)
        #expect(back.fixes[1].kt == 3.25 && back.fixes[1].heading == 214 && back.fixes[1].hacc == 4.5)
        #expect(try String(contentsOf: w.url, encoding: .utf8).contains("[0.0,48.100000,-122.700000,null,null,12.0]"))
    }

    @Test func truncatedLastLineIsDroppedNotFatal() throws {
        let dir = Self.tempDir()
        let url = try Self.writeFixture(to: dir)
        var data = try Data(contentsOf: url)
        data.append(Data("[3190.0,48.1123".utf8)) // the watch died mid-line
        let back = try SailRecording.Reader.parse(data)
        #expect(back.fixes.count == (try Self.raw()).fixes.count)
        #expect(back.skipped == 1)
        // Garbage in the middle is skipped too; a fix out of range is not a fix.
        let mixed = Data((#"{"v":1,"id":"x","start":"2026-12-05T19:04:09Z","tz":"UTC"}"# + "\n[0,48,-122,1,2,3]\nnot json\n[1,95,-122,1,2,3]\n[2,48,-122,\"x\",2,3]\n[3,48,-122,null,null,3]\n").utf8)
        let m = try SailRecording.Reader.parse(mixed)
        #expect(m.fixes.map(\.t) == [0, 3])
        #expect(m.skipped == 3)
    }

    @Test func headerErrors() {
        #expect(throws: SailRecording.ReadError.empty) { try SailRecording.Reader.parse(Data()) }
        #expect(throws: SailRecording.ReadError.badHeader) { try SailRecording.Reader.parse(Data("[0,1,2,3,4,5]\n".utf8)) }
        #expect(throws: SailRecording.ReadError.unsupportedVersion(2)) {
            try SailRecording.Reader.parse(Data(#"{"v":2,"id":"x","start":"2026-12-05T19:04:09Z","tz":"UTC"}"#.utf8))
        }
    }

    @Test func writerSyncsEveryTenSecondsOfRecording() throws {
        // Behavioural: every line is on disk immediately, before any close.
        let dir = Self.tempDir()
        let w = try SailRecording.Writer(directory: dir, header: .init(id: "s", start: Date(), tz: "UTC"))
        for t in 0..<25 { try w.append(.init(t: Double(t), lat: 48, lon: -122, kt: 4, heading: 90, hacc: 5)) }
        #expect(try SailRecording.Reader.read(w.url).fixes.count == 25)
        try w.sync()
        try w.close()
        try w.close() // idempotent
        #expect(w.count == 25)
    }

    // MARK: Live stats vs the builder

    @Test func liveStatsMatchTheBuilderOn7Q2K() throws {
        let r = try Self.raw()
        var stats = RecordingStats(start: r.header.start)
        for f in r.fixes { stats.add(f) }
        stats.finish()

        // The builder over the same fixes with nothing from the watch's own summary: distance from the points, ≈ turns.
        let built = try SailBuilder.build(recording: r.recording(), meta: .init(id: "x", tz: r.header.tz, venue: "PT"))
        let builtNm = built.stats.dist
        #expect(abs(stats.nm - builtNm) / builtNm <= 0.02, "\(stats.nm) vs \(builtNm)")
        #expect(abs(stats.turns - (built.est?.tacks ?? -99)) <= 1, "\(stats.turns) vs \(String(describing: built.est))")
        #expect(abs((stats.top?.kt ?? 0) - built.stats.top) <= 0.3, "\(String(describing: stats.top)) vs \(built.stats.top)")
        #expect(abs(stats.elapsed - built.dur) <= 1)
        #expect(stats.tacks == nil && stats.gybes == nil)
        #expect(stats.fixes == r.fixes.count)

        // The 7Q2K page says 16 tacks and 1 gybe (the watch's own count); the live count is the same rule as ≈.
        let page = try SailTrack.load(fixture: "sail-7Q2K")
        #expect(abs(stats.turns - ((page.stats.tacks ?? 0) + (page.stats.gybes ?? 0))) <= 3, "\(stats.turns)")
    }

    @Test func streamingTurnsEqualTheBatchCountExactly() throws {
        let r = try Self.raw()
        var stats = RecordingStats(start: r.header.start)
        for f in r.fixes { stats.add(f) }
        stats.finish()
        let pts = r.fixes.map { [$0.lat, $0.lon, $0.kt ?? 0, $0.heading ?? 0, $0.t] }
        #expect(stats.turns == SailBuilder.estimateTurns(pts))
    }

    @Test func windSplitsTurnsIntoTacksAndGybes() throws {
        let r = try Self.raw()
        var stats = RecordingStats(start: r.header.start, windFrom: 110) // the 7Q2K station's ESE
        for f in r.fixes { stats.add(f) }
        stats.finish()
        let tacks = try #require(stats.tacks), gybes = try #require(stats.gybes)
        #expect(stats.maneuvers.count == stats.turns)
        #expect(tacks + gybes <= stats.turns)
        #expect(tacks > gybes, "\(tacks) tacks, \(gybes) gybes")
        #expect(stats.maneuvers.map(\.t) == stats.maneuvers.map(\.t).sorted())

        // The rule itself: north-east to north-west through north is a tack in a northerly.
        #expect(RecordingStats.kind(from: 45, turn: -90, windFrom: 0) == .tack)
        #expect(RecordingStats.kind(from: 135, turn: 90, windFrom: 0) == .gybe)
        #expect(RecordingStats.kind(from: 80, turn: 70, windFrom: 0) == .other)
        #expect(RecordingStats.kind(from: 350, turn: 80, windFrom: 30) == .tack) // across 0°
    }

    @Test func distanceSkipsInaccurateFixesAndTopIgnoresOneSpike() {
        let t0 = Date(timeIntervalSince1970: 1_765_000_000)
        var s = RecordingStats(start: t0)
        // 1 s apart heading east at 48°N, ~2.06 m per 1e-5° lon... use 1e-4° (~7.4 m) steps at 14.5 kt.
        for i in 0..<10 { s.add(.init(t: Double(i), lat: 48, lon: -122 + Double(i) * 1e-4, kt: i == 5 ? 40 : 5, heading: 90, hacc: 5)) }
        let good = s.distance
        #expect(abs(good - 9 * 7.44) < 0.5, "\(good)")
        #expect(s.top?.kt == 5) // the 40 kt spike is never the median of three
        s.add(.init(t: 10, lat: 48.01, lon: -121, kt: 5, heading: 90, hacc: 65)) // a wild fix, 75 km away
        #expect(s.distance == good)
        s.add(.init(t: 11, lat: 48, lon: -122 + 10e-4, kt: 5, heading: 90, hacc: 5))
        #expect(abs(s.distance - good - 7.44) < 0.5)
        #expect(s.elapsed == 11)
        #expect(s.speed == 5 && s.heading == 90)
    }

    @Test func derivesSpeedWhenTheWatchHasNone() {
        var s = RecordingStats(start: Date())
        for i in 0..<5 { s.add(.init(t: Double(i), lat: 48, lon: -122 + Double(i) * 1e-4, hacc: 5)) }
        #expect(abs((s.speed ?? 0) - 7.44 * 1.94384) < 0.2)
        #expect(s.top != nil)
    }

    @Test func stillSinceFiresAfterTenMinutesAndResets() {
        let t0 = Date(timeIntervalSince1970: 1_765_000_000)
        var s = RecordingStats(start: t0)
        s.add(.init(t: 0, lat: 48, lon: -122, kt: 4, heading: 0, hacc: 5))
        #expect(s.stillSince == nil)
        for t in stride(from: 10, through: 609, by: 1) { s.add(.init(t: Double(t), lat: 48, lon: -122, kt: 0.2, heading: 0, hacc: 5)) }
        #expect(s.stillSince == t0.addingTimeInterval(10))
        #expect(!s.isStill()) // 599 s
        s.add(.init(t: 610, lat: 48, lon: -122, kt: 0.3, heading: 0, hacc: 5))
        #expect(s.isStill())  // 600 s
        s.resetStill()        // "Keep recording"
        #expect(!s.isStill() && s.stillSince == nil)
        s.add(.init(t: 611, lat: 48, lon: -122, kt: 0.3, heading: 0, hacc: 5))
        #expect(s.stillSince == t0.addingTimeInterval(611) && !s.isStill())
        s.add(.init(t: 612, lat: 48, lon: -122, kt: 0.6, heading: 0, hacc: 5)) // moving again
        #expect(s.stillSince == nil)
    }
}

/// replays-record 1/3 (§4.5): `SailStore.insert(fromRecording:)`.
@Suite struct SailStoreRecordingTests {
    @Test func importBuildsATrimmedWatchSailAndDeletesTheRawFile() async throws {
        let dir = SailRecordingTests.tempDir()
        let url = try SailRecordingTests.writeFixture(to: dir.appendingPathComponent("incoming"))
        let store = SailStore(directory: dir.appendingPathComponent("sails"))
        let now = Date(timeIntervalSince1970: 1_765_100_000)
        let row = try await store.insert(fromRecording: url, venue: "Port Townsend Bay", boat: "ILCA 7", sailNo: "212946",
                                         now: now, thumbnail: SailStoreTests.fakeThumb)
        #expect(row.source == .watch)
        #expect(row.recordingId == "7q2k-raw")
        #expect(row.venue == "Port Townsend Bay" && row.boat == "ILCA 7" && row.sailNo == "212946")
        #expect(row.mins == 53)
        #expect(row.tacks == nil && row.estTacks != nil) // no wind given: ≈ turns
        #expect(!FileManager.default.fileExists(atPath: url.path)) // raw fixes gone (§5 #2)

        let track = try #require(await store.track(row.id))
        let raw = try SailRecordingTests.raw()
        let first = try #require(raw.fixes.first), last = try #require(raw.fixes.last)
        #expect(SailMath.distance([first.lat, first.lon], track.pts[0]) >= 100)
        #expect(SailMath.distance([last.lat, last.lon], track.pts[track.pts.count - 1]) >= 100)
        #expect(track.pts.count < raw.fixes.count)
        #expect(await store.syncState().lastSync == now)
    }

    @Test func theSameRecordingTwiceIsImportedOnce() async throws {
        let dir = SailRecordingTests.tempDir()
        let store = SailStore(directory: dir.appendingPathComponent("sails"))
        let a = try await store.insert(fromRecording: SailRecordingTests.writeFixture(to: dir.appendingPathComponent("a")), venue: "PT",
                                       thumbnail: SailStoreTests.fakeThumb)
        let bytes = await store.bytesUsed()
        let again = try SailRecordingTests.writeFixture(to: dir.appendingPathComponent("b"))
        let b = try await store.insert(fromRecording: again, venue: "Somewhere else", thumbnail: SailStoreTests.fakeThumb)
        #expect(b == a)
        #expect(await store.all().count == 1)
        #expect(await store.bytesUsed() == bytes)
        #expect(!FileManager.default.fileExists(atPath: again.path))
    }

    @Test func windGivesCountedTacksAndGybes() async throws {
        let dir = SailRecordingTests.tempDir()
        let store = SailStore(directory: dir.appendingPathComponent("sails"))
        let row = try await store.insert(fromRecording: SailRecordingTests.writeFixture(to: dir), venue: "PT", windFrom: 110,
                                         wind: .init(dir: 110, lo: 14, hi: 23, station: nil), thumbnail: SailStoreTests.fakeThumb)
        let track = try #require(await store.track(row.id))
        #expect(row.tacks != nil && row.estTacks == nil)
        #expect(track.man != nil && track.est == nil)
        #expect(track.wind?.dir == 110)
    }

    @Test func aBrokenFileThrowsAndIsStillDeleted() async throws {
        let dir = SailRecordingTests.tempDir()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let bad = dir.appendingPathComponent("bad.ndjson")
        try Data("not a recording\n".utf8).write(to: bad)
        let store = SailStore(directory: dir.appendingPathComponent("sails"))
        await #expect(throws: SailRecording.ReadError.badHeader) {
            try await store.insert(fromRecording: bad, venue: "PT", thumbnail: SailStoreTests.fakeThumb)
        }
        #expect(!FileManager.default.fileExists(atPath: bad.path))
        // A recording that never left the dock is refused, as the builder refuses it.
        let w = try SailRecording.Writer(directory: dir, header: .init(id: "dock", start: Date(timeIntervalSince1970: 1_765_000_000), tz: "UTC"))
        for t in 0..<120 { try w.append(.init(t: Double(t), lat: 48.1, lon: -122.75, kt: 0.1, heading: 0, hacc: 5)) }
        try w.close()
        await #expect(throws: SailBuilder.BuildError.neverLeftTheDock) {
            try await store.insert(fromRecording: w.url, venue: "PT", thumbnail: SailStoreTests.fakeThumb)
        }
        #expect(await store.all().isEmpty)
    }

    @Test func pendingFromWatchPersists() async throws {
        let dir = SailRecordingTests.tempDir()
        let store = SailStore(directory: dir)
        #expect(await store.syncState() == .init())
        try await store.setPendingFromWatch(2)
        #expect(await SailStore(directory: dir).syncState().pendingFromWatch == 2)
        try await store.setPendingFromWatch(-3)
        #expect(await store.syncState().pendingFromWatch == 0)
        // index.json stays a plain array of rows.
        try await store.insert(try #require(SailFixtures.sample(1).first), source: .gpx, thumbnail: SailStoreTests.fakeThumb)
        let index = try JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent(SailStore.indexName)))
        #expect(index is [Any])
    }
}
