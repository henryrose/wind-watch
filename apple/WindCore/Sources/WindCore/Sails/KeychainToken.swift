import Foundation
import Security

/// The sails token in the keychain (replays-share §4.6, §5 S2): one generic password, service `<bundle id>.sails`,
/// readable after first unlock, never synced and never in the App Group, so the watch and the widget can't see it.
public struct KeychainToken: SailsTokenStore {
    public let service: String
    public static let account = "token"

    public init(service: String) { self.service = service }

    /// `<bundle id>.sails` for the running app.
    public static func forApp(bundleID: String? = Bundle.main.bundleIdentifier) -> KeychainToken {
        KeychainToken(service: "\(bundleID ?? "windwatch").sails")
    }

    private var query: [String: Any] {
        var q: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: Self.account,
        ]
        #if os(macOS)
        // Tests run on macOS; the data-protection keychain needs an entitlement a test host lacks, so it uses the
        // login keychain there.
        q[kSecUseDataProtectionKeychain as String] = false
        #endif
        return q
    }

    public func read() -> SailsCredential? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try? d.decode(SailsCredential.self, from: data)
    }

    public func write(_ credential: SailsCredential?) throws {
        let status0 = SecItemDelete(query as CFDictionary)
        guard status0 == errSecSuccess || status0 == errSecItemNotFound else { throw KeychainError(status: status0) }
        guard let credential else { return }
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        var add = query
        add[kSecValueData as String] = try e.encode(credential)
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw KeychainError(status: status) }
    }
}

public struct KeychainError: Error, Equatable, Sendable { public let status: OSStatus }
