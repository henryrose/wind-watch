import Foundation
import UniformTypeIdentifiers

/// What the detail screen's Share offers (docs/capabilities/replays-ios.md §3, §5 #2 and #4): the still as PNG and
/// the replay as MP4, as temporary files named `sail-<id>.png` / `sail-<id>.mp4`. Never the track: `items(_:)`
/// passes on PNG and MPEG-4 files only, so a JSON (or anything else) can't reach the share sheet by mistake. The
/// files are removed when the sheet closes, and anything of ours older than an hour is swept at launch.
public enum SailShare {
    public static let prefix = "sail-"

    public static func stillURL(_ id: String, in dir: URL = FileManager.default.temporaryDirectory) -> URL {
        dir.appendingPathComponent("\(prefix)\(id).png")
    }

    public static func videoURL(_ id: String, in dir: URL = FileManager.default.temporaryDirectory) -> URL {
        dir.appendingPathComponent("\(prefix)\(id).mp4")
    }

    /// Only PNG and MP4 files, in that order of appearance.
    public static func items(_ urls: [URL]) -> [URL] {
        urls.filter { url in
            guard url.isFileURL, let type = UTType(filenameExtension: url.pathExtension) else { return false }
            return type.conforms(to: .png) || type.conforms(to: .mpeg4Movie)
        }
    }

    /// Removes share files we made (`sail-*.png`, `sail-*.mp4`) older than `maxAge`. Returns how many went.
    @discardableResult
    public static func cleanTemp(in dir: URL = FileManager.default.temporaryDirectory, olderThan maxAge: TimeInterval = 3600, now: Date = Date()) -> Int {
        let fm = FileManager.default
        guard let names = try? fm.contentsOfDirectory(atPath: dir.path) else { return 0 }
        var removed = 0
        for name in names where name.hasPrefix(prefix) && (name.hasSuffix(".mp4") || name.hasSuffix(".png")) {
            let url = dir.appendingPathComponent(name)
            let modified = (try? fm.attributesOfItem(atPath: url.path)[.modificationDate] as? Date) ?? .distantPast
            if now.timeIntervalSince(modified) > maxAge, (try? fm.removeItem(at: url)) != nil { removed += 1 }
        }
        return removed
    }

    /// Removes this sail's share files now (the sheet closed).
    public static func remove(_ id: String, in dir: URL = FileManager.default.temporaryDirectory) {
        try? FileManager.default.removeItem(at: stillURL(id, in: dir))
        try? FileManager.default.removeItem(at: videoURL(id, in: dir))
    }

    #if canImport(AVFoundation) && (os(iOS) || os(macOS))
    /// Writes the still PNG for `track` and returns its URL.
    @MainActor
    public static func writeStill(_ track: SailTrack, in dir: URL = FileManager.default.temporaryDirectory) throws -> URL {
        guard let png = SailReplayExporter.stillPNG(track) else { throw CocoaError(.fileWriteUnknown) }
        let url = stillURL(track.id, in: dir)
        try png.write(to: url, options: .atomic)
        return url
    }
    #endif
}
