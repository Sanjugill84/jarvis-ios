import Foundation
import Security

/// Secure keychain storage for MCP tokens and credentials
enum MCPKeychain {
    private static let service = "com.sanju.jarvis.agi"
    private static let tokenAccount = "mcp-token"
    private static let refreshTokenAccount = "mcp-refresh-token"

    static func save(token: String) {
        saveString(token, forAccount: tokenAccount)
    }

    static func load() -> String? {
        loadString(forAccount: tokenAccount)
    }

    static func saveRefreshToken(_ token: String) {
        saveString(token, forAccount: refreshTokenAccount)
    }

    static func loadRefreshToken() -> String? {
        loadString(forAccount: refreshTokenAccount)
    }

    static func clear() {
        delete(forAccount: tokenAccount)
        delete(forAccount: refreshTokenAccount)
    }

    private static func saveString(_ string: String, forAccount account: String) {
        guard let data = string.data(using: .utf8) else { return }
        
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]
        
        SecItemDelete(query as CFDictionary)
        SecItemAdd(query as CFDictionary, nil)
    }

    private static func loadString(forAccount account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        
        guard status == errSecSuccess,
              let data = result as? Data,
              let string = String(data: data, encoding: .utf8) else {
            return nil
        }
        
        return string
    }

    private static func delete(forAccount account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}