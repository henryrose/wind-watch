import Foundation

// A sail as the watch records it (docs/capabilities/replays-record.md §4.1): append-only NDJSON in the watch's
// App Group `recordings/<id>.ndjson`, so a crash loses at most the line being written.
//
//   {"v":1,"id":"<uuid>","start":"<ISO 8601>","tz":"America/Los_Angeles"}
//   [t_offset_s, lat, lon, kt|null, heading|null, hacc_m]
//   …
//
// Security (§5 #2): these are the untrimmed fixes, dock and mooring included. They move only watch → phone
// (WCSession, device to device) and are deleted once `SailStore.insert(fromRecording:)` has built the trimmed
// track; nothing uploads this format.

public enum SailRecording {
    public static let version = 1
    public static let fileExtension = "ndjson"

    public struct Header: Codable, Equatable, Sendable {
        public var v: Int
        public var id: String
        public var start: Date
        public var tz: String
        public init(id: String = UUID().uuidString.lowercased(), start: Date, tz: String = TimeZone.current.identifier) {
            self.v = SailRecording.version; self.id = id; self.start = start; self.tz = tz
        }
    }

    /// One fix. `t` is seconds since `Header.start`; `hacc` is the horizontal accuracy in metres.
    public struct Fix: Equatable, Sendable {
        public var t: Double, lat: Double, lon: Double
        public var kt: Double?, heading: Double?
        public var hacc: Double
        public init(t: Double, lat: Double, lon: Double, kt: Double? = nil, heading: Double? = nil, hacc: Double) {
            self.t = t; self.lat = lat; self.lon = lon; self.kt = kt; self.heading = heading; self.hacc = hacc
        }
    }

    public enum ReadError: Error, Equatable {
        case empty
        case badHeader
        case unsupportedVersion(Int)
    }

    /// What a file holds. `skipped` counts lines that did not parse (a truncated last line after a crash).
    public struct Contents: Equatable, Sendable {
        public var header: Header
        public var fixes: [Fix]
        public var skipped: Int

        /// For `SailBuilder.build(recording:)`: absolute times, the watch's speed and heading kept.
        public func recording(man: [SailTrack.Maneuver]? = nil, wind: SailTrack.Wind? = nil) -> SailBuilder.Recording {
            let t0 = header.start.timeIntervalSince1970
            return .init(start: header.start,
                         fixes: fixes.map { .init(t: t0 + $0.t, lat: $0.lat, lon: $0.lon, kt: $0.kt, heading: $0.heading) },
                         man: man, wind: wind)
        }
    }

    // MARK: Encoding

    static func headerLine(_ h: Header) throws -> Data {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        var d = try e.encode(h)
        d.append(0x0A)
        return d
    }

    static func line(_ f: Fix) -> String {
        func n(_ v: Double?, _ digits: Int) -> String {
            guard let v, v.isFinite else { return "null" }
            return String(format: "%.\(digits)f", v)
        }
        return "[\(n(f.t, 1)),\(n(f.lat, 6)),\(n(f.lon, 6)),\(n(f.kt, 2)),\(n(f.heading, 1)),\(n(f.hacc, 1))]\n"
    }

    // MARK: Writer

    /// Appends fixes to `<directory>/<id>.ndjson`. Every line reaches the file at once (an app crash loses nothing);
    /// `fsync` runs every `syncEvery` seconds of recording and on `sync()` / `close()` (pause, stop), so a power
    /// loss costs at most that much.
    public final class Writer {
        public let url: URL
        public let header: Header
        public let syncEvery: Double
        public private(set) var count = 0
        private let handle: FileHandle
        private var lastSync: Double = 0
        private var closed = false

        public init(directory: URL, header: Header, syncEvery: Double = 10) throws {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            url = directory.appendingPathComponent("\(header.id).\(SailRecording.fileExtension)")
            self.header = header
            self.syncEvery = syncEvery
            guard FileManager.default.createFile(atPath: url.path, contents: try SailRecording.headerLine(header)) else {
                throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: url.path])
            }
            handle = try FileHandle(forWritingTo: url)
            try handle.seekToEnd()
            try handle.synchronize()
        }

        deinit { try? close() }

        public func append(_ f: Fix) throws {
            precondition(!closed, "SailRecording.Writer used after close")
            try handle.write(contentsOf: Data(SailRecording.line(f).utf8))
            count += 1
            if f.t - lastSync >= syncEvery {
                try handle.synchronize()
                lastSync = f.t
            }
        }

        public func sync() throws {
            guard !closed else { return }
            try handle.synchronize()
        }

        public func close() throws {
            guard !closed else { return }
            closed = true
            try handle.synchronize()
            try handle.close()
        }
    }

    // MARK: Reader

    public enum Reader {
        public static func read(_ url: URL) throws -> Contents { try parse(Data(contentsOf: url)) }

        /// The header must parse; fix lines that don't (a half-written last line) are skipped and counted.
        public static func parse(_ data: Data) throws -> Contents {
            var lines = data.split(separator: 0x0A, omittingEmptySubsequences: true)
            guard !lines.isEmpty else { throw ReadError.empty }
            let d = JSONDecoder()
            d.dateDecodingStrategy = .iso8601
            guard let header = try? d.decode(Header.self, from: Data(lines.removeFirst())) else { throw ReadError.badHeader }
            guard header.v == SailRecording.version else { throw ReadError.unsupportedVersion(header.v) }
            var fixes: [Fix] = []
            fixes.reserveCapacity(lines.count)
            var skipped = 0
            for l in lines {
                if let f = fix(Data(l)) { fixes.append(f) } else { skipped += 1 }
            }
            return Contents(header: header, fixes: fixes, skipped: skipped)
        }

        static func fix(_ line: Data) -> Fix? {
            guard let a = try? JSONSerialization.jsonObject(with: line) as? [Any], a.count == 6 else { return nil }
            func num(_ i: Int) -> Double? { (a[i] as? NSNumber).map(\.doubleValue) }
            guard let t = num(0), let lat = num(1), let lon = num(2), let hacc = num(5),
                  abs(lat) <= 90, abs(lon) <= 180, t >= 0 else { return nil }
            if !(a[3] is NSNull) && num(3) == nil { return nil }
            if !(a[4] is NSNull) && num(4) == nil { return nil }
            return Fix(t: t, lat: lat, lon: lon, kt: num(3), heading: num(4), hacc: hacc)
        }
    }
}
