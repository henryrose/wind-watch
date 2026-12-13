import Foundation

/// The next sail from text2sail, through the Worker's nameless proxy `GET /v1/sails/next` (t2s-endpoints §4.1;
/// text-to-sail-upcoming §4): `{when, tz, place, spotsOpen, windSummary, code}`, or 204 when there is none.
public struct NextSail: Codable, Equatable, Sendable {
    public var when: Date
    /// The sail's own zone (lines use the viewer's zone, §3).
    public var tz: String?
    public var place: String
    /// Nil = open sail (no limit); 0 = full.
    public var spotsOpen: Int?
    public var windSummary: String?
    /// The join code: `SAIL J<code>`.
    public var code: Int

    public init(when: Date, tz: String? = nil, place: String, spotsOpen: Int?, windSummary: String? = nil, code: Int) {
        self.when = when; self.tz = tz; self.place = place; self.spotsOpen = spotsOpen
        self.windSummary = windSummary; self.code = code
    }

    /// The body as the endpoint sends it (`when` with or without fractional seconds).
    public static func decode(_ data: Data) throws -> NextSail {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let s = try decoder.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = f.date(from: s) { return date }
            f.formatOptions = [.withInternetDateTime]
            if let date = f.date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "bad date \(s)"))
        }
        return try d.decode(NextSail.self, from: data)
    }

    /// The Messages body that joins it: `SAIL J7`.
    public var joinBody: String { "SAIL J\(code)" }
}

// MARK: - Words (shared with web/lib/next-sail.js through fixtures/next-sail-lines.json)

public enum NextSailCopy {
    /// Shown up to 7 local days out (sign-off 6c).
    public static let maxDays = 7

    /// `3 pm`, `2:30 pm`, `12 pm`.
    public static func clock(_ date: Date, tz: TimeZone) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        let c = cal.dateComponents([.hour, .minute], from: date)
        let hh = c.hour ?? 0, mm = c.minute ?? 0
        let h = hh % 12 == 0 ? 12 : hh % 12
        return "\(h)\(mm > 0 ? String(format: ":%02d", mm) : "") \(hh < 12 ? "am" : "pm")"
    }

    /// `2 spots open` · `1 spot open` · `open sail` · `full`.
    public static func spots(_ n: Int?) -> String {
        guard let n else { return "open sail" }
        if n <= 0 { return "full" }
        return "\(n) \(n == 1 ? "spot" : "spots") open"
    }

    static func dayDiff(_ a: Date, _ b: Date, tz: TimeZone) -> Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = tz
        return cal.dateComponents([.day], from: cal.startOfDay(for: b), to: cal.startOfDay(for: a)).day ?? 0
    }

    /// `today 3 pm`, `tomorrow 3 pm`, `Thu 3 pm`; nil when started or 7+ local days away.
    public static func when(_ next: NextSail, now: Date, tz: TimeZone) -> String? {
        guard next.when > now else { return nil }
        let d = dayDiff(next.when, now, tz: tz)
        guard d < maxDays else { return nil }
        let day: String
        switch d {
        case 0: day = "today"
        case 1: day = "tomorrow"
        default:
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US")
            f.timeZone = tz
            f.dateFormat = "EEE"
            day = f.string(from: next.when)
        }
        return "\(day) \(clock(next.when, tz: tz))"
    }

    /// `Next sail Thu 3 pm · Point Hudson · 2 spots open` (web `formatNextSail`).
    public static func line(_ next: NextSail?, now: Date, tz: TimeZone) -> String? {
        guard let next, let w = when(next, now: now, tz: tz) else { return nil }
        let place = next.place.trimmingCharacters(in: .whitespacesAndNewlines)
        return ["Next sail \(w)", place, spots(next.spotsOpen)].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// The block's title: `Thu 3 pm · Point Hudson`.
    public static func title(_ next: NextSail, now: Date, tz: TimeZone) -> String? {
        guard let w = when(next, now: now, tz: tz) else { return nil }
        let place = next.place.trimmingCharacters(in: .whitespacesAndNewlines)
        let first = w.prefix(1).uppercased() + w.dropFirst()
        return [first, place].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    public static let blockLabel = "NEXT SAIL"
    public static let joinButton = "Text SAIL to join"
}

// MARK: - Client

/// One conditional GET of `/v1/sails/next`, cached 10 min with its ETag in the App Group directory
/// (`t2s-next.json`). Failures return the cached sail or nil: the forecast never waits on it.
public final class NextSailStore: @unchecked Sendable {
    public static let ttl: TimeInterval = 10 * 60
    public static let fileName = "t2s-next.json"

    struct Entry: Codable { var etag: String?; var body: Data?; var fetchedAt: Date }

    public let url: URL
    private let lock = NSLock()

    public init(directory: URL) {
        url = directory.appendingPathComponent(Self.fileName)
    }

    func load() -> Entry? {
        lock.lock(); defer { lock.unlock() }
        return (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode(Entry.self, from: $0) }
    }

    func save(_ e: Entry?) {
        lock.lock(); defer { lock.unlock() }
        guard let e else { try? FileManager.default.removeItem(at: url); return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(e).write(to: url, options: .atomic)
    }

    /// The cached sail, whatever its age.
    public var cached: NextSail? { load()?.body.flatMap { try? NextSail.decode($0) } }

    /// The next sail: from the cache within 10 min, else the network (304 keeps the cache, 204 clears it).
    public func fetch(client: WindClient, now: Date = .now) async -> NextSail? {
        let entry = load()
        if let entry, now.timeIntervalSince(entry.fetchedAt) < Self.ttl {
            return entry.body.flatMap { try? NextSail.decode($0) }
        }
        var request = URLRequest(url: client.baseURL.appendingPathComponent("v1/sails/next"))
        request.timeoutInterval = client.timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let tag = client.clientTag { request.setValue(tag, forHTTPHeaderField: WindClient.clientHeader) }
        if let etag = entry?.etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        guard let (data, response) = try? await client.session.data(for: request),
              let http = response as? HTTPURLResponse else {
            return entry?.body.flatMap { try? NextSail.decode($0) }
        }
        switch http.statusCode {
        case 200:
            guard let sail = try? NextSail.decode(data) else { return entry?.body.flatMap { try? NextSail.decode($0) } }
            save(Entry(etag: http.value(forHTTPHeaderField: "ETag"), body: data, fetchedAt: now))
            return sail
        case 304:
            var e = entry ?? Entry(etag: nil, body: nil, fetchedAt: now)
            e.fetchedAt = now
            save(e)
            return e.body.flatMap { try? NextSail.decode($0) }
        case 204, 404:
            save(Entry(etag: nil, body: nil, fetchedAt: now))
            return nil
        default:
            return entry?.body.flatMap { try? NextSail.decode($0) }
        }
    }
}

// MARK: - Fixtures

public enum NextSailFixture {
    /// `WW_NEXT_SAIL=none|thu|full|open|far` against the fixture clock (reference payload, Wed 21 Oct 2026).
    /// Fixture mode without the key reads `thu`.
    public static func sail(_ key: String?) -> NextSail? {
        let thu = ISO8601DateFormatter().date(from: "2026-10-22T22:00:00Z")! // Thu 22 Oct, 3 pm PDT
        let base = NextSail(when: thu, tz: "America/Los_Angeles", place: "Point Hudson", spotsOpen: 2,
                            windSummary: "Wind SW 9 g14 kt, flood til 6:40, sunset 6:08.", code: 7)
        switch key ?? "thu" {
        case "none": return nil
        case "full": var s = base; s.spotsOpen = 0; return s
        case "open": var s = base; s.spotsOpen = nil; return s
        case "far": var s = base; s.when = thu.addingTimeInterval(9 * 86_400); return s
        default: return base
        }
    }
}
