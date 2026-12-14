import Foundation

/// An inbound link the app accepts (docs/capabilities/app-awareness.md §4.2, §5 S1): `https://wind.watch/`,
/// `/l/<lat>,<lon>` and `/r/<id>` (also `www.wind.watch`), or the same paths on the `windwatch://` scheme
/// (`windwatch://r/7Q2K`). Everything else is nil. Query strings and fragments are ignored entirely.
public enum AppLink: Equatable, Sendable {
    case home
    case location(lat: Double, lon: Double)
    case replay(id: String)

    public static let hosts: Set<String> = ["wind.watch", "www.wind.watch"]
    public static let scheme = "windwatch"

    public static func parse(_ url: URL) -> AppLink? {
        guard let scheme = url.scheme?.lowercased() else { return nil }
        var parts: [String]
        switch scheme {
        case "https":
            guard let host = url.host(percentEncoded: true)?.lowercased(), hosts.contains(host),
                  url.port == nil, url.user() == nil else { return nil }
            parts = split(url.path(percentEncoded: true))
        case Self.scheme:
            // `windwatch://r/7Q2K`: the first component arrives as the host.
            parts = split(url.path(percentEncoded: true))
            if let host = url.host(percentEncoded: true), !host.isEmpty { parts.insert(host, at: 0) }
        default:
            return nil
        }
        // No encoded characters, no dot segments: one of three literal shapes or nothing.
        guard parts.allSatisfy({ !$0.contains("%") && $0 != "." && $0 != ".." }) else { return nil }
        switch parts.count {
        case 0: return .home
        case 2 where parts[0] == "l": return location(parts[1])
        case 2 where parts[0] == "r": return replay(parts[1])
        default: return nil
        }
    }

    private static func split(_ path: String) -> [String] {
        path.split(separator: "/", omittingEmptySubsequences: true).map(String.init)
    }

    static func location(_ s: String) -> AppLink? {
        guard let m = s.wholeMatch(of: /(-?\d{1,2}(?:\.\d{1,5})?),(-?\d{1,3}(?:\.\d{1,5})?)/), let lat = Double(m.1), let lon = Double(m.2),
              lat.isFinite, lon.isFinite, (-90...90).contains(lat), (-180...180).contains(lon) else { return nil }
        func r4(_ v: Double) -> Double { (v * 10_000).rounded() / 10_000 }
        return .location(lat: r4(lat), lon: r4(lon))
    }

    static func replay(_ s: String) -> AppLink? {
        s.wholeMatch(of: /[A-HJ-NP-Z2-9]{4,8}/) == nil ? nil : .replay(id: s)
    }
}

extension SavedLocation {
    /// Metres to a point (haversine, mean Earth radius).
    public func distance(to lat: Double, lon: Double) -> Double {
        let r = 6_371_008.8, rad = Double.pi / 180
        let dLat = (lat - self.lat) * rad, dLon = (lon - self.lon) * rad
        let a = sin(dLat / 2) * sin(dLat / 2) + cos(self.lat * rad) * cos(lat * rad) * sin(dLon / 2) * sin(dLon / 2)
        return 2 * r * asin(min(1, a.squareRoot()))
    }
}
