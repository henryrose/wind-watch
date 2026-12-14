import Foundation

// The phone's text2sail client (docs/capabilities/replays-share.md §4.3, §4.6): SMS-code sign-in, a bearer token
// in the keychain, upload / list / unshare. The base URL comes from Info.plist `WWT2SBase` (xcconfig `WW_T2S_BASE`,
// empty by default): with no base the client is unavailable and the app hides the link row entirely.

/// What the app shows for each failure (§6 slice 5 copy lives in `SailsCopy`).
public enum SailsError: Error, Equatable, Sendable {
    /// No network (`No connection. Try again when you're online.`).
    case offline
    /// 429, with `Retry-After` seconds (60 when absent).
    case rateLimited(retryAfter: Int)
    /// 400 `invalid_code`: wrong, expired, used or unknown (`That code didn't work.`).
    case invalidCode
    /// 400 `bad_phone`.
    case badPhone
    /// 401: the token was revoked or expired; the account is signed out.
    case signedOut
    /// 400 `invalid` (an upload or a name the server refused), with the first issue's message.
    case invalid(String?)
    /// 5xx, 507, 413, a body we can't read, or no base URL (`Sharing isn't available right now.`).
    case unavailable
}

/// `GET /api/v1/me`'s person.
public struct SailsPerson: Codable, Equatable, Sendable {
    public let id: String
    public var displayName: String
    public var needsName: Bool
    public var boat: String?
    public var sailNo: String?
    public var subscribed: Bool

    public init(id: String, displayName: String, needsName: Bool, boat: String? = nil, sailNo: String? = nil, subscribed: Bool = false) {
        self.id = id; self.displayName = displayName; self.needsName = needsName
        self.boat = boat; self.sailNo = sailNo; self.subscribed = subscribed
    }
}

/// What the keychain holds: the token and who it belongs to (the phone number shows on the menu row).
public struct SailsCredential: Codable, Equatable, Sendable {
    public var token: String
    public var phone: String
    public var expiresAt: Date?
    public var person: SailsPerson
}

/// One shared replay as `POST`/`GET /api/v1/replays` return it.
public struct SharedReplay: Codable, Equatable, Sendable {
    public let id: String
    public let url: String
    public let still: String?
    public let video: String?
    /// `pending` → `done` | `still` (no MP4) | `failed` (still only); the link works in every case.
    public let renderStatus: String
    public let sharedAt: Date?
}

/// The upload body (§4.3). The track goes as the phone holds it; text2sail recomputes the stats and the thumbnail.
public struct SailUpload: Encodable, Equatable, Sendable {
    public let clientId: String
    public let source: SailSummary.Source
    public let boat: String?
    public let no: String?
    public let start: String
    public let dur: Int
    public let tz: String
    public let venue: String
    public let pts: [[Double]]
    public let man: [SailTrack.Maneuver]?
    public let max: SailTrack.Top
    public let topBefore: Double
    public let wind: SailTrack.Wind?

    public static let maxVenue = 40

    public init(track: SailTrack, source: SailSummary.Source, clientId: String) {
        self.clientId = String(clientId.prefix(64))
        self.source = source
        self.boat = track.boat
        self.no = track.no
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        self.start = f.string(from: track.start)
        self.dur = Swift.max(60, Int(track.dur.rounded()))
        self.tz = track.tz
        let v = track.venue.trimmingCharacters(in: .whitespacesAndNewlines)
        self.venue = String((v.isEmpty ? "Sail" : v).prefix(Self.maxVenue))
        self.pts = track.pts
        self.man = track.man
        self.max = track.max
        self.topBefore = track.topBefore
        self.wind = track.wind
    }

    public init(summary: SailSummary, track: SailTrack) {
        self.init(track: track, source: summary.source, clientId: summary.clientId)
    }

    /// Sorted keys, so the body is the same bytes every time (tests snapshot it).
    public func encoded() throws -> Data {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return try e.encode(self)
    }
}

/// Phone numbers the way text2sail reads them (§4.2): digits only; 10 digits → `+1…`; 11 starting with 1 → `+…`;
/// otherwise `+` and 8–15 digits.
public enum SailsPhone {
    public static func e164(_ input: String) -> String? {
        let digits = input.filter(\.isASCII).filter(\.isNumber)
        if digits.count == 10 { return "+1" + digits }
        if digits.count == 11, digits.first == "1" { return "+" + digits }
        if input.trimmingCharacters(in: .whitespaces).hasPrefix("+"), (8...15).contains(digits.count) { return "+" + digits }
        return nil
    }

    /// `+13605550142` → `(360) 555-0142`; other countries as entered.
    public static func display(_ e164: String) -> String {
        let d = e164.filter(\.isNumber)
        guard e164.hasPrefix("+1"), d.count == 11 else { return e164 }
        let n = Array(d.dropFirst())
        return "(\(String(n[0..<3]))) \(String(n[3..<6]))-\(String(n[6..<10]))"
    }

    /// US formatting as the person types: `360` → `(360)`, `3605550` → `(360) 555-0`. A leading `+` or `1` is kept
    /// as typed (another country, or the long form).
    public static func formatAsTyped(_ input: String) -> String {
        let trimmed = input.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("+") { return "+" + trimmed.dropFirst().filter(\.isNumber) }
        var d = Array(trimmed.filter(\.isASCII).filter(\.isNumber))
        var prefix = ""
        if d.first == "1" { prefix = "1 "; d.removeFirst() }
        d = Array(d.prefix(10))
        let s = String(d)
        switch d.count {
        case 0: return prefix.trimmingCharacters(in: .whitespaces)
        case 1...3: return prefix + "(" + s + (d.count == 3 ? ")" : "")
        case 4...6: return prefix + "(\(String(d[0..<3]))) " + String(d[3...])
        default: return prefix + "(\(String(d[0..<3]))) \(String(d[3..<6]))-" + String(d[6...])
        }
    }
}

/// Where the token lives. `KeychainToken` on devices; `MemoryTokenStore` in tests and fixtures.
public protocol SailsTokenStore: Sendable {
    func read() -> SailsCredential?
    func write(_ credential: SailsCredential?) throws
}

public final class MemoryTokenStore: SailsTokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var value: SailsCredential?
    public init(_ value: SailsCredential? = nil) { self.value = value }
    public func read() -> SailsCredential? { lock.withLock { value } }
    public func write(_ credential: SailsCredential?) throws { lock.withLock { value = credential } }
}

public actor SailsClient {
    public nonisolated let baseURL: URL?
    public nonisolated var isAvailable: Bool { baseURL != nil }
    let session: URLSession
    public nonisolated let tokens: SailsTokenStore
    public static let timeout: TimeInterval = 20
    /// Uploads carry up to 512 KiB and the server renders the still before answering.
    public static let uploadTimeout: TimeInterval = 60

    public init(baseURL: URL?, tokens: SailsTokenStore, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.tokens = tokens
        self.session = session
    }

    /// `WWT2SBase` from Info.plist; empty, unexpanded or not https/http → nil (feature hidden).
    public static func baseURL(bundleInfo: [String: Any]) -> URL? {
        guard let raw = (bundleInfo["WWT2SBase"] as? String)?.trimmingCharacters(in: .whitespaces), !raw.isEmpty,
              !raw.contains("$("), let url = URL(string: raw), let scheme = url.scheme, ["https", "http"].contains(scheme),
              url.host() != nil else { return nil }
        return url
    }

    public nonisolated var credential: SailsCredential? { tokens.read() }

    // MARK: Auth

    /// Texts a code. Returns its lifetime in seconds.
    @discardableResult
    public func startSignIn(phone: String) async throws -> Int {
        guard let e164 = SailsPhone.e164(phone) else { throw SailsError.badPhone }
        struct Body: Encodable { let phone: String }
        struct Res: Decodable { let ttlSeconds: Int? }
        let (data, _) = try await send("POST", "api/v1/auth/start", json: try JSONEncoder().encode(Body(phone: e164)), auth: false)
        return (try? JSONDecoder().decode(Res.self, from: data))?.ttlSeconds ?? 600
    }

    /// Exchanges the code for a token, keeps it in the keychain and returns the person.
    public func verify(phone: String, code: String) async throws -> SailsPerson {
        guard let e164 = SailsPhone.e164(phone) else { throw SailsError.badPhone }
        struct Body: Encodable { let phone: String; let code: String }
        struct Res: Decodable { let token: String; let expiresAt: Date?; let person: SailsPerson }
        let digits = code.filter(\.isNumber)
        let (data, _) = try await send("POST", "api/v1/auth/verify", json: try JSONEncoder().encode(Body(phone: e164, code: digits)), auth: false)
        guard let res = try? Self.decoder.decode(Res.self, from: data) else { throw SailsError.unavailable }
        try tokens.write(SailsCredential(token: res.token, phone: e164, expiresAt: res.expiresAt, person: res.person))
        return res.person
    }

    public func me() async throws -> SailsPerson {
        let (data, _) = try await send("GET", "api/v1/me")
        return try remember(data)
    }

    /// `PATCH /me` with only the fields given (nil = unchanged).
    public func updateMe(name: String? = nil, boat: String? = nil, sailNo: String? = nil) async throws -> SailsPerson {
        struct Body: Encodable { let displayName: String?; let boat: String?; let sailNo: String? }
        let e = JSONEncoder()
        let (data, _) = try await send("PATCH", "api/v1/me", json: try e.encode(Body(displayName: name, boat: boat, sailNo: sailNo)))
        return try remember(data)
    }

    /// Best effort on the server; the token leaves the keychain whatever happens.
    public func signOut() async {
        if credential != nil { _ = try? await send("POST", "api/v1/auth/logout") }
        try? tokens.write(nil)
    }

    /// `DELETE /me`: tokens, replays, boat and sail number go. True when the person stays on the Text to Sail list
    /// (the server keeps the subscription; text STOP to leave).
    @discardableResult
    public func deleteAccount() async throws -> Bool {
        let (data, status) = try await send("DELETE", "api/v1/me")
        try? tokens.write(nil)
        struct Res: Decodable { let kept: String? }
        return status == 200 && (try? JSONDecoder().decode(Res.self, from: data))?.kept != nil
    }

    // MARK: Replays

    public func upload(_ upload: SailUpload) async throws -> SharedReplay {
        let (data, _) = try await send("POST", "api/v1/replays", json: try upload.encoded(), timeout: Self.uploadTimeout)
        guard let r = try? Self.decoder.decode(SharedReplay.self, from: data) else { throw SailsError.unavailable }
        return r
    }

    public func myReplays() async throws -> [SharedReplay] {
        struct Res: Decodable { let replays: [SharedReplay] }
        let (data, _) = try await send("GET", "api/v1/replays")
        guard let r = try? Self.decoder.decode(Res.self, from: data) else { throw SailsError.unavailable }
        return r.replays
    }

    /// 204, or 404 when it is already gone (someone else's id never reaches here).
    public func unshare(_ id: String) async throws {
        do { _ = try await send("DELETE", "api/v1/replays/\(id)") } catch SailsError.invalid(let m) where m == "not_found" { return }
    }

    // MARK: Public reads

    /// A shared replay's public detail through the Worker's nameless proxy (`<proxy>/v1/replays/<id>`; app-awareness
    /// §4.2). The URL is built from a validated id only (S1). 404 → `.invalid("not_found")`.
    public static func publicReplay(_ id: String, proxyBase: URL, session: URLSession = .shared) async throws -> SailTrack {
        guard id.wholeMatch(of: /^[A-HJ-NP-Z2-9]{4,8}$/) != nil else { throw SailsError.invalid("not_found") }
        var request = URLRequest(url: proxyBase.appending(path: "v1/replays/\(id)"))
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let data: Data, response: URLResponse
        do { (data, response) = try await session.data(for: request) } catch { throw SailsError.offline }
        guard let http = response as? HTTPURLResponse else { throw SailsError.unavailable }
        switch http.statusCode {
        case 200:
            guard let track = try? SailTrack.decode(data) else { throw SailsError.unavailable }
            return track
        case 404: throw SailsError.invalid("not_found")
        default: throw SailsError.unavailable
        }
    }

    /// `WWSailsProxyBase` (xcconfig `WW_SAILS_PROXY_BASE`, `https://wind.watch`); unset → `https://` + the
    /// `WWAPIBase` host's site, i.e. `wind.watch`.
    public static func proxyBase(bundleInfo: [String: Any]) -> URL {
        for key in ["WWSailsProxyBase", "WWAPIBase"] {
            if let raw = bundleInfo[key] as? String, !raw.isEmpty, !raw.contains("$("), let u = URL(string: raw),
               u.scheme == "https", u.host() != nil { return u }
        }
        return URL(string: "https://wind.watch")!
    }

    // MARK: Transport

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { dec in
            let s = try dec.singleValueContainer().decode(String.self)
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = f.date(from: s) { return date }
            f.formatOptions = [.withInternetDateTime]
            if let date = f.date(from: s) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: dec.codingPath, debugDescription: "not ISO 8601: \(s)"))
        }
        return d
    }()

    private func remember(_ data: Data) throws -> SailsPerson {
        guard let person = try? Self.decoder.decode(SailsPerson.self, from: data) else { throw SailsError.unavailable }
        if var c = credential { c.person = person; try? tokens.write(c) }
        return person
    }

    /// Sends one request and maps the status to `SailsError`. Returns the body and the status for 2xx.
    private func send(_ method: String, _ path: String, json: Data? = nil, auth: Bool = true,
                      timeout: TimeInterval = SailsClient.timeout) async throws -> (Data, Int) {
        guard let baseURL else { throw SailsError.unavailable }
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        request.timeoutInterval = timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let json {
            request.httpBody = json
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if auth {
            guard let token = credential?.token else { throw SailsError.signedOut }
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let e as URLError {
            switch e.code {
            case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotFindHost, .cannotConnectToHost,
                 .dataNotAllowed, .internationalRoamingOff:
                throw SailsError.offline
            default: throw SailsError.unavailable
            }
        }
        guard let http = response as? HTTPURLResponse else { throw SailsError.unavailable }
        let status = http.statusCode
        if (200..<300).contains(status) { return (data, status) }
        struct Err: Decodable { struct Issue: Decodable { let message: String? }; let error: String?; let issues: [Issue]? }
        let err = try? JSONDecoder().decode(Err.self, from: data)
        switch status {
        case 401:
            try? tokens.write(nil)
            throw SailsError.signedOut
        case 429:
            throw SailsError.rateLimited(retryAfter: http.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init) ?? 60)
        case 400 where err?.error == "invalid_code": throw SailsError.invalidCode
        case 400 where err?.error == "bad_phone": throw SailsError.badPhone
        case 400: throw SailsError.invalid(err?.issues?.first?.message)
        case 404: throw SailsError.invalid("not_found")
        default: throw SailsError.unavailable
        }
    }
}
