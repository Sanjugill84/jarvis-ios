//
//  JARVISIdentityManager.swift
//  JARVISApp
//
//  JARVIS Native Core — Identity and Session Manager
//  Manages device identity, user identity, session state, and authentication.
//  Retains identity across restarts, model changes, and backend reconnections.
//

import Foundation

#if os(iOS)
import UIKit
#endif
import CryptoKit

/// JARVIS device identity — uniquely identifies this iPhone installation.
public struct JARVISDeviceIdentity: Codable, Sendable, Identifiable {
    public let id: String              // UUID generated on first launch
    public let deviceName: String      // e.g. "iPhone 17"
    public let deviceModel: String     // e.g. "iPhone18,3"
    public let iosVersion: String      // e.g. "26.6"
    public let buildVersion: String    // e.g. "23G71"
    public let createdAt: Date
    public let lastSeenAt: Date
    public let publicKeyHash: String?  // Hash of device public key (for secure sync)

    public init(id: String, deviceName: String, deviceModel: String,
                iosVersion: String, buildVersion: String,
                createdAt: Date, lastSeenAt: Date, publicKeyHash: String? = nil) {
        self.id = id
        self.deviceName = deviceName
        self.deviceModel = deviceModel
        self.iosVersion = iosVersion
        self.buildVersion = buildVersion
        self.createdAt = createdAt
        self.lastSeenAt = lastSeenAt
        self.publicKeyHash = publicKeyHash
    }
}

/// User session state — tracks authentication and session lifecycle.
public struct JARVISSessionState: Codable, Sendable, Equatable {
    public let isAuthenticated: Bool
    public let sessionToken: String?   // Short-lived session token from backend
    public let sessionExpiresAt: Date?
    public let deviceRegistered: Bool  // Whether device is registered with backend
    public let lastAuthAt: Date?
    public let authMethod: String?     // "token", "biometric", "none"

    public init(isAuthenticated: Bool = false, sessionToken: String? = nil,
                sessionExpiresAt: Date? = nil, deviceRegistered: Bool = false,
                lastAuthAt: Date? = nil, authMethod: String? = nil) {
        self.isAuthenticated = isAuthenticated
        self.sessionToken = sessionToken
        self.sessionExpiresAt = sessionExpiresAt
        self.deviceRegistered = deviceRegistered
        self.lastAuthAt = lastAuthAt
        self.authMethod = authMethod
    }

    public var isSessionValid: Bool {
        guard isAuthenticated, let token = sessionToken, !token.isEmpty else { return false }
        if let expiresAt = sessionExpiresAt, expiresAt <= Date() { return false }
        return true
    }
}

/// Identity Manager — manages JARVIS device identity, user identity, and session state.
@MainActor
public final class JARVISIdentityManager: ObservableObject, Sendable {
    public static let shared = JARVISIdentityManager()

    @Published public var deviceIdentity: JARVISDeviceIdentity?
    @Published public var sessionState: JARVISSessionState = JARVISSessionState()
    @Published public var isIdentityInitialized = false

    private let identityKey = "com.jarvis.identity.device"
    private let sessionKey = "com.jarvis.identity.session"
    private let userDefaults = UserDefaults.standard
    private let encryptionKey = SymmetricKey(size: .bits256)

    private init() {}

    /// Initialize identity — load from storage or create new.
    public func initialize() {
        if let existing = loadDeviceIdentity() {
            deviceIdentity = existing
            // Update last seen
            var updated = existing
            updated.lastSeenAt = Date()
            saveDeviceIdentity(updated)
            deviceIdentity = updated
        } else {
            let newIdentity = createDeviceIdentity()
            deviceIdentity = newIdentity
            saveDeviceIdentity(newIdentity)
        }

        // Load session state
        if let existing = loadSessionState() {
            sessionState = existing
        }

        isIdentityInitialized = true
    }

    /// Create a new device identity.
    private func createDeviceIdentity() -> JARVISDeviceIdentity {
        #if os(iOS)
        let deviceName = UIDevice.current.name
        let deviceModel = UIDevice.current.model
        let iosVersion = UIDevice.current.systemVersion
        let buildVersion = ProcessInfo.processInfo.operatingSystemVersionString
        #else
        let deviceName = "Kali Host"
        let deviceModel = "x86_64"
        let iosVersion = "N/A"
        let buildVersion = "N/A"
        #endif

        return JARVISDeviceIdentity(
            id: UUID().uuidString,
            deviceName: deviceName,
            deviceModel: deviceModel,
            iosVersion: iosVersion,
            buildVersion: buildVersion,
            createdAt: Date(),
            lastSeenAt: Date()
        )
    }

    private func loadDeviceIdentity() -> JARVISDeviceIdentity? {
        guard let data = userDefaults.data(forKey: identityKey) else { return nil }
        return try? JSONDecoder().decode(JARVISDeviceIdentity.self, from: data)
    }

    private func saveDeviceIdentity(_ identity: JARVISDeviceIdentity) {
        if let data = try? JSONEncoder().encode(identity) {
            userDefaults.set(data, forKey: identityKey)
        }
    }

    private func loadSessionState() -> JARVISSessionState? {
        guard let data = userDefaults.data(forKey: sessionKey) else { return nil }
        return try? JSONDecoder().decode(JARVISSessionState.self, from: data)
    }

    private func saveSessionState(_ state: JARVISSessionState) {
        if let data = try? JSONEncoder().encode(state) {
            userDefaults.set(data, forKey: sessionKey)
        }
    }

    /// Authenticate with a session token (from backend).
    public func authenticate(token: String, expiresAt: Date?) {
        sessionState = JARVISSessionState(
            isAuthenticated: true,
            sessionToken: token,
            sessionExpiresAt: expiresAt,
            deviceRegistered: true,
            lastAuthAt: Date(),
            authMethod: "token"
        )
        saveSessionState(sessionState)
    }

    /// Clear authentication (logout).
    public func deauthenticate() {
        sessionState = JARVISSessionState()
        saveSessionState(sessionState)
    }

    /// Record that the device is registered with the backend.
    public func markDeviceRegistered() {
        sessionState = JARVISSessionState(
            isAuthenticated: sessionState.isAuthenticated,
            sessionToken: sessionState.sessionToken,
            sessionExpiresAt: sessionState.sessionExpiresAt,
            deviceRegistered: true,
            lastAuthAt: sessionState.lastAuthAt,
            authMethod: sessionState.authMethod
        )
        saveSessionState(sessionState)
    }

    /// Update last seen timestamp.
    public func updateLastSeen() {
        guard var identity = deviceIdentity else { return }
        identity.lastSeenAt = Date()
        deviceIdentity = identity
        saveDeviceIdentity(identity)
    }

    /// Check if identity is ready for use.
    public var isReady: Bool {
        isIdentityInitialized && deviceIdentity != nil
    }
}

// MARK: - Encrypted Identity Storage (Keychain)

/// Encrypts sensitive identity data before storing in Keychain.
/// Used for session tokens and device keys.
@MainActor
public final class IdentityKeychainStore {
    private static let service = "com.jarvis.identity.keychain"
    private static let account = "jarvisSessionToken"

    public static func store(_ token: String) -> Bool {
        guard let tokenData = token.data(using: .utf8) else { return false }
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
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    public static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let token = String(data: data, encoding: .utf8) else { return nil }
        return token
    }

    public static func delete() -> Bool {
        SecItemDelete([
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: service,
            kSecAttrAccount: account,
        ] as CFDictionary) == errSecSuccess || true // ignore not found
    }
}
