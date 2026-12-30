import Foundation
import Security

/// Host-scoped Keychain storage for MCP credentials.
/// A token saved for one MCP host is never sent to another host.
enum MCPKeychain {
    private static let service = "com.sanju.jarvis.agi.mcp"
    private static let legacyAccount = "mcpAuthToken"
    private static let jarvisHost = "jarvis-ec2.taildddc83.ts.net"

    private static func account(forHost host: String) -> String {
        "mcpAuthToken.\(host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())"
    }

    private static func read(account: String) -> String? {
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let token = String(data: data, encoding: .utf8),
              !token.isEmpty else {
            return nil
        }
        return token
    }

    private static func remove(account: String) -> Bool {
        let status = SecItemDelete([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ] as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    /// Store an MCP token under the exact endpoint host.
    static func store(_ token: String, forHost host: String) -> Bool {
        let normalizedHost = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedHost.isEmpty,
              let tokenData = token.data(using: .utf8),
              !tokenData.isEmpty else {
            return false
        }

        let hostAccount = account(forHost: normalizedHost)
        _ = remove(account: hostAccount)

        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: hostAccount,
            kSecValueData: tokenData,
            // Background task sync may run while the screen is locked, after first unlock.
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    /// Retrieve only the credential assigned to this host.
    /// The old unscoped token is migrated only to the user's known JARVIS host.
    static func load(forHost host: String) -> String? {
        let normalizedHost = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedHost.isEmpty else { return nil }

        if let token = read(account: account(forHost: normalizedHost)) {
            return token
        }

        guard normalizedHost == jarvisHost,
              let legacyToken = read(account: legacyAccount) else {
            return nil
        }

        if store(legacyToken, forHost: jarvisHost) {
            _ = remove(account: legacyAccount)
        }
        return legacyToken
    }

    /// Backwards-compatible accessor for the canonical JARVIS endpoint only.
    static func load() -> String? {
        load(forHost: jarvisHost)
    }

    /// Delete the credential for a specific host.
    @discardableResult
    static func delete(forHost host: String) -> Bool {
        let normalizedHost = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedHost.isEmpty else { return false }
        return remove(account: account(forHost: normalizedHost))
    }

    /// Delete the JARVIS credential and any pre-migration legacy item.
    @discardableResult
    static func delete() -> Bool {
        let scopedDeleted = delete(forHost: jarvisHost)
        let legacyDeleted = remove(account: legacyAccount)
        return scopedDeleted && legacyDeleted
    }
}
