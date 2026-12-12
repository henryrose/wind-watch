import Foundation
import Testing
@testable import WindCore

/// replays-ios 1/3 (dossier §4.3): the on-phone sail store and the sample sails.
struct SailStoreTests {
    static func tempStore() -> SailStore {
        SailStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent("SailStoreTests-\(UUID().uuidString)", isDirectory: true))
    }
    static let fakeThumb: @MainActor @Sendable (SailTrack) -> Data? = { _ in Data(repeating: 7, count: 100) }

    @Test func roundTrip() async throws {
        let store = Self.tempStore()
        let samples = SailFixtures.sample(3)
        for t in samples { try await store.insert(t, source: .gpx, thumbnail: Self.fakeThumb) }
        var rows = await store.all()
        #expect(rows.count == 3)
        #expect(rows.map(\.start) == samples.map(\.start).sorted(by: >))
        let first = try #require(rows.first)
        #expect(first.mins == 53 && first.tacks == 16 && abs(first.top - 8.7) < 1e-9 && first.source == .gpx)
        #expect(await store.track(first.id)?.pts.count == samples[0].pts.count)

        let updated = try await store.update(first.id, boat: "  Laser Radial with a very long boat name  ", sailNo: "")
        #expect(updated?.boat == "Laser Radial with a very")
        #expect(updated?.sailNo == nil)
        #expect(await store.track(first.id)?.boat == "Laser Radial with a very")
        #expect(await store.track(first.id)?.no == nil)

        try await store.delete(first.id)
        rows = await store.all()
        #expect(rows.count == 2 && !rows.contains { $0.id == first.id })
        #expect(!FileManager.default.fileExists(atPath: store.trackURL(first.id).path))

        // A second store over the same directory sees the same index.
        #expect(await SailStore(directory: store.directory).all() == rows)
    }

    @Test func dedupesTheSameRecording() async throws {
        let store = Self.tempStore()
        let t = try #require(SailFixtures.sample(1).first)
        let a = try await store.insert(t, source: .gpx, thumbnail: Self.fakeThumb)
        let b = try await store.insert(t, source: .watch, thumbnail: Self.fakeThumb)
        #expect(a.id == b.id)
        #expect(await store.all().count == 1)
    }

    @Test @MainActor func writesARealThumbnail() async throws {
        let store = Self.tempStore()
        let row = try await store.insert(try #require(SailFixtures.sample(1).first), source: .gpx)
        let png = try Data(contentsOf: store.thumbURL(row))
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        #expect(png.count > 500 && row.bytes > png.count)
    }

    @Test func bytesUsedSumsFiles() async throws {
        let store = Self.tempStore()
        for t in SailFixtures.sample(2) { try await store.insert(t, source: .gpx, thumbnail: Self.fakeThumb) }
        let rows = await store.all()
        let size = { (u: URL) in try u.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0 }
        var expected = try size(store.directory.appendingPathComponent(SailStore.indexName))
        for r in rows { expected += try size(store.trackURL(r.id)) + size(store.thumbURL(r)) }
        #expect(await store.bytesUsed() == expected)
        #expect(rows.allSatisfy { $0.bytes > 100 })
    }

    @Test func survivesACorruptTrack() async throws {
        let store = Self.tempStore()
        for t in SailFixtures.sample(3) { try await store.insert(t, source: .gpx, thumbnail: Self.fakeThumb) }
        let rows = await store.all()
        try Data("{ not json".utf8).write(to: store.trackURL(rows[1].id))
        let fresh = SailStore(directory: store.directory)
        let kept = await fresh.all()
        #expect(kept.map(\.id) == [rows[0].id, rows[2].id])
        await store.reload()
        #expect(await store.all().count == 2)
    }

    @Test func rowText() throws {
        let t = try #require(SailFixtures.sample(1).first)
        let s = SailSummary(id: "x", clientId: "c", start: t.start, tz: t.tz, dur: t.dur, nm: 5.04, top: 8.7, mins: 53,
                            tacks: 16, estTacks: nil, venue: "Port Townsend Bay", boat: "ILCA 7", sailNo: "212946",
                            source: .gpx, thumb: "t.png", sharedId: nil, bytes: 0)
        #expect(SailText.mainLine(s) == "Sat 5 Dec · 53 min · 8.7 kt top")
        #expect(SailText.title(s) == "Sat 5 Dec · Port Townsend Bay")
        #expect(SailText.statsLine(s) == "53 min · 5.0 nm · 8.7 kt · 16 tacks")
        #expect(SailText.boatLine(s) == "ILCA 7 · 212946")
        #expect(SailText.accessibility(s) == "Sail, Saturday 5 December, 53 minutes, top 8.7 knots")
        #expect(SailText.month(s) == "December 2026")
        var est = s
        est = SailSummary(id: "y", clientId: "d", start: s.start, tz: s.tz, dur: s.dur, nm: 3.4, top: 3.8, mins: 118, tacks: nil,
                          estTacks: 14, venue: "Shilshole Bay", boat: nil, sailNo: nil, source: .gpx, thumb: "", sharedId: nil, bytes: 0)
        #expect(SailText.statsLine(est) == "118 min · 3.4 nm · 3.8 kt · ≈14 tacks")
        #expect(SailText.boatLine(est) == nil)
        #expect(SailText.storage(count: 7, bytes: 1_120_000) == "7 sails · 1.1 MB on this iPhone")
        #expect(SailText.storage(count: 1, bytes: 40_000) == "1 sail · 40 KB on this iPhone")
    }
}

struct SailFixturesTests {
    @Test func sevenDistinctValidSails() throws {
        let s = SailFixtures.sample(7)
        #expect(s.count == 7)
        let days = Set(s.map { ISO8601DateFormatter().string(from: $0.start).prefix(10) })
        #expect(days.count == 7)
        #expect(s.allSatisfy { $0.pts.count > 100 && $0.stats.mins > 0 })
        #expect(Set(s.map { SailStore.clientId($0) }).count == 7)
        let months = SailText.byMonth(s.enumerated().map { i, t in
            SailSummary(id: "\(i)", clientId: "\(i)", start: t.start, tz: t.tz, dur: t.dur, nm: 1, top: 1, mins: 1, tacks: nil,
                        estTacks: nil, venue: t.venue, boat: nil, sailNo: nil, source: .gpx, thumb: "", sharedId: nil, bytes: 0)
        })
        #expect(months.first?.title == "December 2026")
        #expect(months.count >= 4)
        #expect(SailFixtures.sample(0).isEmpty)
    }
}
