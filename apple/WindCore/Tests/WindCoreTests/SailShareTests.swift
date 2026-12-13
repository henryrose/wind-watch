import Foundation
import Testing
import UniformTypeIdentifiers
@testable import WindCore

/// Share from the detail screen (replays-ios §5 #2, #4).
@Suite struct SailShareTests {
    static func tempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("SailShareTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test @MainActor func shareItemsAreOnlyPngAndMp4() throws {
        let dir = try Self.tempDir()
        let track = try SailTrack.load(fixture: "sail-7Q2K")
        let still = try SailShare.writeStill(track, in: dir)
        #expect(still.lastPathComponent == "sail-7Q2K.png")
        #expect(try Data(contentsOf: still).starts(with: [0x89, 0x50, 0x4E, 0x47]))
        let video = SailShare.videoURL(track.id, in: dir)
        let trackJSON = dir.appendingPathComponent("sail-7Q2K.json")
        try Data("{}".utf8).write(to: trackJSON)
        let items = SailShare.items([still, trackJSON, video, URL(string: "https://wind.watch/r/7Q2K")!, dir.appendingPathComponent("x.gpx")])
        #expect(items == [still, video])
        for url in items {
            let type = try #require(UTType(filenameExtension: url.pathExtension))
            #expect(type.conforms(to: .png) || type.conforms(to: .mpeg4Movie))
            #expect(!type.conforms(to: .json))
        }
    }

    @Test func cleanTempRemovesOldMp4() throws {
        let dir = try Self.tempDir()
        let fm = FileManager.default
        let now = Date()
        func file(_ name: String, age: TimeInterval) throws -> URL {
            let url = dir.appendingPathComponent(name)
            try Data([0]).write(to: url)
            try fm.setAttributes([.modificationDate: now.addingTimeInterval(-age)], ofItemAtPath: url.path)
            return url
        }
        let oldMP4 = try file("sail-7Q2K.mp4", age: 3 * 3600)
        let oldPNG = try file("sail-B4TN.png", age: 2 * 3600)
        let freshMP4 = try file("sail-6M1R.mp4", age: 60)
        let notOurs = try file("export.mp4", age: 5 * 3600)
        let notMedia = try file("sail-7Q2K.json", age: 5 * 3600)
        #expect(SailShare.cleanTemp(in: dir, now: now) == 2)
        #expect(!fm.fileExists(atPath: oldMP4.path) && !fm.fileExists(atPath: oldPNG.path))
        #expect(fm.fileExists(atPath: freshMP4.path) && fm.fileExists(atPath: notOurs.path) && fm.fileExists(atPath: notMedia.path))
        SailShare.remove("6M1R", in: dir)
        #expect(!fm.fileExists(atPath: freshMP4.path))
    }

    @Test @MainActor func libraryUpdatesAndDeletes() async throws {
        let dir = try Self.tempDir()
        let lib = SailLibrary(store: SailStore(directory: dir))
        let s = try #require(try await lib.store.insert(SailFixtures.sample(1)[0], source: .gpx))
        await lib.refresh()
        try await lib.update(s.id, boat: "  Laser ", sailNo: "123456789")
        #expect(lib.summary(s.id)?.boat == "Laser")
        #expect(lib.summary(s.id)?.sailNo == "12345678")
        #expect(await lib.store.track(s.id)?.boat == "Laser") // the card shows it
        try await lib.delete(s.id)
        #expect(lib.summaries.isEmpty)
    }

    @Test @MainActor func exportStopsWhenCancelled() async throws {
        let dir = try Self.tempDir()
        let url = dir.appendingPathComponent("sail-cancel.mp4")
        let track = try SailTrack.load(fixture: "sail-7Q2K")
        let task = Task { @MainActor in try await SailReplayExporter(model: SailCardModel(track)).exportMP4(to: url) { _ in } }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }
}

@Suite struct SailLibrarySeedTests {
    /// Several screens refresh at launch; none may read the index before the fixtures are in.
    @Test @MainActor func concurrentRefreshesAllSeeTheSeed() async throws {
        let lib = SailLibrary.make(groupID: "test", environment: ["WW_SAILS": "3"])
        async let a: Void = lib.refresh()
        async let b: Void = lib.refresh()
        _ = await (a, b)
        #expect(lib.summaries.count == 3)
        let other = SailLibrary.make(groupID: "test", environment: ["WW_SAILS": "3"])
        let first = Task { @MainActor in await other.refresh() }
        await other.refresh() // the second caller
        #expect(other.summaries.count == 3)
        await first.value
    }
}
