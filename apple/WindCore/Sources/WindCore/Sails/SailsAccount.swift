import Foundation
import Observation

/// The sails account for SwiftUI (replays-share §4.6): signed out, or signed in as a text2sail person, with the
/// actions the link row, the sign-in sheet and the menu call. It lives in WindCore (not `apple/Shared/`) so
/// `swift test` covers its states.
///
/// Fixtures: `WW_SAILS_ACCOUNT=none|signedin|needsname` runs it without a network (sign-in accepts any code but
/// `000000`, a share answers `7Q2K` after a moment). Without that and without `WWT2SBase` it is unavailable, and
/// the link row isn't drawn at all.
@MainActor @Observable
public final class SailsAccount {
    public enum State: Equatable, Sendable {
        case signedOut
        case signedIn(SailsPerson, phone: String)
    }

    public private(set) var state: State = .signedOut
    @ObservationIgnored public let client: SailsClient?
    @ObservationIgnored let fixture: Bool

    public init(client: SailsClient?, fixture: Bool = false) {
        self.client = client
        self.fixture = fixture
    }

    /// False when the build has no text2sail base URL: the feature is hidden, not disabled.
    public var isAvailable: Bool { fixture || client?.isAvailable == true }
    public var person: SailsPerson? { if case .signedIn(let p, _) = state { p } else { nil } }
    public var phone: String? { if case .signedIn(_, let ph) = state { ph } else { nil } }
    public var isSignedIn: Bool { person != nil }
    public var needsName: Bool { person?.needsName == true }

    /// `Sails account · (360) 555-0142`'s number.
    public var phoneDisplay: String? { phone.map(SailsPhone.display) }

    /// Reads the keychain (no network).
    public func load() {
        guard !fixture, let c = client?.credential else { return }
        state = .signedIn(c.person, phone: c.phone)
    }

    /// Refreshes the person from `GET /me` (a rename elsewhere, a revoked token); offline keeps what we have.
    public func refresh() async {
        guard !fixture, let client, client.credential != nil else { return }
        do {
            let p = try await client.me()
            if let phone { state = .signedIn(p, phone: phone) }
        } catch SailsError.signedOut {
            state = .signedOut
        } catch {}
    }

    // MARK: Sign in

    public func startSignIn(phone: String) async throws {
        guard SailsPhone.e164(phone) != nil else { throw SailsError.badPhone }
        if fixture { try await Task.sleep(for: .milliseconds(300)); return }
        guard let client else { throw SailsError.unavailable }
        try await client.startSignIn(phone: phone)
    }

    /// Signs in. Afterwards `needsName` says whether the name step follows.
    public func verify(phone: String, code: String) async throws {
        guard let e164 = SailsPhone.e164(phone) else { throw SailsError.badPhone }
        if fixture {
            try await Task.sleep(for: .milliseconds(300))
            if code == "000000" { throw SailsError.invalidCode }
            state = .signedIn(Self.fixturePerson(needsName: fixtureNeedsName), phone: e164)
            return
        }
        guard let client else { throw SailsError.unavailable }
        let p = try await client.verify(phone: phone, code: code)
        state = .signedIn(p, phone: e164)
    }
    @ObservationIgnored var fixtureNeedsName = false

    /// The name step (2–30 characters; text2sail's `validateName` has the last word).
    public func setName(_ name: String) async throws {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard SailsCopy.nameRange.contains(n.count) else { throw SailsError.invalid(SailsCopy.nameRule) }
        guard let phone, var p = person else { throw SailsError.signedOut }
        if fixture {
            p.displayName = n; p.needsName = false
            state = .signedIn(p, phone: phone)
            return
        }
        guard let client else { throw SailsError.unavailable }
        let updated = try await guarded { try await client.updateMe(name: n) }
        state = .signedIn(updated, phone: phone)
    }

    public func signOut() async {
        if !fixture { await client?.signOut() }
        state = .signedOut
    }

    /// Deletes the account and forgets every link on this phone. True when a Text to Sail subscription stays.
    @discardableResult
    public func deleteAccount(library: SailLibrary?) async throws -> Bool {
        var kept = false
        if !fixture {
            guard let client else { throw SailsError.unavailable }
            kept = try await guarded { try await client.deleteAccount() }
        }
        state = .signedOut
        try? await library?.clearShared()
        return kept
    }

    // MARK: Links

    /// Uploads the sail and keeps its link with it.
    @discardableResult
    public func share(_ summary: SailSummary, library: SailLibrary) async throws -> SharedReplay {
        if fixture {
            try await Task.sleep(for: .milliseconds(1200))
            let r = SharedReplay(id: "7Q2K", url: "https://wind.watch/r/7Q2K", still: nil, video: nil, renderStatus: "pending", sharedAt: Date())
            try await library.setShared(summary.id, sharedId: r.id, url: r.url)
            return r
        }
        guard let client else { throw SailsError.unavailable }
        guard let track = await library.store.track(summary.id) else { throw SailsError.invalid(nil) }
        let r = try await guarded { try await client.upload(SailUpload(summary: summary, track: track)) }
        try await library.setShared(summary.id, sharedId: r.id, url: r.url)
        return r
    }

    /// Removes the page and the listing; the sail stays on the phone.
    public func unshare(_ summary: SailSummary, library: SailLibrary) async throws {
        if let shared = summary.sharedId, !fixture {
            guard let client else { throw SailsError.unavailable }
            try await guarded { try await client.unshare(shared) }
        }
        try await library.setShared(summary.id, sharedId: nil, url: nil)
    }

    /// A 401 anywhere signs the account out before the error reaches the screen.
    private func guarded<T: Sendable>(_ body: () async throws -> T) async throws -> T {
        do { return try await body() } catch SailsError.signedOut {
            state = .signedOut
            throw SailsError.signedOut
        }
    }

    // MARK: Making one

    /// The app's account: the keychain client when `WWT2SBase` is set; a fixture with `WW_SAILS_ACCOUNT`.
    public static func make(bundleInfo: [String: Any], environment: [String: String] = ProcessInfo.processInfo.environment) -> SailsAccount {
        if let key = environment["WW_SAILS_ACCOUNT"] {
            let a = SailsAccount(client: nil, fixture: true)
            switch key {
            case "signedin": a.state = .signedIn(fixturePerson(needsName: false), phone: fixturePhone)
            case "needsname":
                a.fixtureNeedsName = true
                if environment["WW_SIGNIN_STEP"] == "name" { a.state = .signedIn(fixturePerson(needsName: true), phone: fixturePhone) }
            default: break
            }
            return a
        }
        let base = SailsClient.baseURL(bundleInfo: bundleInfo)
        let client = base.map { SailsClient(baseURL: $0, tokens: KeychainToken.forApp()) }
        let a = SailsAccount(client: client)
        a.load()
        return a
    }

    public static let fixturePhone = "+13605550142"
    static func fixturePerson(needsName: Bool) -> SailsPerson {
        SailsPerson(id: "fixture", displayName: needsName ? "" : "henry", needsName: needsName, boat: "ILCA 7", sailNo: "212946", subscribed: true)
    }
}

/// The sign-in sheet, the link row and the menu's words (replays-share §6 slice 5, exact).
public enum SailsCopy {
    public static let sheetTitle = "Sign in to get a link"
    public static let phoneLead = "Your replay gets a wind.watch link anyone can open. Sign in with the number you use for Text to Sail — or any mobile number."
    public static let phoneLabel = "Mobile number"
    public static let phoneButton = "Text me a code"
    public static let phoneFinePrint = "Standard SMS rates may apply. One code, nothing else."
    public static func codeLead(_ e164: String) -> String { "Enter the 6-digit code we texted to \(SailsPhone.display(e164))." }
    public static let sendAgain = "Didn't get it? Send again"
    public static let sendAgainDelay: TimeInterval = 30
    public static let tryLater = "Try again in a minute."
    public static let badCode = "That code didn't work."
    public static let badPhone = "Enter a mobile number, like (360) 555-0142."
    public static let nameLead = "What should your replays say?"
    public static let nameLabel = "Display name"
    public static let nameHelper = "Shown on every replay you share."
    public static let nameButton = "Done"
    public static let nameRange = 2...30
    public static let nameRule = "Use 2 to 30 characters."

    public static let getLink = "Get a link"
    public static let publishing = "Publishing…"
    public static let copy = "Copy"
    public static let copied = "Copied"
    public static let linkNote = "Anyone with the link can see this replay; it is also listed on wind.watch/replays."
    public static let unshare = "Unshare…"
    public static let unshareTitle = "Unshare this replay?"
    public static let unshareBody = "The page and the listing disappear within a minute. Your copy stays on this phone."
    public static let unshareConfirm = "Unshare"
    public static let unshareKeep = "Keep"
    public static let offline = "No connection. Try again when you're online."
    public static let unavailable = "Sharing isn't available right now."

    public static let accountTitle = "Sails account"
    public static let signOut = "Sign out"
    public static let deleteAccount = "Delete account…"
    public static let deleteTitle = "Delete your sails account?"
    public static let deleteBody = "Your shared replays and link are removed. If you're on the Text to Sail list, text STOP to leave it."
    public static let deleteConfirm = "Delete"
    public static let deleteCancel = "Cancel"

    /// `wind.watch/r/7Q2K` from the link (no scheme, no trailing slash).
    public static func linkText(_ url: String) -> String {
        var s = url
        for p in ["https://", "http://"] where s.hasPrefix(p) { s.removeFirst(p.count) }
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    /// The words for an error on the link row or the sheet.
    public static func message(_ e: Error) -> String {
        switch e as? SailsError {
        case .offline: offline
        case .rateLimited: tryLater
        case .invalidCode: badCode
        case .badPhone: badPhone
        case .invalid(let m?) where m == nameRule: nameRule
        case .signedOut: "Signed out. Sign in again to get a link."
        default: unavailable
        }
    }
}
