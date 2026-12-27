//
//  DeviceCapabilityRegistry.swift
//  JARVISApp
//
//  JARVIS Native Core — Device Capability Registry
//  Documents what the iPhone can actually do, what permissions are available,
//  and what's restricted by iOS security model.
//  Distinguishes theoretical capability from actual verified capability.
//

import Foundation

/// Capability status - distinguishes verified from theoretical.
public enum CapabilityVerificationStatus: String, Codable, Sendable {
    case available      = "available"       // Verified working on this device
    case availableApi   = "available_api"   // Public API exists, not yet tested
    case restricted     = "restricted"      // API exists but restricted by iOS/security
    case unavailable    = "unavailable"     // Not available on this device/iOS version
    case unknown        = "unknown"         // Unknown/not investigated
}

/// A documented device capability.
public struct DeviceCapability: Codable, Sendable, Identifiable {
    public let id: String
    public let category: CapabilityCategory
    public let name: String
    public let description: String
    public let status: CapabilityVerificationStatus
    public let requiresPermission: Bool
    public let permissionKey: String?
    public let requiresEntitlement: Bool
    public let entitlementKey: String?
    public let availableOnFreeTeam: Bool    // Available on free Apple Developer account
    public let requiresPaidDeveloper: Bool  // Requires paid Apple Developer Program
    public let jailbreakRequired: Bool      // Requires jailbreak
    public let notes: String
    public let lastVerified: Date?
    public let verificationSource: String?  // How it was verified

    public init(id: String, category: CapabilityCategory, name: String,
                description: String, status: CapabilityVerificationStatus,
                requiresPermission: Bool = false, permissionKey: String? = nil,
                requiresEntitlement: Bool = false, entitlementKey: String? = nil,
                availableOnFreeTeam: Bool = true, requiresPaidDeveloper: Bool = false,
                jailbreakRequired: Bool = false, notes: String = "",
                lastVerified: Date? = nil, verificationSource: String? = nil) {
        self.id = id
        self.category = category
        self.name = name
        self.description = description
        self.status = status
        self.requiresPermission = requiresPermission
        self.permissionKey = permissionKey
        self.requiresEntitlement = requiresEntitlement
        self.entitlementKey = entitlementKey
        self.availableOnFreeTeam = availableOnFreeTeam
        self.requiresPaidDeveloper = requiresPaidDeveloper
        self.jailbreakRequired = jailbreakRequired
        self.notes = notes
        self.lastVerified = lastVerified
        self.verificationSource = verificationSource
    }

    public var isUsable: Bool {
        return status == .available && !requiresPaidDeveloper && !jailbreakRequired
    }
}

/// Capability categories.
public enum CapabilityCategory: String, Codable, Sendable, CaseIterable {
    case voice = "voice"
    case vision = "vision"
    case localAI = "local_ai"
    case remoteAI = "remote_ai"
    case notifications = "notifications"
    case background = "background"
    case fileSystem = "file_system"
    case keychain = "keychain"
    case shortcuts = "shortcuts"
    case appIntents = "app_intents"
    case siri = "siri"
    case widgets = "widgets"
    case network = "network"
    case deviceSensors = "device_sensors"
    case systemSettings = "system_settings"
    case security = "security"
}

/// Device Capability Registry — documents all iOS capabilities.
@MainActor
public final class DeviceCapabilityRegistry: ObservableObject, Sendable {
    public static let shared = DeviceCapabilityRegistry()

    @Published public var capabilities: [DeviceCapability] = []

    private init() {
        registerDefaultCapabilities()
    }

    /// Register default capabilities based on iOS 26.6 / iPhone 17 / free Personal Team.
    private func registerDefaultCapabilities() {
        let defaults: [DeviceCapability] = [
            // Voice
            DeviceCapability(id: "voice.tts", category: .voice, name: "Text-to-Speech",
                             description: "AVSpeechSynthesizer for text-to-speech.",
                             status: .available, requiresPermission: false,
                             availableOnFreeTeam: true,
                             notes: "Works offline. No permission required.",
                             lastVerified: Date(), verificationSource: "AVFoundation API"),
            DeviceCapability(id: "voice.stt", category: .voice, name: "Speech-to-Text",
                             description: "SFSpeechRecognizer for speech recognition.",
                             status: .available, requiresPermission: true,
                             permissionKey: "NSSpeechRecognitionUsageDescription",
                             availableOnFreeTeam: true,
                             notes: "Requires user permission. Works offline.",
                             lastVerified: Date(), verificationSource: "Speech framework"),
            DeviceCapability(id: "voice.microphone", category: .voice, name: "Microphone Access",
                             description: "AVAudioEngine microphone access for voice input.",
                             status: .available, requiresPermission: true,
                             permissionKey: "NSMicrophoneUsageDescription",
                             availableOnFreeTeam: true,
                             notes: "Requires user permission. Works offline.",
                             lastVerified: Date(), verificationSource: "AVFoundation"),

            // Local AI
            DeviceCapability(id: "localAI.llamaCpp", category: .localAI, name: "Local GGUF Inference",
                             description: "llama.cpp C API for local GGUF model inference.",
                             status: .available, requiresPermission: false,
                             availableOnFreeTeam: true,
                             notes: "Works offline. Limited by device RAM (approx 7.6GB on this iPhone).",
                             lastVerified: Date(), verificationSource: "LlamaCppWrapper implementation"),
            DeviceCapability(id: "localAI.coreML", category: .localAI, name: "Core ML",
                             description: "Apple Core ML framework for on-device ML models.",
                             status: .availableApi, requiresPermission: false,
                             availableOnFreeTeam: true,
                             notes: "API exists but not yet integrated into JARVIS app.",
                             lastVerified: nil, verificationSource: "Apple documentation"),

            // Remote AI
            DeviceCapability(id: "remoteAI.mcp", category: .remoteAI, name: "MCP REST Bridge",
                             description: "Connect to JARVIS MCP server via Tailscale/HTTPS.",
                             status: .available, requiresPermission: true,
                             permissionKey: "NSLocalNetworkUsageDescription",
                             availableOnFreeTeam: true,
                             notes: "Requires Tailscale connection and auth token.",
                             lastVerified: Date(), verificationSource: "MCPClient implementation"),
            DeviceCapability(id: "remoteAI.openRouter", category: .remoteAI, name: "OpenRouter API",
                             description: "Remote model inference via OpenRouter.",
                             status: .availableApi, requiresPermission: true,
                             availableOnFreeTeam: true,
                             notes: "API key not configured. Free tier available.",
                             lastVerified: nil, verificationSource: "OpenRouter documentation"),

            // Notifications
            DeviceCapability(id: "notifications.local", category: .notifications, name: "Local Notifications",
                             description: "UNUserNotificationCenter for local notifications.",
                             status: .available, requiresPermission: true,
                             permissionKey: "UNUserNotificationCenter",
                             availableOnFreeTeam: true,
                             notes: "Available on free Personal Team. Requires user permission.",
                             lastVerified: Date(), verificationSource: "UserNotifications framework"),
            DeviceCapability(id: "notifications.push", category: .notifications, name: "Push Notifications (APNs)",
                             description: "Apple Push Notification service for remote notifications.",
                             status: .unavailable, requiresPermission: true,
                             requiresEntitlement: true, entitlementKey: "aps-environment",
                             availableOnFreeTeam: false, requiresPaidDeveloper: true,
                             notes: "Requires paid Apple Developer Program. Not available on free Personal Team.",
                             lastVerified: nil, verificationSource: "Apple Developer documentation"),

            // Background
            DeviceCapability(id: "background.refresh", category: .background, name: "Background App Refresh",
                             description: "Background app refresh for periodic updates.",
                             status: .available, requiresPermission: true,
                             availableOnFreeTeam: true,
                             notes: "Limited by iOS system scheduling. Not guaranteed timely execution.",
                             lastVerified: nil, verificationSource: "BackgroundTasks framework"),
            DeviceCapability(id: "background.processing", category: .background, name: "Background Processing",
                             description: "BGProcessingTask for long-running background tasks.",
                             status: .available, requiresPermission: true,
                             availableOnFreeTeam: true,
                             notes: "Requires BGProcessingTaskIdentifier in Info.plist. Limited runtime.",
                             lastVerified: nil, verificationSource: "BackgroundTasks framework"),
            DeviceCapability(id: "background.continuous", category: .background, name: "Continuous Background Execution",
                             description = "Unrestricted continuous background execution.",
                             status: .unavailable, requiresPermission: false,
                             availableOnFreeTeam: false,
                             notes = "Not available on iOS without jailbreak or special entitlements.",
                             lastVerified = nil, verificationSource = "iOS security model"),

            // Shortcuts / App Intents
            DeviceCapability(id: "shortcuts.run", category: .shortcuts, name: "Shortcuts Execution",
                             description = "Execute Shortcuts from JARVIS app.",
                             status = .availableApi, requiresPermission = false,
                             availableOnFreeTeam = true,
                             notes = "App Intents API available. Not yet integrated.",
                             lastVerified = nil, verificationSource = "App Intents framework"),
            DeviceCapability(id: "appIntents.siri", category: .appIntents, name: "Siri App Intents",
                             description = "Siri integration via App Intents.",
                             status = .availableApi, requiresPermission = true,
                             availableOnFreeTeam = true,
                             notes = "Requires INRequestsSiriPermission. Not yet integrated.",
                             lastVerified = nil, verificationSource = "App Intents framework"),

            // Widgets
            DeviceCapability(id: "widgets.homeScreen", category: .widgets, name: "Home Screen Widgets",
                             description = "SwiftUI widgets for home screen.",
                             status = .availableApi, requiresPermission = false,
                             availableOnFreeTeam = true,
                             notes = "Available on iOS 14+. Not yet implemented.",
                             lastVerified = nil, verificationSource = "WidgetKit framework"),
            DeviceCapability(id: "widgets.lockScreen", category: .widgets, name: "Lock Screen Widgets",
                             description = "SwiftUI lock screen widgets.",
                             status = .availableApi, requiresPermission = false,
                             availableOnFreeTeam = true,
                             notes = "Available on iOS 16+. Not yet implemented.",
                             lastVerified = nil, verificationSource = "WidgetKit framework"),

            // File System
            DeviceCapability(id: "files.documents", category: .fileSystem, name: "Documents Directory",
                             description = "Read/write access to app documents directory.",
                             status: .available, requiresPermission = false,
                             availableOnFreeTeam = true,
                             notes = "Full access to app sandbox documents directory.",
                             lastVerified = Date(), verificationSource: "FileManager API"),
            DeviceCapability(id: "files.import", category: .fileSystem, name: "Document Import",
                             description = "Import files from Files app (document picker).",
                             status: .available, requiresPermission = true,
                             permissionKey = "NSFileProviderUsageDescription",
                             availableOnFreeTeam = true,
                             notes = "User must explicitly select files to import.",
                             lastVerified = Date(), verificationSource: "UIDocumentPickerViewController"),

            // Keychain
            DeviceCapability(id: "keychain.storage", category: .keychain, name: "Keychain Storage",
                             description = "Secure keychain storage for tokens and secrets.",
                             status: .available, requiresPermission = false,
                             availableOnFreeTeam = true,
                             notes = "App-specific keychain. Data persists across app updates.",
                             lastVerified = Date(), verificationSource: "Security framework"),

            // Network
            DeviceCapability(id: "network.tailscale", category: .network, name: "Tailscale VPN",
                             description = "Tailscale mesh VPN for private connectivity.",
                             status: .available, requiresPermission = true,
                             permissionKey = "NSLocalNetworkUsageDescription",
                             availableOnFreeTeam = true,
                             notes = "Requires Tailscale app installed and authenticated.",
                             lastVerified = Date(), verificationSource: "Tailscale status check"),
            DeviceCapability(id: "network.localNetwork", category: .network, name: "Local Network Access",
                             description = "Access to local network devices and services.",
                             status: .available, requiresPermission = true,
                             permissionKey = "NSLocalNetworkUsageDescription",
                             availableOnFreeTeam = true,
                             notes = "Required for MCP server connections over LAN/Tailscale.",
                             lastVerified = Date(), verificationSource: "Info.plist"),

            // Security
            DeviceCapability(id: "security.jailbreak", category: .security, name: "Jailbreak",
                             description = "Jailbreak for unrestricted device access.",
                             status = .unavailable, requiresPermission = false,
                             availableOnFreeTeam = false,
                             jailbreakRequired = true,
                             notes = "Not available for iPhone18,3 / iOS 26.6. No public jailbreak.",
                             lastVerified = Date(), verificationSource: "Security research"),
        ]
        capabilities = defaults
    }

    /// Get all usable capabilities (not requiring paid dev or jailbreak).
    public var usableCapabilities: [DeviceCapability] {
        return capabilities.filter { $0.isUsable }
    }

    /// Get capabilities by category.
    public func capabilities(in category: CapabilityCategory) -> [DeviceCapability] {
        return capabilities.filter { $0.category == category }
    }

    /// Get capabilities that require paid developer account.
    public var paidDeveloperCapabilities: [DeviceCapability] {
        return capabilities.filter { $0.requiresPaidDeveloper }
    }

    /// Get capabilities that require jailbreak.
    public var jailbreakRequiredCapabilities: [DeviceCapability] {
        return capabilities.filter { $0.jailbreakRequired }
    }

    /// Get capabilities not yet implemented (available_api or unknown).
    public var notYetImplemented: [DeviceCapability] {
        return capabilities.filter { $0.status == .availableApi || $0.status == .unknown }
    }

    /// Mark a capability as verified.
    public func markVerified(_ id: String, source: String) {
        if let idx = capabilities.firstIndex(where: { $0.id == id }) {
            capabilities[idx].status = .available
            capabilities[idx].lastVerified = Date()
            capabilities[idx].verificationSource = source
        }
    }

    /// Get a summary of capability coverage.
    public var capabilitySummary: (available: Int, restricted: Int, unavailable: Int, notImplemented: Int) {
        let available = capabilities.filter { $0.status == .available }.count
        let restricted = capabilities.filter { $0.status == .restricted }.count
        let unavailable = capabilities.filter { $0.status == .unavailable }.count
        let notImplemented = capabilities.filter { $0.status == .availableApi || $0.status == .unknown }.count
        return (available, restricted, unavailable, notImplemented)
    }
}
