import Foundation
import Testing
@testable import WindCore

/// replays-share slice 5 (§4.6): the text2sail client, the keychain token and the account's states.
@Suite(.serialized)
struct SailsClientTests {
    static func session() -> URLSession {
        let c = URLSessionConfiguration.ephemeral
        c.protocolClasses = [StubURLProtocol.self]
        return URLSession(configuration: c)
    }

    static func json(_ s: String) -> Data { Data(s.utf8) }
    static let personJSON = #"{"id":"p1","displayName":"henry","needsName":false,"boat":"ILCA 7","sailNo":"212946","subscribed":true}"#
    static let credential = SailsCredential(token: "t2s_abc", phone: "+13605550142", expiresAt: nil,
                                            person: SailsPerson(id: "p1", displayName: "henry", needsName: false))

    static func client(host: String, tokens: SailsTokenStore = MemoryTokenStore(credential),
                       _ handler: @escaping @Sendable (URLRequest) -> StubURLProtocol.Response) -> SailsClient {
        StubURLProtocol.register(host: host, handler)
        return SailsClient(baseURL: URL(string: "https://\(host)")!, tokens: tokens, session: session())
    }

    // MARK: Upload body

    @Test func uploadEncodesTheDossierShape() throws {
        let track = try SailTrack.load(fixture: "sail-7Q2K")
        let u = SailUpload(track: track, source: .watch, clientId: "C0FFEE")
        let data = try u.encoded()
        let obj = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(obj.keys) == ["clientId", "source", "boat", "no", "start", "dur", "tz", "venue", "pts", "man", "max", "topBefore", "wind"])
        #expect(obj["clientId"] as? String == "C0FFEE")
        #expect(obj["source"] as? String == "watch")
        #expect(obj["boat"] as? String == "ILCA 7")
        #expect(obj["no"] as? String == "212946")
        #expect(obj["start"] as? String == "2026-12-05T19:04:09Z")
        #expect(obj["dur"] as? Int == Int(track.dur.rounded()))
        #expect(obj["tz"] as? String == "America/Los_Angeles")
        #expect(obj["venue"] as? String == "Port Townsend Bay")
        #expect(obj["topBefore"] as? Double == 4.5)
        let pts = try #require(obj["pts"] as? [[Double]])
        #expect(pts.count == track.pts.count && pts.allSatisfy { $0.count == 6 })
        #expect(pts.first == track.pts.first)
        let max = try #require(obj["max"] as? [String: Double])
        #expect(max == ["t": track.max.t, "kt": track.max.kt])
        let man = try #require(obj["man"] as? [[String: Any]])
        #expect(man.first?["type"] as? String == "tack")
        let wind = try #require(obj["wind"] as? [String: Any])
        #expect(Set(wind.keys).isSuperset(of: ["dir", "lo", "hi"]))
        // Sorted keys: the same bytes every time, and no `stats`, `id`, `user`, `shore` or `lat0`.
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.hasPrefix(#"{"boat":"ILCA 7","clientId":"C0FFEE","dur":"#))
        #expect(try u.encoded() == data)
        for k in ["\"stats\"", "\"user\"", "\"shore\"", "\"lat0\"", "\"id\""] { #expect(!text.contains(k)) }
    }

    @Test func uploadCapsVenueAndDuration() throws {
        var track = try SailTrack.load(fixture: "sail-7Q2K")
        track.venue = String(repeating: "x", count: 60)
        let u = SailUpload(track: track, source: .gpx, clientId: String(repeating: "a", count: 80))
        #expect(u.venue.count == 40)
        #expect(u.clientId.count == 64)
        #expect(u.source == .gpx)
    }

    // MARK: Errors

    @Test func rateLimitedCarriesRetryAfter() async {
        let c = Self.client(host: "rl.test") { _ in .init(status: 429, headers: ["Retry-After": "60"], body: Self.json(#"{"error":"rate_limited"}"#)) }
        await #expect(throws: SailsError.rateLimited(retryAfter: 60)) { try await c.startSignIn(phone: "360-555-0142") }
        let d = Self.client(host: "rl2.test") { _ in .init(status: 429, body: Self.json(#"{"error":"rate_limited"}"#)) }
        await #expect(throws: SailsError.rateLimited(retryAfter: 60)) { try await d.startSignIn(phone: "3605550142") }
    }

    @Test func invalidCodeMapsAndKeepsNoToken() async {
        let tokens = MemoryTokenStore()
        let c = Self.client(host: "code.test", tokens: tokens) { _ in .init(status: 400, body: Self.json(#"{"error":"invalid_code"}"#)) }
        await #expect(throws: SailsError.invalidCode) { _ = try await c.verify(phone: "(360) 555-0142", code: "111111") }
        #expect(tokens.read() == nil)
    }

    @Test func serverErrorsAreUnavailableAndOfflineIsOffline() async {
        let c = Self.client(host: "down.test") { _ in .init(status: 503) }
        await #expect(throws: SailsError.unavailable) { _ = try await c.myReplays() }
        // Not registered with the stub: `.invalid` never resolves, as with no network.
        let o = SailsClient(baseURL: URL(string: "https://nowhere.invalid")!, tokens: MemoryTokenStore(Self.credential), session: Self.session())
        await #expect(throws: SailsError.offline) { _ = try await o.me() }
        let n = SailsClient(baseURL: nil, tokens: MemoryTokenStore(Self.credential))
        await #expect(throws: SailsError.unavailable) { _ = try await n.me() }
    }

    @Test func unauthorizedSignsOut() async {
        let tokens = MemoryTokenStore(Self.credential)
        let c = Self.client(host: "401.test", tokens: tokens) { _ in .init(status: 401, body: Self.json(#"{"error":"unauthorized"}"#)) }
        await #expect(throws: SailsError.signedOut) { _ = try await c.me() }
        #expect(tokens.read() == nil)
        // No token: nothing is sent.
        await #expect(throws: SailsError.signedOut) { _ = try await c.myReplays() }
        #expect(StubURLProtocol.requests(host: "401.test").count == 1)
    }

    // MARK: Availability

    @MainActor @Test func emptyBaseIsUnavailable() {
        #expect(SailsClient.baseURL(bundleInfo: [:]) == nil)
        #expect(SailsClient.baseURL(bundleInfo: ["WWT2SBase": ""]) == nil)
        #expect(SailsClient.baseURL(bundleInfo: ["WWT2SBase": "$(WW_T2S_BASE)"]) == nil)
        #expect(SailsClient.baseURL(bundleInfo: ["WWT2SBase": "not a url"]) == nil)
        #expect(SailsClient.baseURL(bundleInfo: ["WWT2SBase": "https://t2s.example"])?.host() == "t2s.example")
        #expect(!SailsClient(baseURL: nil, tokens: MemoryTokenStore()).isAvailable)
        let a = SailsAccount.make(bundleInfo: ["WWT2SBase": ""], environment: [:])
        #expect(!a.isAvailable)
        #expect(SailsAccount.make(bundleInfo: [:], environment: ["WW_SAILS_ACCOUNT": "none"]).isAvailable)
    }

    // MARK: Requests

    @Test func verifyStoresTheTokenAndBearerFollows() async throws {
        let tokens = MemoryTokenStore()
        let c = Self.client(host: "flow.test", tokens: tokens) { req in
            switch req.url?.path() {
            case "/api/v1/auth/start": .init(status: 200, body: Self.json(#"{"ok":true,"ttlSeconds":600}"#))
            case "/api/v1/auth/verify":
                .init(status: 200, body: Self.json(#"{"token":"t2s_xyz","expiresAt":"2027-06-10T18:00:00.000Z","person":\#(Self.personJSON)}"#))
            case "/api/v1/replays" where req.httpMethod == "POST":
                .init(status: 201, body: Self.json(#"{"id":"7Q2K","url":"https://wind.watch/r/7Q2K","still":"https://wind.watch/v1/replays/7Q2K/still.png?v=1","video":null,"renderStatus":"pending","sharedAt":"2026-12-12T20:00:00Z"}"#))
            case "/api/v1/replays/7Q2K": .init(status: 204)
            case "/api/v1/auth/logout": .init(status: 204)
            default: .init(status: 404)
            }
        }
        #expect(try await c.startSignIn(phone: "360-555-0142") == 600)
        let p = try await c.verify(phone: "360-555-0142", code: "482 913")
        #expect(p.displayName == "henry" && p.subscribed)
        #expect(tokens.read()?.token == "t2s_xyz")
        #expect(tokens.read()?.phone == "+13605550142")

        let r = try await c.upload(SailUpload(track: try SailTrack.load(fixture: "sail-7Q2K"), source: .watch, clientId: "c1"))
        #expect(r.id == "7Q2K" && r.url == "https://wind.watch/r/7Q2K" && r.video == nil)
        try await c.unshare("7Q2K")
        await c.signOut()
        #expect(tokens.read() == nil)

        let reqs = StubURLProtocol.requests(host: "flow.test")
        #expect(reqs.map { $0.url!.path() } == ["/api/v1/auth/start", "/api/v1/auth/verify", "/api/v1/replays", "/api/v1/replays/7Q2K", "/api/v1/auth/logout"])
        #expect(reqs[0].value(forHTTPHeaderField: "Authorization") == nil)
        #expect(reqs[2].value(forHTTPHeaderField: "Authorization") == "Bearer t2s_xyz")
        #expect(reqs[2].value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(reqs[3].httpMethod == "DELETE")
    }

    @Test func unshareOfAGoneReplayIsFine() async throws {
        let c = Self.client(host: "gone.test") { _ in .init(status: 404, body: Self.json(#"{"error":"not_found"}"#)) }
        try await c.unshare("ZZZZ")
    }

    @Test func deleteAccountReportsAKeptSubscription() async throws {
        let tokens = MemoryTokenStore(Self.credential)
        let c = Self.client(host: "del.test", tokens: tokens) { _ in
            .init(status: 200, body: Self.json(#"{"kept":"subscription","hint":"Text STOP to leave the list"}"#))
        }
        #expect(try await c.deleteAccount())
        #expect(tokens.read() == nil)
        let d = Self.client(host: "del2.test") { _ in .init(status: 204) }
        #expect(try await d.deleteAccount() == false)
    }

    // MARK: Phone numbers

    @Test func phoneNumbersNormaliseLikeTheServer() {
        #expect(SailsPhone.e164("360-555-0142") == "+13605550142")
        #expect(SailsPhone.e164("(360) 555-0142") == "+13605550142")
        #expect(SailsPhone.e164("1 360 555 0142") == "+13605550142")
        #expect(SailsPhone.e164("+44 7700 900123") == "+447700900123")
        #expect(SailsPhone.e164("555-0142") == nil)
        #expect(SailsPhone.e164("") == nil)
        #expect(SailsPhone.display("+13605550142") == "(360) 555-0142")
        #expect(SailsPhone.display("+447700900123") == "+447700900123")
        #expect(SailsPhone.formatAsTyped("360") == "(360)")
        #expect(SailsPhone.formatAsTyped("36055") == "(360) 55")
        #expect(SailsPhone.formatAsTyped("3605550142") == "(360) 555-0142")
        #expect(SailsPhone.formatAsTyped("36055501429") == "(360) 555-0142")
        #expect(SailsPhone.formatAsTyped("13605550142") == "1 (360) 555-0142")
        #expect(SailsPhone.formatAsTyped("+44 7700") == "+447700")
        #expect(SailsCopy.codeLead("+13605550142") == "Enter the 6-digit code we texted to (360) 555-0142.")
        #expect(SailsCopy.linkText("https://wind.watch/r/7Q2K") == "wind.watch/r/7Q2K")
    }

    // MARK: Keychain

    @Test func keychainRoundTrip() throws {
        let k = KeychainToken(service: "windwatch.tests.\(UUID().uuidString).sails")
        do { try k.write(Self.credential) } catch {
            // No usable keychain (a CI runner without a login keychain): nothing to test here.
            return
        }
        #expect(k.read() == Self.credential)
        var c = Self.credential
        c.token = "t2s_new"
        try k.write(c)
        #expect(k.read()?.token == "t2s_new")
        try k.write(nil)
        #expect(k.read() == nil)
    }

    // MARK: Account

    @MainActor @Test func accountGoesFromSignedOutThroughNameToSignedOut() async throws {
        let tokens = MemoryTokenStore()
        StubURLProtocol.register(host: "acct.test") { req in
            switch (req.httpMethod, req.url?.path()) {
            case ("POST", "/api/v1/auth/start"): .init(status: 200, body: Self.json(#"{"ok":true,"ttlSeconds":600}"#))
            case ("POST", "/api/v1/auth/verify"):
                .init(status: 200, body: Self.json(#"{"token":"t2s_new","expiresAt":"2027-06-10T18:00:00Z","person":{"id":"p2","displayName":"","needsName":true,"boat":null,"sailNo":null,"subscribed":false}}"#))
            case ("PATCH", "/api/v1/me"):
                .init(status: 200, body: Self.json(#"{"id":"p2","displayName":"Ana","needsName":false,"boat":null,"sailNo":null,"subscribed":false}"#))
            case ("POST", "/api/v1/replays"):
                .init(status: 201, body: Self.json(#"{"id":"AB3D","url":"https://wind.watch/r/AB3D","still":null,"video":null,"renderStatus":"pending","sharedAt":"2026-12-14T20:00:00Z"}"#))
            case ("DELETE", "/api/v1/replays/AB3D"): .init(status: 204)
            case ("GET", "/api/v1/me"): .init(status: 401)
            default: .init(status: 404)
            }
        }
        let client = SailsClient(baseURL: URL(string: "https://acct.test")!, tokens: tokens, session: Self.session())
        let account = SailsAccount(client: client)
        account.load()
        #expect(account.state == .signedOut && account.isAvailable)

        try await account.startSignIn(phone: "360 555 0199")
        try await account.verify(phone: "360 555 0199", code: "123456")
        #expect(account.isSignedIn && account.needsName)
        #expect(account.phoneDisplay == "(360) 555-0199")

        await #expect(throws: SailsError.invalid(SailsCopy.nameRule)) { try await account.setName("A") }
        try await account.setName("  Ana ")
        #expect(account.person?.displayName == "Ana" && !account.needsName)
        #expect(tokens.read()?.person.displayName == "Ana")

        // Share and unshare keep the link with the sail.
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("SailsAccount-\(UUID().uuidString)")
        let library = SailLibrary(store: SailStore(directory: dir))
        let row = try await library.importSail(try SailTrack.load(fixture: "sail-7Q2K"), thumbnail: { _ in Data() }).summary
        try await account.share(row, library: library)
        #expect(library.summary(row.id)?.sharedId == "AB3D")
        #expect(library.summary(row.id)?.sharedURL == "https://wind.watch/r/AB3D")
        try await account.unshare(try #require(library.summary(row.id)), library: library)
        #expect(library.summary(row.id)?.sharedId == nil && library.summary(row.id)?.sharedURL == nil)

        // A revoked token (401 on /me) signs out.
        await account.refresh()
        #expect(account.state == .signedOut)
        #expect(tokens.read() == nil)

        // A fresh account reads the keychain.
        try tokens.write(Self.credential)
        let again = SailsAccount(client: client)
        again.load()
        #expect(again.person?.displayName == "henry")
        await again.signOut()
        #expect(again.state == .signedOut && tokens.read() == nil)
    }

    @MainActor @Test func fixtureAccounts() async throws {
        let signedIn = SailsAccount.make(bundleInfo: [:], environment: ["WW_SAILS_ACCOUNT": "signedin"])
        #expect(signedIn.phoneDisplay == "(360) 555-0142" && !signedIn.needsName)
        let none = SailsAccount.make(bundleInfo: [:], environment: ["WW_SAILS_ACCOUNT": "none"])
        #expect(!none.isSignedIn)
        await #expect(throws: SailsError.invalidCode) { try await none.verify(phone: "3605550142", code: "000000") }
        let needs = SailsAccount.make(bundleInfo: [:], environment: ["WW_SAILS_ACCOUNT": "needsname"])
        try await needs.verify(phone: "3605550142", code: "123456")
        #expect(needs.needsName)
        let atName = SailsAccount.make(bundleInfo: [:], environment: ["WW_SAILS_ACCOUNT": "needsname", "WW_SIGNIN_STEP": "name"])
        #expect(atName.needsName)
    }

    @MainActor @Test func deletingTheAccountForgetsEveryLink() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("SailsDelete-\(UUID().uuidString)")
        let library = SailLibrary(store: SailStore(directory: dir))
        let row = try await library.importSail(try SailTrack.load(fixture: "sail-7Q2K"), thumbnail: { _ in Data() }).summary
        try await library.setShared(row.id, sharedId: "7Q2K", url: "https://wind.watch/r/7Q2K")
        let account = SailsAccount.make(bundleInfo: [:], environment: ["WW_SAILS_ACCOUNT": "signedin"])
        try await account.deleteAccount(library: library)
        #expect(!account.isSignedIn)
        #expect(library.summary(row.id)?.sharedId == nil)
        // The index written before slice 5 (no sharedURL) still decodes.
        let old = #"[{"id":"a","clientId":"c","start":"2026-12-05T19:04:09Z","tz":"UTC","dur":60,"nm":1,"top":2,"mins":1,"venue":"v","source":"gpx","thumb":"t.png","bytes":1}]"#
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        #expect(try d.decode([SailSummary].self, from: Data(old.utf8)).first?.sharedURL == nil)
    }
}
