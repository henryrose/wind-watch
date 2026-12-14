import Foundation
import Testing
@testable import WindCore

/// app-awareness slice 2 (§4.2, §5 S1): the allow-list, both hosts and the scheme.
struct AppLinkTests {
    static let accepted: [(String, AppLink)] = [
        ("https://wind.watch", .home),
        ("https://wind.watch/", .home),
        ("https://www.wind.watch/", .home),
        ("https://WIND.watch/", .home),
        ("https://wind.watch/?fixture=1&strip=1", .home),
        ("https://wind.watch/#hour-3", .home),
        ("https://wind.watch/l/48.0907,-122.7773", .location(lat: 48.0907, lon: -122.7773)),
        ("https://wind.watch/l/48.0907,-122.7773/", .location(lat: 48.0907, lon: -122.7773)),
        ("https://www.wind.watch/l/48.09071,-122.77729", .location(lat: 48.0907, lon: -122.7773)),
        ("https://wind.watch/l/-33.9,151", .location(lat: -33.9, lon: 151)),
        ("https://wind.watch/l/90,-180", .location(lat: 90, lon: -180)),
        ("https://wind.watch/l/48.1,-122.7?lat=1&lon=2", .location(lat: 48.1, lon: -122.7)),
        ("https://wind.watch/r/7Q2K", .replay(id: "7Q2K")),
        ("https://wind.watch/r/7Q2K/", .replay(id: "7Q2K")),
        ("https://www.wind.watch/r/ABCD2345", .replay(id: "ABCD2345")),
        ("https://wind.watch/r/7Q2K?utm_source=sms", .replay(id: "7Q2K")),
        ("windwatch://", .home),
        ("windwatch:///", .home),
        ("windwatch://r/7Q2K", .replay(id: "7Q2K")),
        ("windwatch:///r/7Q2K", .replay(id: "7Q2K")),
        ("windwatch://l/48.0907,-122.7773", .location(lat: 48.0907, lon: -122.7773)),
        ("WINDWATCH://r/7Q2K", .replay(id: "7Q2K")),
    ]

    static let rejected: [String] = [
        "http://wind.watch/",
        "https://evil.wind.watch/",
        "https://wind.watch.evil.com/r/7Q2K",
        "https://example.com/r/7Q2K",
        "https://wind.watch:8443/r/7Q2K",
        "https://user@wind.watch/r/7Q2K",
        "https://wind.watch/replays",
        "https://wind.watch/replays/",
        "https://wind.watch/text2sail/",
        "https://wind.watch/compare.html",
        "https://wind.watch/r/7q2k",
        "https://wind.watch/r/7Q2",
        "https://wind.watch/r/7Q2KABCDE",
        "https://wind.watch/r/7Q2I",
        "https://wind.watch/r/7Q2O",
        "https://wind.watch/r/7Q2K/extra",
        "https://wind.watch/r/../x",
        "https://wind.watch/r/..",
        "https://wind.watch/r/7Q%2F2K",
        "https://wind.watch/r%2F7Q2K",
        "https://wind.watch/r",
        "https://wind.watch/l/48,-122,5",
        "https://wind.watch/l/91,0",
        "https://wind.watch/l/0,181",
        "https://wind.watch/l/48.123456,-122.7",
        "https://wind.watch/l/48.1;-122.7",
        "https://wind.watch/l/abc,def",
        "https://wind.watch/l/",
        "https://wind.watch/o/ABCD",
        "windwatch://replays/7Q2K",
        "windwatch://r/7Q2K/extra",
        "ftp://wind.watch/r/7Q2K",
        "javascript:alert(1)",
    ]

    @Test(arguments: accepted.indices)
    func accepts(_ i: Int) throws {
        let (s, want) = Self.accepted[i]
        #expect(AppLink.parse(try #require(URL(string: s))) == want, "\(s)")
    }

    @Test(arguments: rejected)
    func rejects(_ s: String) {
        guard let url = URL(string: s) else { return } // not even a URL: nothing reaches the parser
        #expect(AppLink.parse(url) == nil, "\(s)")
    }

    @Test func tableIsBigEnough() {
        #expect(Self.accepted.count + Self.rejected.count >= 20)
    }

    @Test func coordinatesRoundToFourPlaces() {
        #expect(AppLink.parse(URL(string: "https://wind.watch/l/48.09075,-122.77725")!) == .location(lat: 48.0908, lon: -122.7773))
    }

    @Test func distanceIsHaversineMetres() {
        let pt = SavedLocation(name: "PT", lat: 48.1, lon: -122.75, tz: "America/Los_Angeles")
        #expect(pt.distance(to: 48.1, lon: -122.75) == 0)
        // 0.001° of latitude ≈ 111 m.
        #expect(abs(pt.distance(to: 48.101, lon: -122.75) - 111.2) < 0.5)
        // Port Townsend → Seattle ≈ 55 km.
        let d = pt.distance(to: 47.6062, lon: -122.3321)
        #expect(d > 60_000 && d < 66_000)
        #expect(pt.distance(to: 48.1015, lon: -122.7520) < 300)
    }

    @Test func proxyBaseFallsBackToWindWatch() {
        #expect(SailsClient.proxyBase(bundleInfo: [:]).absoluteString == "https://wind.watch")
        #expect(SailsClient.proxyBase(bundleInfo: ["WWSailsProxyBase": "https://proxy.example"]).host() == "proxy.example")
        #expect(SailsClient.proxyBase(bundleInfo: ["WWSailsProxyBase": "$(WW_SAILS_PROXY_BASE)"]).host() == "wind.watch")
    }

    @Test func publicReplayReadsTheProxyDetail() async throws {
        let detail = try Data(contentsOf: try #require(Bundle.module.url(forResource: "sail-7Q2K", withExtension: "json")))
        StubURLProtocol.register(host: "proxy.applink.test") { req in
            req.url?.path() == "/v1/replays/7Q2K" ? .init(status: 200, body: detail) : .init(status: 404)
        }
        let base = URL(string: "https://proxy.applink.test")!
        let t = try await SailsClient.publicReplay("7Q2K", proxyBase: base, session: Stub.session())
        #expect(t.id == "7Q2K" && t.pts.count > 1000)
        await #expect(throws: SailsError.invalid("not_found")) { _ = try await SailsClient.publicReplay("ZZZZ", proxyBase: base, session: Stub.session()) }
        // Never built from anything but a valid id.
        await #expect(throws: SailsError.invalid("not_found")) { _ = try await SailsClient.publicReplay("../x", proxyBase: base, session: Stub.session()) }
        #expect(StubURLProtocol.requests(host: "proxy.applink.test").count == 2)
    }
}
