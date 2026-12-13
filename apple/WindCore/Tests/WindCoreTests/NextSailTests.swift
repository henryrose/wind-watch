import Foundation
import Testing
@testable import WindCore

/// text-to-sail-upcoming 2/2 (dossier §4): the sailable nudge and the next sail, against the fixtures the web tests
/// wrote (`fixtures/sailable-cases.json`, `fixtures/next-sail-lines.json`).
struct SailableWindowTests {
    struct Cases: Decodable {
        struct Set: Decodable { var kn: Int; var dir: Int? }
        struct Expect: Decodable { var from: Int; var to: Int; var lo: Int; var hi: Int; var text: String }
        struct Case: Decodable { var name: String; var now: String; var all: Set?; var set: [String: Set]?; var expect: Expect? }
        var cases: [Case]
    }

    static func cases() throws -> [Cases.Case] {
        let url = try #require(Bundle.module.url(forResource: "sailable-cases", withExtension: "json"))
        return try JSONDecoder().decode(Cases.self, from: Data(contentsOf: url)).cases
    }

    @Test func matchesTheWebOnEverySharedCase() throws {
        let cases = try Self.cases()
        #expect(cases.count >= 8)
        for c in cases {
            var f = try Fixture.forecast()
            if let all = c.all { for i in f.hours.indices { f.hours[i].kn = all.kn; if let d = all.dir { f.hours[i].dirFrom = d } } }
            for (k, v) in c.set ?? [:] {
                let i = try #require(Int(k))
                f.hours[i].kn = v.kn
                if let d = v.dir { f.hours[i].dirFrom = d }
            }
            let now = try #require(ISO8601DateFormatter().date(from: c.now))
            let w = SailableWindow.find(f, now: now)
            if let e = c.expect {
                #expect(w?.from == e.from, "\(c.name)")
                #expect(w?.to == e.to, "\(c.name)")
                #expect(w?.lo == e.lo, "\(c.name)")
                #expect(w?.hi == e.hi, "\(c.name)")
                #expect(w?.text == e.text, "\(c.name)")
            } else {
                #expect(w == nil, "\(c.name)")
            }
        }
    }
}

struct NextSailTests {
    struct Lines: Decodable {
        struct Case: Decodable { var name: String; var now: String; var tz: String; var next: AnyJSON?; var line: String? }
        var cases: [Case]
    }
    /// The `next` body kept as raw JSON so it is decoded by `NextSail.decode`, as from the wire.
    struct AnyJSON: Decodable {
        var data: Data
        init(from decoder: Decoder) throws {
            let v = try decoder.singleValueContainer().decode([String: Value].self)
            data = try JSONEncoder().encode(v)
        }
        enum Value: Codable {
            case s(String), n(Double), null
            init(from decoder: Decoder) throws {
                let c = try decoder.singleValueContainer()
                if c.decodeNil() { self = .null } else if let d = try? c.decode(Double.self) { self = .n(d) } else { self = .s(try c.decode(String.self)) }
            }
            func encode(to encoder: Encoder) throws {
                var c = encoder.singleValueContainer()
                switch self { case .s(let s): try c.encode(s); case .n(let d): try c.encode(d); case .null: try c.encodeNil() }
            }
        }
    }

    @Test func lineMatchesTheWebOnEverySharedCase() throws {
        let url = try #require(Bundle.module.url(forResource: "next-sail-lines", withExtension: "json"))
        let cases = try JSONDecoder().decode(Lines.self, from: Data(contentsOf: url)).cases
        #expect(cases.count >= 12)
        for c in cases {
            let now = try #require(ISO8601DateFormatter().date(from: c.now))
            let tz = try #require(TimeZone(identifier: c.tz))
            let next = try c.next.map { try NextSail.decode($0.data) }
            #expect(NextSailCopy.line(next, now: now, tz: tz) == c.line, "\(c.name)")
        }
    }

    @Test func decodesTheEndpointBody() throws {
        let body = #"{"when":"2026-12-13T22:30:00.000Z","tz":"America/Los_Angeles","place":"Boat Haven","spotsOpen":null,"windSummary":null,"code":7}"#
        let s = try NextSail.decode(Data(body.utf8))
        #expect(s.spotsOpen == nil)
        #expect(s.code == 7)
        #expect(s.joinBody == "SAIL J7")
        #expect(NextSailCopy.title(s, now: s.when.addingTimeInterval(-2 * 86_400), tz: Fixture.la) == "Sun 2:30 pm · Boat Haven")
        #expect(NextSailCopy.title(s, now: s.when.addingTimeInterval(-3600), tz: Fixture.la) == "Today 2:30 pm · Boat Haven")
        #expect(MenuSubtitle.textToSail(nextSail: NextSailCopy.when(s, now: s.when.addingTimeInterval(-2 * 86_400), tz: Fixture.la)) == "Next sail Sun 2:30 pm")
    }

    // MARK: Client (URLProtocol stub)

    final class Stub: URLProtocol, @unchecked Sendable {
        nonisolated(unsafe) static var responses: [(Int, [String: String], Data)] = []
        nonisolated(unsafe) static var requests: [URLRequest] = []
        nonisolated(unsafe) static var fail = false
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            Self.requests.append(request)
            if Self.fail || Self.responses.isEmpty {
                client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return
            }
            let (status, headers, data) = Self.responses.removeFirst()
            let r = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: headers)!
            client?.urlProtocol(self, didReceive: r, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        }
        override func stopLoading() {}
    }

    @Test func fetchCachesTenMinutesUsesTheETagAndFallsBackToTheCache() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Stub.self]
        let client = WindClient(baseURL: URL(string: "https://example.test")!, session: URLSession(configuration: config))
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("NextSailTests-\(UUID().uuidString)")
        let store = NextSailStore(directory: dir)
        let body = Data(#"{"when":"2026-12-13T22:30:00.000Z","tz":"America/Los_Angeles","place":"Boat Haven","spotsOpen":2,"windSummary":null,"code":7}"#.utf8)
        let t0 = Date(timeIntervalSince1970: 1_765_000_000)
        Stub.requests = []; Stub.fail = false
        Stub.responses = [(200, ["ETag": "\"a\""], body), (304, [:], Data()), (204, [:], Data())]

        #expect(try await store.fetch(client: client, now: t0)?.place == "Boat Haven")
        #expect(Stub.requests.last?.url?.path == "/v1/sails/next")
        // Within 10 min: no request.
        _ = await store.fetch(client: client, now: t0.addingTimeInterval(300))
        #expect(Stub.requests.count == 1)
        // After: conditional, 304 keeps it.
        #expect(await store.fetch(client: client, now: t0.addingTimeInterval(700))?.code == 7)
        #expect(Stub.requests.last?.value(forHTTPHeaderField: "If-None-Match") == "\"a\"")
        // 204: none.
        #expect(await store.fetch(client: client, now: t0.addingTimeInterval(1400)) == nil)
        // Offline later: whatever was cached (nothing now) — and with a cached sail, that sail.
        Stub.responses = [(200, ["ETag": "\"b\""], body)]
        _ = await store.fetch(client: client, now: t0.addingTimeInterval(2100))
        Stub.fail = true
        #expect(await store.fetch(client: client, now: t0.addingTimeInterval(2800))?.place == "Boat Haven")
    }
}
