import Foundation
import Testing
@testable import WindCore

/// replays-swift 2/3 (docs/capabilities/replays-swift.md §4.2): the Swift replay model agrees with the web's
/// `frameAt` (fixture written by web/tools/export-frames.mjs), the player's timing helpers, and the exporter.
struct SailReplayTests {
    struct WebFrames: Decodable {
        struct Boat: Decodable { let i: Int; let x: Double; let y: Double; let heading: Double }
        struct Frame: Decodable {
            let t: Double, drawn: Int, furniture: Double, live: String?, top: Bool, dots: [Bool]
            let values: [String: String]
            let boat: Boat?
        }
        let id: String
        let times: [Frame]
    }

    static func webFrames() throws -> WebFrames {
        let url = try #require(Bundle.module.url(forResource: "sail-7Q2K-frames", withExtension: "json"))
        return try JSONDecoder().decode(WebFrames.self, from: Data(contentsOf: url))
    }

    @Test func frameMatchesWebAtFiveTimes() throws {
        let web = try Self.webFrames()
        let m = SailCardModel(try SailCardTests.track())
        #expect(web.id == m.sail.id)
        #expect(web.times.map(\.t) == [0, 3.5, 7, 10.5, 14])
        for w in web.times {
            let f = m.frame(at: w.t)
            #expect(f.drawn == w.drawn, "drawn at \(w.t)")
            #expect(f.values == w.values, "counters at \(w.t)")
            #expect(f.dotsShown == w.dots, "dots at \(w.t)")
            #expect(f.showTop == w.top, "top at \(w.t)")
            #expect(f.live == w.live, "live at \(w.t)")
            #expect(abs(f.furniture - w.furniture) < 1e-9, "furniture at \(w.t)")
            #expect(f.boat == w.boat?.i, "boat index at \(w.t)")
            if let b = f.boat, let wb = w.boat {
                #expect(abs(m.xy[b].x - wb.x) <= 0.5 && abs(m.xy[b].y - wb.y) <= 0.5, "boat position at \(w.t)")
                #expect(f.heading == wb.heading)
            }
        }
    }

    @Test func pngStripKeepsImageChunks() {
        func chunk(_ type: String, _ body: [UInt8]) -> [UInt8] {
            let n = body.count
            return [UInt8(n >> 24 & 255), UInt8(n >> 16 & 255), UInt8(n >> 8 & 255), UInt8(n & 255)] + Array(type.utf8) + body + [0, 0, 0, 0]
        }
        let sig: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        let png = Data(sig + chunk("IHDR", Array(repeating: 1, count: 13)) + chunk("eXIf", [9, 9]) + chunk("tEXt", Array("Location".utf8))
            + chunk("IDAT", [7, 7, 7]) + chunk("IEND", []))
        let out = SailPNG.strippingMetadata(png)
        #expect(out == Data(sig + chunk("IHDR", Array(repeating: 1, count: 13)) + chunk("IDAT", [7, 7, 7]) + chunk("IEND", [])))
        #expect(SailPNG.strippingMetadata(Data([1, 2, 3])) == Data([1, 2, 3]))
    }

    @Test func playerStepsAndTiming() {
        var t: Double? = nil, seen: [Double] = []
        repeat { t = SailReplayPlayer.nextStep(after: t); if let t { seen.append(t) } } while t != nil
        #expect(seen == [0, 2, 4, 6, 8, 10, 12, 14])
        #expect(SailReplayPlayer.time(elapsed: -1) == 0)
        #expect(SailReplayPlayer.time(elapsed: 6.5) == 6.5)
        #expect(SailReplayPlayer.time(elapsed: 14) == nil)
    }
}

#if canImport(AVFoundation) && os(macOS)
import AVFoundation

@MainActor
struct SailExporterTests {
    /// PNG chunks by type; the still must carry no `eXIf` (nor text chunks that could name a place).
    static func chunkTypes(_ png: Data) -> [String] {
        var out: [String] = [], i = 8
        let b = [UInt8](png)
        while i + 8 <= b.count {
            let len = Int(b[i]) << 24 | Int(b[i + 1]) << 16 | Int(b[i + 2]) << 8 | Int(b[i + 3])
            out.append(String(bytes: b[(i + 4)..<(i + 8)], encoding: .ascii) ?? "?")
            i += 12 + len
        }
        return out
    }

    @Test func pngHasNoExif() throws {
        let png = try #require(SailReplayExporter.stillPNG(try SailCardTests.track()))
        #expect(png.starts(with: [0x89, 0x50, 0x4E, 0x47]))
        let types = Self.chunkTypes(png)
        #expect(types.first == "IHDR" && types.last == "IEND")
        #expect(!types.contains("eXIf") && !types.contains("tEXt") && !types.contains("iTXt") && !types.contains("zTXt"))
    }

    /// Renders all 420 frames (~10–20 s); skipped on CI. `WW_SAIL_SNAPSHOT=1` also writes
    /// docs/screenshots/replays-swift/replay-1080.mp4.
    @Test(.enabled(if: ProcessInfo.processInfo.environment["CI"] == nil))
    func exporterProducesFourteenSeconds() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("ww-replay-\(UUID().uuidString).mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        var last = 0.0, calls = 0
        _ = try await SailReplayExporter(model: SailCardModel(try SailCardTests.track())).exportMP4(to: url) { p in
            #expect(p >= last); last = p; calls += 1
        }
        #expect(calls == 420 && last == 1)
        let asset = AVURLAsset(url: url)
        let seconds = try await asset.load(.duration).seconds
        #expect(abs(seconds - 14) <= 0.1)
        let track = try #require(try await asset.loadTracks(withMediaType: .video).first)
        let size = try await track.load(.naturalSize)
        #expect(size == CGSize(width: 1080, height: 1080))
        #expect(try await asset.loadTracks(withMediaType: .audio).isEmpty)
        #expect(try await asset.load(.metadata).isEmpty)
        let bytes = try #require(try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int)
        #expect(bytes < 2_500_000, "MP4 is \(bytes) bytes")
        if ProcessInfo.processInfo.environment["WW_SAIL_SNAPSHOT"] == "1" {
            let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../").standardized
            let out = repo.appendingPathComponent("docs/screenshots/replays-swift/replay-1080.mp4")
            try? FileManager.default.removeItem(at: out)
            try FileManager.default.copyItem(at: url, to: out)
        }
    }
}
#endif
