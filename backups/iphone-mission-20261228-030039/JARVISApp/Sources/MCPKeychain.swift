import Foundation
import Security

/// Secure keychain-backed storage for the MCP authentication token.
/// The token is stored in the iOS Keychain (kSecClassGenericPassword) and
/// never written to disk in plain text.
enum MCPKeychain {
    private static let service = "com.sanju.jarvis.agi.mcp"
    private static let account = "mcpAuthToken"

    /// Store the MCP auth token in the Keychain.
    static func store(_ token: String) -> Bool {
        guard let tokenData = token.data(using: .utf8) else { return false }

        // Delete any existing item first
        SecItemDelete([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ] as CFDictionary)

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: tokenData,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly,
        ]

        let status = SecItemAdd(query as CFDictionary, nil)
        return status == errSecSuccess
    }

    /// Retrieve the MCP auth token from the Keychain.
    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)

        guard status == errSecSuccess,
              let data = item as? Data,
              let token = String(data: data, encoding: .utf8) else {
            return nil
        }
        return token
    }

    /// Delete the MCP auth token from the Keychain.
    static func delete() -> Bool {
        let status = SecItemDelete([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ] as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}
