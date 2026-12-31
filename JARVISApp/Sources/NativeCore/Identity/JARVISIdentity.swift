import Foundation
import CryptoKit

/// JARVIS Identity - Device and session identity management
struct JARVISIdentity {

    /// Device identity
    struct DeviceIdentity: Codable {
        let deviceId: String
        let hardwareId: String
        let keyPair: KeyPair
        let createdAt: Date
        let lastRotated: Date?

        static func generate() -> DeviceIdentity {
            let privateKey = P256.Signing.PrivateKey()
            let publicKey = privateKey.publicKey
            
            return DeviceIdentity(
                deviceId: UUID().uuidString,
                hardwareId: generateHardwareId(),
                keyPair: KeyPair(
                    privateKey: privateKey.rawRepresentation.base64EncodedString(),
                    publicKey: publicKey.rawRepresentation.base64EncodedString()
                ),
                createdAt: Date(),
                lastRotated: nil
            )
        }

        private static func generateHardwareId() -> String {
            // Create a stable hardware identifier
            let deviceId = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString
            let model = UIDevice.current.model
            let combined = "\(deviceId)-\(model)"
            let hash = SHA256.hash(data: combined.data(using: .utf8)!)
            return hash.compactMap { String(format: "%02x", $0) }.joined().prefix(16).uppercased()
        }
    }

    /// Cryptographic key pair
    struct KeyPair: Codable {
        let privateKey: String // Base64 encoded
        let publicKey: String  // Base64 encoded

        var privateKeyData: Data? {
            Data(base64Encoded: privateKey)
        }

        var publicKeyData: Data? {
            Data(base64Encoded: publicKey)
        }

        func signingKey() throws -> P256.Signing.PrivateKey {
            guard let data = privateKeyData else { throw IdentityError.invalidKey }
            return try P256.Signing.PrivateKey(rawRepresentation: data)
        }

        func verifyingKey() throws -> P256.Signing.PublicKey {
            guard let data = publicKeyData else { throw IdentityError.invalidKey }
            return try P256.Signing.PublicKey(rawRepresentation: data)
        }
    }

    /// Session identity
    struct SessionIdentity: Codable {
        let sessionId: String
        let deviceId: String
        let issuedAt: Date
        let expiresAt: Date
        let permissions: [String]
        let mcpToken: String?

        var isValid: Bool {
            Date() < expiresAt
        }

        var isExpired: Bool {
            !isValid
        }
    }

    /// Identity verification result
    enum VerificationResult {
        case valid
        case expired
        case invalidSignature
        case revoked
        case unknown
    }
}

// MARK: - Identity Manager

@MainActor
final class JARVISIdentityManager: ObservableObject {
    static let shared = JARVISIdentityManager()

    @Published var deviceIdentity: JARVISIdentity.DeviceIdentity?
    @Published var sessionIdentity: JARVISIdentity.SessionIdentity?
    @Published var isAuthenticated = false

    private let keychain = IdentityKeychain()

    private init() {
        loadIdentity()
    }

    func initialize() {
        if deviceIdentity == nil {
            createNewIdentity()
        }
    }

    func createNewIdentity() {
        let identity = JARVISIdentity.DeviceIdentity.generate()
        deviceIdentity = identity
        saveIdentity()
    }

    func authenticate(with token: String, permissions: [String] = []) {
        let session = JARVISIdentity.SessionIdentity(
            sessionId: UUID().uuidString,
            deviceId: deviceIdentity?.deviceId ?? "",
            issuedAt: Date(),
            expiresAt: Date().addingTimeInterval(86400 * 30), // 30 days
            permissions: permissions,
            mcpToken: token
        )
        sessionIdentity = session
        isAuthenticated = true
        saveSession()
    }

    func logout() {
        sessionIdentity = nil
        isAuthenticated = false
        keychain.deleteSession()
    }

    func rotateKeys() {
        guard var identity = deviceIdentity else { return }
        let newIdentity = JARVISIdentity.DeviceIdentity(
            deviceId: identity.deviceId,
            hardwareId: identity.hardwareId,
            keyPair: JARVISIdentity.KeyPair(
                privateKey: P256.Signing.PrivateKey().rawRepresentation.base64EncodedString(),
                publicKey: P256.Signing.PrivateKey().publicKey.rawRepresentation.base64EncodedString()
            ),
            createdAt: identity.createdAt,
            lastRotated: Date()
        )
        deviceIdentity = newIdentity
        saveIdentity()
    }

    func signData(_ data: Data) throws -> Data {
        guard let identity = deviceIdentity,
              let signingKey = try? identity.keyPair.signingKey() else {
            throw IdentityError.noIdentity
        }
        let signature = try signingKey.signature(for: data)
        return signature.rawRepresentation
    }

    func verifySignature(data: Data, signature: Data, publicKey: Data) throws -> Bool {
        let verifyingKey = try P256.Signing.PublicKey(rawRepresentation: publicKey)
        let sig = try P256.Signing.ECDSASignature(rawRepresentation: signature)
        return verifyingKey.isValidSignature(sig, for: data)
    }

    private func loadIdentity() {
        if let data = keychain.loadIdentity(),
           let identity = try? JSONDecoder().decode(JARVISIdentity.DeviceIdentity.self, from: data) {
            deviceIdentity = identity
        }
        if let data = keychain.loadSession(),
           let session = try? JSONDecoder().decode(JARVISIdentity.SessionIdentity.self, from: data),
           session.isValid {
            sessionIdentity = session
            isAuthenticated = true
        }
    }

    private func saveIdentity() {
        if let identity = deviceIdentity,
           let data = try? JSONEncoder().encode(identity) {
            keychain.saveIdentity(data)
        }
    }

    private func saveSession() {
        if let session = sessionIdentity,
           let data = try? JSONEncoder().encode(session) {
            keychain.saveSession(data)
        }
    }
}

// MARK: - Identity Keychain

private struct IdentityKeychain {
    private let service = "com.sanju.jarvis.agi.identity"
    private let identityAccount = "device-identity"
    private let sessionAccount = "session"

    func saveIdentity(_ data: Data) {
        save(data, forAccount: identityAccount)
    }

    func loadIdentity() -> Data? {
        load(forAccount: identityAccount)
    }

    func saveSession(_ data: Data) {
        save(data, forAccount: sessionAccount)
    }

    func loadSession() -> Data? {
        load(forAccount: sessionAccount)
    }

    func deleteSession() {
        delete(forAccount: sessionAccount)
    }

    private func save(_ data: Data, forAccount account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        SecItemDelete(query as CFDictionary)
        SecItemAdd(query as CFDictionary, nil)
    }

    private func load(forAccount account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        return status == errSecSuccess ? result as? Data : nil
    }

    private func delete(forAccount account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}

// MARK: - Errors

enum IdentityError: LocalizedError {
    case noIdentity
    case invalidKey
    case signingFailed
    case verificationFailed
    case keyRotationFailed

    var errorDescription: String? {
        switch self {
        case .noIdentity: return "No device identity available"
        case .invalidKey: return "Invalid cryptographic key"
        case .signingFailed: return "Failed to sign data"
        case .verificationFailed: return "Signature verification failed"
        case .keyRotationFailed: return "Key rotation failed"
        }
    }
}