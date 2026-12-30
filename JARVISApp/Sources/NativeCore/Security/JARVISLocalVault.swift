import Foundation
import CryptoKit
import Security

/// Authenticated encryption for app-private JSON and state files.
/// Each purpose receives a distinct random 256-bit key held in the device Keychain.
enum JARVISLocalVault {
    private static let service = "com.sanju.jarvis.agi.local-vault"
    private static let header = Data([0x4A, 0x52, 0x56, 0x31]) // "JRV1"

    enum VaultError: Error, LocalizedError {
        case invalidPurpose
        case keychain(OSStatus)
        case invalidKey
        case missingKey
        case invalidEnvelope
        case encryptionFailed
        case decryptionFailed

        var errorDescription: String? {
            switch self {
            case .invalidPurpose: return "The vault purpose identifier is invalid."
            case .keychain(let status): return "Vault Keychain operation failed (status \(status))."
            case .invalidKey: return "The vault encryption key is invalid."
            case .missingKey: return "The vault encryption key is missing; refusing to create a replacement during decryption."
            case .invalidEnvelope: return "The encrypted vault file has an invalid format."
            case .encryptionFailed: return "Could not encrypt the vault data."
            case .decryptionFailed: return "Could not authenticate or decrypt the vault data."
            }
        }
    }

    private static func account(for purpose: String) throws -> String {
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        guard !purpose.isEmpty,
              purpose.count <= 100,
              purpose.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            throw VaultError.invalidPurpose
        }
        return "key.\(purpose)"
    }

    private static func loadKey(for purpose: String, createIfMissing: Bool) throws -> SymmetricKey {
        let keyAccount = try account(for: purpose)
        let query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: keyAccount,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess {
            guard let keyData = result as? Data, keyData.count == 32 else {
                throw VaultError.invalidKey
            }
            return SymmetricKey(data: keyData)
        }
        guard status == errSecItemNotFound else {
            throw VaultError.keychain(status)
        }
        guard createIfMissing else {
            throw VaultError.missingKey
        }

        let key = SymmetricKey(size: .bits256)
        let keyData = key.withUnsafeBytes { Data($0) }
        let addQuery: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: keyAccount,
            kSecValueData: keyData,
            // Available to permitted background work after the first unlock.
            // Device-only means this key does not migrate to a different device.
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        if addStatus == errSecSuccess {
            return key
        }
        if addStatus == errSecDuplicateItem {
            // Another caller may have created the same purpose key.
            var retryResult: CFTypeRef?
            let retryStatus = SecItemCopyMatching(query as CFDictionary, &retryResult)
            guard retryStatus == errSecSuccess,
                  let retryData = retryResult as? Data,
                  retryData.count == 32 else {
                throw VaultError.keychain(retryStatus)
            }
            return SymmetricKey(data: retryData)
        }
        throw VaultError.keychain(addStatus)
    }

    /// Encrypt and authenticate bytes with purpose-specific associated data.
    static func seal(_ plaintext: Data, purpose: String) throws -> Data {
        let key = try loadKey(for: purpose, createIfMissing: true)
        do {
            let box = try AES.GCM.seal(plaintext, using: key, authenticating: Data(purpose.utf8))
            guard let combined = box.combined else { throw VaultError.encryptionFailed }
            return header + combined
        } catch let error as VaultError {
            throw error
        } catch {
            throw VaultError.encryptionFailed
        }
    }

    /// Authenticate and decrypt a vault envelope.
    static func open(_ envelope: Data, purpose: String) throws -> Data {
        guard envelope.starts(with: header), envelope.count > header.count else {
            throw VaultError.invalidEnvelope
        }
        let key = try loadKey(for: purpose, createIfMissing: false)
        do {
            let box = try AES.GCM.SealedBox(combined: Data(envelope.dropFirst(header.count)))
            return try AES.GCM.open(box, using: key, authenticating: Data(purpose.utf8))
        } catch {
            throw VaultError.decryptionFailed
        }
    }

    /// Atomically persist an encrypted envelope with background-capable iOS
    /// file protection. The Keychain key still requires one unlock after reboot.
    static func write(_ plaintext: Data, to url: URL, purpose: String) throws {
        let envelope = try seal(plaintext, purpose: purpose)
        try envelope.write(to: url, options: .atomic)
#if os(iOS)
        try FileManager.default.setAttributes(
            [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
            ofItemAtPath: url.path
        )
#endif
    }

    static func read(from url: URL, purpose: String) throws -> Data {
        let envelope = try Data(contentsOf: url)
        return try open(envelope, purpose: purpose)
    }

    static func isVaultFile(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        return (try? handle.read(upToCount: header.count)) == header
    }
}
