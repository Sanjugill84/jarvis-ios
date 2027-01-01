//
//  KeychainManager.swift
//  JARVISApp
//
//  Secure keychain-backed storage for API keys, HF tokens, MCP tokens, and other secrets.
//  Supports biometric protection, device-only accessibility, and cross-device sync via iCloud Keychain.
//
//  Created by JARVIS-NEXT specification.
//  Copyright © 2026 JARVIS. All rights reserved.
//

import Foundation
import Security
import LocalAuthentication
import os.log

// Fallback constants for biometric error codes (may not be available in all SDKs)
#if !os(macOS) || compiler(>=6.0)
private let errSecBiometryNotAvailable: OSStatus = -128
private let errSecBiometryNotEnrolled: OSStatus = -129
#endif

// MARK: - Keychain Keys

/// Centralized keychain item identifiers.
public struct KeychainKeys {
    // API Keys
    public static let openAIAPIKey = "api.openai.key"
    public static let anthropicAPIKey = "api.anthropic.key"
    public static let googleAPIKey = "api.google.key"
    public static let nvidiaAPIKey = "api.nvidia.key"
    public static let huggingFaceToken = "api.huggingface.token"
    public static let replicateAPIKey = "api.replicate.key"
    public static let groqAPIKey = "api.groq.key"
    public static let togetherAPIKey = "api.together.key"
    public static let perplexityAPIKey = "api.perplexity.key"
    public static let customAPIKey = "api.custom.key"  // Generic custom endpoint
    
    // MCP
    public static let mcpAuthToken = "mcp.auth.token"
    public static let mcpServerURL = "mcp.server.url"
    
    // Tailscale
    public static let tailscaleAuthKey = "tailscale.auth.key"
    public static let tailscaleDeviceID = "tailscale.device.id"
    
    // Sync & Backup
    public static let syncEncryptionKey = "sync.encryption.key"
    public static let backupEncryptionKey = "backup.encryption.key"
    
    // Device
    public static let deviceIdentityKey = "device.identity.key"
    public static let devicePairingSecret = "device.pairing.secret"
    
    // Biometric
    public static let biometricEnabled = "biometric.enabled"
    public static let biometricDomainState = "biometric.domain.state"
}

// MARK: - Keychain Accessibility

/// Keychain accessibility options mapped to Security framework constants.
public enum KeychainAccessibility: Sendable {
    case whenUnlocked
    case whenUnlockedThisDeviceOnly
    case afterFirstUnlock
    case afterFirstUnlockThisDeviceOnly
    case whenPasscodeSetThisDeviceOnly
    
    var cfValue: CFString {
        switch self {
        case .whenUnlocked: return kSecAttrAccessibleWhenUnlocked
        case .whenUnlockedThisDeviceOnly: return kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        case .afterFirstUnlock: return kSecAttrAccessibleAfterFirstUnlock
        case .afterFirstUnlockThisDeviceOnly: return kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        case .whenPasscodeSetThisDeviceOnly: return kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
        }
    }
}

// MARK: - Keychain Item Configuration

/// Configuration for a keychain item.
public struct KeychainItemConfig: Sendable {
    public let service: String
    public let account: String
    public let accessibility: KeychainAccessibility
    public let requiresBiometric: Bool
    public let synchronizable: Bool  // iCloud Keychain sync
    public let label: String?
    public let comment: String?
    
    public init(
        service: String = "com.jarvis.app",
        account: String,
        accessibility: KeychainAccessibility = .whenUnlockedThisDeviceOnly,
        requiresBiometric: Bool = false,
        synchronizable: Bool = false,
        label: String? = nil,
        comment: String? = nil
    ) {
        self.service = service
        self.account = account
        self.accessibility = accessibility
        self.requiresBiometric = requiresBiometric
        self.synchronizable = synchronizable
        self.label = label
        self.comment = comment
    }
}

// MARK: - Keychain Errors

public enum KeychainError: LocalizedError, Sendable {
    case itemNotFound
    case duplicateItem
    case invalidData
    case authenticationFailed
    case biometricNotAvailable
    case biometricNotEnrolled
    case userCancel
    case systemError(OSStatus)
    case encodingFailed
    case decodingFailed
    
    public var errorDescription: String? {
        switch self {
        case .itemNotFound: return "Keychain item not found"
        case .duplicateItem: return "Keychain item already exists"
        case .invalidData: return "Invalid data for keychain item"
        case .authenticationFailed: return "Authentication failed"
        case .biometricNotAvailable: return "Biometric authentication not available"
        case .biometricNotEnrolled: return "No biometric identity enrolled"
        case .userCancel: return "User cancelled authentication"
        case .systemError(let status): return "Keychain error: \(status)"
        case .encodingFailed: return "Failed to encode value"
        case .decodingFailed: return "Failed to decode value"
        }
    }
    
    init(status: OSStatus) {
        switch status {
        case errSecItemNotFound: self = .itemNotFound
        case errSecDuplicateItem: self = .duplicateItem
        case errSecAuthFailed: self = .authenticationFailed
        case errSecUserCanceled: self = .userCancel
        case errSecBiometryNotAvailable: self = .biometricNotAvailable
        case errSecBiometryNotEnrolled: self = .biometricNotEnrolled
        default: self = .systemError(status)
        }
    }
}

// MARK: - Keychain Manager

/// Thread-safe keychain manager with biometric protection and sync support.
@MainActor
public final class KeychainManager: ObservableObject, Sendable {
    
    // MARK: - Singleton
    
    public static let shared = KeychainManager()
    
    // MARK: - Properties
    
    private let logger = Logger(subsystem: "com.jarvis.app", category: "KeychainManager")
    private let defaultService = "com.jarvis.app"
    private let accessGroup: String? = "group.com.jarvis.app"  // For app group sharing
    
    // Biometric state
    @Published public private(set) var biometricEnabled = false
    @Published public private(set) var biometricType: LABiometryType = .none
    @Published public private(set) var isBiometricAvailable = false
    
    // Cache for non-sensitive metadata
    private var itemConfigs: [String: KeychainItemConfig] = [:]
    
    // MARK: - Initialization
    
    private init() {
        checkBiometricAvailability()
        loadConfigs()
    }
    
    // MARK: - Biometric Support
    
    /// Check if biometric authentication is available.
    public func checkBiometricAvailability() {
        let context = LAContext()
        var error: NSError?
        
        isBiometricAvailable = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
        biometricType = context.biometryType
        
        // Check if biometric is enabled in settings
        biometricEnabled = getBiometricEnabled()
        
        logger.info("Biometric available: \(self.isBiometricAvailable), type: \(self.biometricType.rawValue), enabled: \(self.biometricEnabled)")
    }
    
    /// Enable or disable biometric protection for keychain items.
    public func setBiometricEnabled(_ enabled: Bool) {
        biometricEnabled = enabled
        setBiometricEnabledInKeychain(enabled)
        
        // Re-save all biometric-protected items with new setting
        if enabled {
            migrateItemsToBiometric()
        } else {
            migrateItemsFromBiometric()
        }
    }
    
    private func getBiometricEnabled() -> Bool {
        guard let data = try? loadRaw(account: KeychainKeys.biometricEnabled),
              let value = try? JSONDecoder().decode(Bool.self, from: data) else {
            return false
        }
        return value
    }
    
    private func setBiometricEnabledInKeychain(_ enabled: Bool) {
        do {
            let data = try JSONEncoder().encode(enabled)
            try saveRaw(account: KeychainKeys.biometricEnabled, data: data, requiresBiometric: false)
        } catch {
            logger.error("Failed to save biometric enabled state: \(error)")
        }
    }
    
    /// Authenticate with biometrics.
    public func authenticateWithBiometrics(reason: String = "Access JARVIS secure storage") async throws {
        guard isBiometricAvailable && biometricEnabled else {
            throw KeychainError.biometricNotAvailable
        }
        
        let context = LAContext()
        context.localizedCancelTitle = "Cancel"
        
        do {
            try await context.evaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, localizedReason: reason)
        } catch let error as LAError {
            switch error.code {
            case .userCancel, .userFallback:
                throw KeychainError.userCancel
            case .biometryNotAvailable:
                throw KeychainError.biometricNotAvailable
            case .biometryNotEnrolled:
                throw KeychainError.biometricNotEnrolled
            case .authenticationFailed:
                throw KeychainError.authenticationFailed
            default:
                throw KeychainError.authenticationFailed
            }
        }
    }
    
    // MARK: - Generic Save/Load
    
    /// Save a Codable value to the keychain.
    public func save<T: Codable & Sendable>(
        _ value: T,
        forKey key: String,
        config: KeychainItemConfig? = nil
    ) throws {
        let data = try JSONEncoder().encode(value)
        try saveRaw(account: key, data: data, config: config)
        itemConfigs[key] = config ?? defaultConfig(for: key)
    }
    
    /// Load a Codable value from the keychain.
    public func load<T: Codable & Sendable>(
        _ type: T.Type,
        forKey key: String,
        config: KeychainItemConfig? = nil
    ) throws -> T {
        let data = try loadRaw(account: key, config: config)
        return try JSONDecoder().decode(type, from: data)
    }
    
    /// Save raw data to the keychain.
    public func saveRaw(
        account: String,
        data: Data,
        config: KeychainItemConfig? = nil
    ) throws {
        let itemConfig = config ?? defaultConfig(for: account)
        
        // Delete existing item first
        try deleteRaw(account: account)
        
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: itemConfig.service,
            kSecAttrAccount: account,
            kSecValueData: data,
            kSecAttrAccessible: itemConfig.accessibility.cfValue,
            kSecAttrSynchronizable: itemConfig.synchronizable
        ]
        
        if let accessGroup = accessGroup {
            query[kSecAttrAccessGroup] = accessGroup
        }
        
        if let label = itemConfig.label {
            query[kSecAttrLabel] = label
        }
        
        if let comment = itemConfig.comment {
            query[kSecAttrComment] = comment
        }
        
        // Biometric protection
        if itemConfig.requiresBiometric && biometricEnabled {
            let accessControl = try createBiometricAccessControl(accessibility: itemConfig.accessibility)
            query[kSecAttrAccessControl] = accessControl
        }
        
        let status = SecItemAdd(query as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainError(status: status)
        }
        
        logger.debug("Saved keychain item: \(account)")
    }
    
    /// Load raw data from the keychain.
    public func loadRaw(
        account: String,
        config: KeychainItemConfig? = nil
    ) throws -> Data {
        let itemConfig = config ?? defaultConfig(for: account)
        
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: itemConfig.service,
            kSecAttrAccount: account,
            kSecReturnData: true,
            kSecMatchLimit: kSecMatchLimitOne,
            kSecAttrSynchronizable: itemConfig.synchronizable
        ]
        
        if let accessGroup = accessGroup {
            query[kSecAttrAccessGroup] = accessGroup
        }
        
        // Biometric authentication if required
        if itemConfig.requiresBiometric && biometricEnabled {
            let context = LAContext()
            query[kSecUseAuthenticationContext] = context
        }
        
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        
        guard status == errSecSuccess else {
            throw KeychainError(status: status)
        }
        
        guard let data = item as? Data else {
            throw KeychainError.invalidData
        }
        
        return data
    }
    
    /// Delete a keychain item.
    public func deleteRaw(account: String, config: KeychainItemConfig? = nil) throws {
        let itemConfig = config ?? defaultConfig(for: account)
        
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: itemConfig.service,
            kSecAttrAccount: account,
            kSecAttrSynchronizable: itemConfig.synchronizable
        ]
        
        if let accessGroup = accessGroup {
            query[kSecAttrAccessGroup] = accessGroup
        }
        
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainError(status: status)
        }
        
        itemConfigs.removeValue(forKey: account)
        logger.debug("Deleted keychain item: \(account)")
    }
    
    /// Check if a keychain item exists.
    public func exists(account: String, config: KeychainItemConfig? = nil) -> Bool {
        let itemConfig = config ?? defaultConfig(for: account)
        
        var query: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: itemConfig.service,
            kSecAttrAccount: account,
            kSecReturnData: false,
            kSecMatchLimit: kSecMatchLimitOne,
            kSecAttrSynchronizable: itemConfig.synchronizable
        ]
        
        if let accessGroup = accessGroup {
            query[kSecAttrAccessGroup] = accessGroup
        }
        
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        return status == errSecSuccess
    }
    
    // MARK: - Typed Accessors (API Keys)
    
    public var openAIAPIKey: String? {
        get { try? load(String.self, forKey: KeychainKeys.openAIAPIKey) }
        set { try? save(newValue, forKey: KeychainKeys.openAIAPIKey, config: apiKeyConfig(for: KeychainKeys.openAIAPIKey)) }
    }
    
    public var anthropicAPIKey: String? {
        get { try? load(String.self, forKey: KeychainKeys.anthropicAPIKey) }
        set { try? save(newValue, forKey: KeychainKeys.anthropicAPIKey, config: apiKeyConfig(for: KeychainKeys.anthropicAPIKey)) }
    }
    
    public var googleAPIKey: String? {
        get { try? load(String.self, forKey: KeychainKeys.googleAPIKey) }
        set { try? save(newValue, forKey: KeychainKeys.googleAPIKey, config: apiKeyConfig(for: KeychainKeys.googleAPIKey)) }
    }
    
    public var nvidiaAPIKey: String? {
        get { try? load(String.self, forKey: KeychainKeys.nvidiaAPIKey) }
        set { try? save(newValue, forKey: KeychainKeys.nvidiaAPIKey, config: apiKeyConfig(for: KeychainKeys.nvidiaAPIKey)) }
    }
    
    public var huggingFaceToken: String? {
        get { try? load(String.self, forKey: KeychainKeys.huggingFaceToken) }
        set { try? save(newValue, forKey: KeychainKeys.huggingFaceToken, config: apiKeyConfig(for: KeychainKeys.huggingFaceToken)) }
    }
    
    public var replicateAPIKey: String? {
        get { try? load(String.self, forKey: KeychainKeys.replicateAPIKey) }
        set { try? save(newValue, forKey: KeychainKeys.replicateAPIKey, config: apiKeyConfig(for: KeychainKeys.replicateAPIKey)) }
    }
    
    public var groqAPIKey: String? {
        get { try? load(String.self, forKey: KeychainKeys.groqAPIKey) }
        set { try? save(newValue, forKey: KeychainKeys.groqAPIKey, config: apiKeyConfig(for: KeychainKeys.groqAPIKey)) }
    }
    
    public var togetherAPIKey: String? {
        get { try? load(String.self, forKey: KeychainKeys.togetherAPIKey) }
        set { try? save(newValue, forKey: KeychainKeys.togetherAPIKey, config: apiKeyConfig(for: KeychainKeys.togetherAPIKey)) }
    }
    
    public var perplexityAPIKey: String? {
        get { try? load(String.self, forKey: KeychainKeys.perplexityAPIKey) }
        set { try? save(newValue, forKey: KeychainKeys.perplexityAPIKey, config: apiKeyConfig(for: KeychainKeys.perplexityAPIKey)) }
    }
    
    public var customAPIKey: String? {
        get { try? load(String.self, forKey: KeychainKeys.customAPIKey) }
        set { try? save(newValue, forKey: KeychainKeys.customAPIKey, config: apiKeyConfig(for: KeychainKeys.customAPIKey)) }
    }
    
    // MARK: - Typed Accessors (MCP)
    
    public var mcpAuthToken: String? {
        get { try? load(String.self, forKey: KeychainKeys.mcpAuthToken) }
        set { try? save(newValue, forKey: KeychainKeys.mcpAuthToken, config: mcpConfig(for: KeychainKeys.mcpAuthToken)) }
    }
    
    public var mcpServerURL: String? {
        get { try? load(String.self, forKey: KeychainKeys.mcpServerURL) }
        set { try? save(newValue, forKey: KeychainKeys.mcpServerURL, config: mcpConfig(for: KeychainKeys.mcpServerURL)) }
    }
    
    // MARK: - Typed Accessors (Tailscale)
    
    public var tailscaleAuthKey: String? {
        get { try? load(String.self, forKey: KeychainKeys.tailscaleAuthKey) }
        set { try? save(newValue, forKey: KeychainKeys.tailscaleAuthKey, config: tailscaleConfig(for: KeychainKeys.tailscaleAuthKey)) }
    }
    
    public var tailscaleDeviceID: String? {
        get { try? load(String.self, forKey: KeychainKeys.tailscaleDeviceID) }
        set { try? save(newValue, forKey: KeychainKeys.tailscaleDeviceID, config: tailscaleConfig(for: KeychainKeys.tailscaleDeviceID)) }
    }
    
    // MARK: - Typed Accessors (Sync & Backup Encryption)
    
    public var syncEncryptionKey: Data? {
        get { try? load(Data.self, forKey: KeychainKeys.syncEncryptionKey) }
        set { try? save(newValue, forKey: KeychainKeys.syncEncryptionKey, config: encryptionConfig(for: KeychainKeys.syncEncryptionKey)) }
    }
    
    public var backupEncryptionKey: Data? {
        get { try? load(Data.self, forKey: KeychainKeys.backupEncryptionKey) }
        set { try? save(newValue, forKey: KeychainKeys.backupEncryptionKey, config: encryptionConfig(for: KeychainKeys.backupEncryptionKey)) }
    }
    
    // MARK: - Typed Accessors (Device)
    
    public var deviceIdentityKey: Data? {
        get { try? load(Data.self, forKey: KeychainKeys.deviceIdentityKey) }
        set { try? save(newValue, forKey: KeychainKeys.deviceIdentityKey, config: deviceConfig(for: KeychainKeys.deviceIdentityKey)) }
    }
    
    public var devicePairingSecret: String? {
        get { try? load(String.self, forKey: KeychainKeys.devicePairingSecret) }
        set { try? save(newValue, forKey: KeychainKeys.devicePairingSecret, config: deviceConfig(for: KeychainKeys.devicePairingSecret)) }
    }
    
    // MARK: - Config Helpers
    
    private func defaultConfig(for key: String) -> KeychainItemConfig {
        // Determine config based on key prefix
        if key.hasPrefix("api.") {
            return apiKeyConfig(for: key)
        } else if key.hasPrefix("mcp.") {
            return mcpConfig(for: key)
        } else if key.hasPrefix("tailscale.") {
            return tailscaleConfig(for: key)
        } else if key.hasPrefix("sync.") || key.hasPrefix("backup.") {
            return encryptionConfig(for: key)
        } else if key.hasPrefix("device.") {
            return deviceConfig(for: key)
        } else {
            return KeychainItemConfig(account: key)
        }
    }
    
    private func apiKeyConfig(for key: String) -> KeychainItemConfig {
        let label = key.replacingOccurrences(of: "api.", with: "").replacingOccurrences(of: ".", with: " ").capitalized
        return KeychainItemConfig(
            account: key,
            accessibility: .whenUnlockedThisDeviceOnly,
            requiresBiometric: biometricEnabled,
            synchronizable: false,
            label: "API Key: \(label)",
            comment: "API key for \(label) - protected by biometrics when enabled"
        )
    }
    
    private func mcpConfig(for key: String) -> KeychainItemConfig {
        let label = key.replacingOccurrences(of: "mcp.", with: "").capitalized
        return KeychainItemConfig(
            account: key,
            accessibility: .whenUnlockedThisDeviceOnly,
            requiresBiometric: biometricEnabled,
            synchronizable: false,
            label: "MCP: \(label)",
            comment: "MCP authentication - protected by biometrics when enabled"
        )
    }
    
    private func tailscaleConfig(for key: String) -> KeychainItemConfig {
        let label = key.replacingOccurrences(of: "tailscale.", with: "").capitalized
        return KeychainItemConfig(
            account: key,
            accessibility: .whenUnlockedThisDeviceOnly,
            requiresBiometric: biometricEnabled,
            synchronizable: false,
            label: "Tailscale: \(label)",
            comment: "Tailscale credential - protected by biometrics when enabled"
        )
    }
    
    private func encryptionConfig(for key: String) -> KeychainItemConfig {
        let label = key.replacingOccurrences(of: "sync.", with: "").replacingOccurrences(of: "backup.", with: "").capitalized
        return KeychainItemConfig(
            account: key,
            accessibility: .whenUnlockedThisDeviceOnly,
            requiresBiometric: true,  // Always require biometric for encryption keys
            synchronizable: false,
            label: "Encryption: \(label)",
            comment: "Encryption key for \(label) - always biometric protected"
        )
    }
    
    private func deviceConfig(for key: String) -> KeychainItemConfig {
        let label = key.replacingOccurrences(of: "device.", with: "").capitalized
        return KeychainItemConfig(
            account: key,
            accessibility: .whenUnlockedThisDeviceOnly,
            requiresBiometric: biometricEnabled,
            synchronizable: false,
            label: "Device: \(label)",
            comment: "Device credential - protected by biometrics when enabled"
        )
    }
    
    private func loadConfigs() {
        // Pre-populate configs for known keys
        let allKeys = [
            KeychainKeys.openAIAPIKey, KeychainKeys.anthropicAPIKey, KeychainKeys.googleAPIKey,
            KeychainKeys.nvidiaAPIKey, KeychainKeys.huggingFaceToken, KeychainKeys.replicateAPIKey,
            KeychainKeys.groqAPIKey, KeychainKeys.togetherAPIKey, KeychainKeys.perplexityAPIKey,
            KeychainKeys.customAPIKey, KeychainKeys.mcpAuthToken, KeychainKeys.mcpServerURL,
            KeychainKeys.tailscaleAuthKey, KeychainKeys.tailscaleDeviceID,
            KeychainKeys.syncEncryptionKey, KeychainKeys.backupEncryptionKey,
            KeychainKeys.deviceIdentityKey, KeychainKeys.devicePairingSecret
        ]
        
        for key in allKeys {
            itemConfigs[key] = defaultConfig(for: key)
        }
    }
    
    // MARK: - Biometric Migration
    
    private func migrateItemsToBiometric() {
        for (key, config) in itemConfigs where config.requiresBiometric {
            do {
                // Load without biometric, re-save with biometric
                if let data = try? loadRaw(account: key, config: KeychainItemConfig(
                    service: config.service,
                    account: config.account,
                    accessibility: config.accessibility,
                    requiresBiometric: false,
                    synchronizable: config.synchronizable
                )) {
                    try saveRaw(account: key, data: data, config: config)
                }
            } catch {
                logger.error("Failed to migrate \(key) to biometric: \(error)")
            }
        }
    }
    
    private func migrateItemsFromBiometric() {
        for (key, config) in itemConfigs where config.requiresBiometric {
            do {
                // Load with biometric, re-save without
                if let data = try? loadRaw(account: key, config: config) {
                    try saveRaw(account: key, data: data, config: KeychainItemConfig(
                        service: config.service,
                        account: config.account,
                        accessibility: config.accessibility,
                        requiresBiometric: false,
                        synchronizable: config.synchronizable
                    ))
                }
            } catch {
                logger.error("Failed to migrate \(key) from biometric: \(error)")
            }
        }
    }
    
    // MARK: - Access Control Creation
    
    private func createBiometricAccessControl(accessibility: KeychainAccessibility) throws -> SecAccessControl {
        var error: Unmanaged<CFError>?
        let flags: SecAccessControlCreateFlags = [.biometryCurrentSet, .privateKeyUsage]
        
        guard let accessControl = SecAccessControlCreateWithFlags(
            kCFAllocatorDefault,
            accessibility.cfValue,
            flags,
            &error
        ) else {
            // Extract OSStatus from CFError if available, otherwise use generic param error
            let osStatus: OSStatus
            if let cfError = error?.takeRetainedValue() {
                osStatus = CFErrorGetCode(cfError)
            } else {
                osStatus = -50 // errSecParam
            }
            throw KeychainError.systemError(osStatus)
        }
        
        return accessControl
    }
    
    // MARK: - Bulk Operations
    
    /// Get all stored API keys (without revealing values).
    public func listStoredAPIKeys() -> [String] {
        let keys = [
            KeychainKeys.openAIAPIKey, KeychainKeys.anthropicAPIKey, KeychainKeys.googleAPIKey,
            KeychainKeys.nvidiaAPIKey, KeychainKeys.huggingFaceToken, KeychainKeys.replicateAPIKey,
            KeychainKeys.groqAPIKey, KeychainKeys.togetherAPIKey, KeychainKeys.perplexityAPIKey,
            KeychainKeys.customAPIKey
        ]
        
        return keys.filter { exists(account: $0) }
    }
    
    /// Delete all API keys.
    public func deleteAllAPIKeys() {
        let keys = [
            KeychainKeys.openAIAPIKey, KeychainKeys.anthropicAPIKey, KeychainKeys.googleAPIKey,
            KeychainKeys.nvidiaAPIKey, KeychainKeys.huggingFaceToken, KeychainKeys.replicateAPIKey,
            KeychainKeys.groqAPIKey, KeychainKeys.togetherAPIKey, KeychainKeys.perplexityAPIKey,
            KeychainKeys.customAPIKey
        ]
        
        for key in keys {
            try? deleteRaw(account: key)
        }
    }
    
    /// Delete all keychain items for the app (nuclear option).
    public func deleteAllItems() {
        let allKeys = [
            KeychainKeys.openAIAPIKey, KeychainKeys.anthropicAPIKey, KeychainKeys.googleAPIKey,
            KeychainKeys.nvidiaAPIKey, KeychainKeys.huggingFaceToken, KeychainKeys.replicateAPIKey,
            KeychainKeys.groqAPIKey, KeychainKeys.togetherAPIKey, KeychainKeys.perplexityAPIKey,
            KeychainKeys.customAPIKey, KeychainKeys.mcpAuthToken, KeychainKeys.mcpServerURL,
            KeychainKeys.tailscaleAuthKey, KeychainKeys.tailscaleDeviceID,
            KeychainKeys.syncEncryptionKey, KeychainKeys.backupEncryptionKey,
            KeychainKeys.deviceIdentityKey, KeychainKeys.devicePairingSecret,
            KeychainKeys.biometricEnabled
        ]
        
        for key in allKeys {
            try? deleteRaw(account: key)
        }
        
        itemConfigs.removeAll()
        logger.warning("Deleted all keychain items")
    }
    
    // MARK: - Key Generation
    
    /// Generate a new encryption key and store it.
    public func generateEncryptionKey(for key: String) throws -> Data {
        var keyData = Data(count: 32)  // 256-bit key
        let result = keyData.withUnsafeMutableBytes { SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }
        guard result == errSecSuccess else {
            throw KeychainError.systemError(result)
        }
        
        try save(keyData, forKey: key, config: encryptionConfig(for: key))
        return keyData
    }
    
    /// Get or create an encryption key.
    public func getOrCreateEncryptionKey(for key: String) throws -> Data {
        if let existing = try? load(Data.self, forKey: key) {
            return existing
        }
        return try generateEncryptionKey(for: key)
    }
    
    // MARK: - Sync Support
    
    /// Prepare keychain items for backup (export encrypted).
    public func exportForBackup(password: String) throws -> Data {
        // This would export all items encrypted with the provided password
        // Implementation depends on backup format requirements
        throw KeychainError.systemError(errSecUnimplemented)
    }
    
    /// Restore keychain items from backup.
    public func importFromBackup(data: Data, password: String) throws {
        // This would decrypt and restore items from backup
        throw KeychainError.systemError(errSecUnimplemented)
    }
}

// MARK: - Convenience Extensions

extension KeychainManager {
    /// Quick check if any API key is configured.
    public var hasAnyAPIKey: Bool {
        return !listStoredAPIKeys().isEmpty
    }
    
    /// Get the first available API key for fallback.
    public var firstAvailableAPIKey: (provider: String, key: String)? {
        let providers = [
            ("OpenAI", KeychainKeys.openAIAPIKey),
            ("Anthropic", KeychainKeys.anthropicAPIKey),
            ("Google", KeychainKeys.googleAPIKey),
            ("NVIDIA", KeychainKeys.nvidiaAPIKey),
            ("Hugging Face", KeychainKeys.huggingFaceToken),
            ("Replicate", KeychainKeys.replicateAPIKey),
            ("Groq", KeychainKeys.groqAPIKey),
            ("Together", KeychainKeys.togetherAPIKey),
            ("Perplexity", KeychainKeys.perplexityAPIKey)
        ]
        
        for (name, key) in providers {
            if let value = try? load(String.self, forKey: key) {
                return (name, value)
            }
        }
        return nil
    }
}