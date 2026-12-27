//
//  JARVISPermissionManager.swift
//  JARVISApp
//
//  JARVIS Native Core — Permission and Authorization Manager
//  Manages tool permissions, feature permissions, and authorization state.
//  Tracks which permissions are granted, denied, or not yet requested.
//

import Foundation

/// Permission status for a specific permission.
public enum PermissionStatus: String, Codable, Sendable {
    case notDetermined = "not_determined"
    case granted = "granted"
    case denied = "denied"
    case restricted = "restricted"
}

/// Individual permission record.
public struct PermissionRecord: Codable, Sendable, Identifiable {
    public let id: String
    public let key: String                  // e.g. "NSMicrophoneUsageDescription"
    public let displayName: String          // e.g. "Microphone"
    public let justification: String        // Why JARVIS needs it
    public var status: PermissionStatus
    public let isOptional: Bool
    public let lastRequestedAt: Date?
    public let lastDeniedAt: Date?

    public init(key: String, displayName: String, justification: String,
                status: PermissionStatus = .notDetermined, isOptional: Bool = false,
                lastRequestedAt: Date? = nil, lastDeniedAt: Date? = nil) {
        self.id = key
        self.key = key
        self.displayName = displayName
        self.justification = justification
        self.status = status
        self.isOptional = isOptional
        self.lastRequestedAt = lastRequestedAt
        self.lastDeniedAt = lastDeniedAt
    }
}

/// Permission Manager — tracks and manages feature/tool permissions.
@MainActor
public final class JARVISPermissionManager: ObservableObject, Sendable {
    public static let shared = JARVISPermissionManager()

    @Published public var permissions: [String: PermissionRecord] = [:]
    @Published public var hasRequestedInitialPermissions = false

    private let defaultsKey = "com.jarvis.permissions.records"
    private let userDefaults = UserDefaults.standard

    private init() {
        loadPermissions()
        registerDefaultPermissions()
    }

    /// Register default permissions for JARVIS features.
    private func registerDefaultPermissions() {
        let defaults: [PermissionRecord] = [
            PermissionRecord(key: "NSMicrophoneUsageDescription", displayName: "Microphone",
                             justification: "JARVIS needs microphone access for voice commands and voice dictation.",
                             isOptional: true),
            PermissionRecord(key: "NSSpeechRecognitionUsageDescription", displayName: "Speech Recognition",
                             justification: "JARVIS needs speech recognition to transcribe your voice commands.",
                             isOptional: true),
            PermissionRecord(key: "NSLocalNetworkUsageDescription", displayName: "Local Network",
                             justification: "JARVIS needs local network access to connect to MCP servers and remote AI endpoints over Tailscale and LAN.",
                             isOptional: false),
            PermissionRecord(key: "NSFileProviderUsageDescription", displayName: "File Provider",
                             justification: "JARVIS needs file provider access to import GGUF models from the Files app.",
                             isOptional: true),
            PermissionRecord(key: "UNUserNotificationCenter", displayName: "Notifications",
                             justification: "JARVIS needs notifications to alert you when remote tasks complete.",
                             isOptional: true),
        ]
        for perm in defaults {
            if permissions[perm.key] == nil {
                permissions[perm.key] = perm
            }
        }
        savePermissions()
    }

    /// Get permission status for a key.
    public func status(for key: String) -> PermissionStatus {
        return permissions[key]?.status ?? .notDetermined
    }

    /// Check if a permission is granted.
    public func isGranted(_ key: String) -> Bool {
        return permissions[key]?.status == .granted
    }

    /// Check if a permission is required (not optional) and granted.
    public func isRequiredPermissionGranted(_ key: String) -> Bool {
        guard let perm = permissions[key] else { return false }
        return !perm.isOptional && perm.status == .granted
    }

    /// Get all required permissions that are not yet granted.
    public var missingRequiredPermissions: [PermissionRecord] {
        return permissions.values.filter { !$0.isOptional && $0.status != .granted }
    }

    /// Get all optional permissions that are not yet granted.
    public var missingOptionalPermissions: [PermissionRecord] {
        return permissions.values.filter { $0.isOptional && $0.status != .granted }
    }

    /// Update permission status (called when system dialog returns result).
    public func updateStatus(for key: String, status: PermissionStatus) {
        var perm = permissions[key] ?? PermissionRecord(key: key, displayName: key, justification: "")
        perm.status = status
        if status == .granted {
            perm.lastRequestedAt = Date()
        } else if status == .denied {
            perm.lastDeniedAt = Date()
        }
        permissions[key] = perm
        savePermissions()
    }

    /// Mark a permission as requested (tracking only; actual system prompt handled by caller).
    public func markRequested(_ key: String) {
        var perm = permissions[key] ?? PermissionRecord(key: key, displayName: key, justification: "")
        perm.lastRequestedAt = Date()
        permissions[key] = perm
        savePermissions()
    }

    /// Check if all required permissions are granted.
    public var allRequiredPermissionsGranted: Bool {
        return missingRequiredPermissions.isEmpty
    }

    /// Save permissions to UserDefaults.
    private func savePermissions() {
        if let data = try? JSONEncoder().encode(permissions) {
            userDefaults.set(data, forKey: defaultsKey)
        }
    }

    /// Load permissions from UserDefaults.
    private func loadPermissions() {
        guard let data = userDefaults.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([String: PermissionRecord].self, from: data) else { return }
        permissions = decoded
    }

    /// Reset all permissions (for testing or logout).
    public func resetAll() {
        permissions.removeAll()
        registerDefaultPermissions()
        savePermissions()
    }
}

extension JARVISPermissionManager: Sendable {}
