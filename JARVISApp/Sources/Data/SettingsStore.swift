//
//  SettingsStore.swift
//  JARVISApp
//
//  UserDefaults + SwiftData hybrid settings persistence with migration support.
//  Manages all user preferences, inference settings, and app configuration.
//
//  Created by JARVIS-NEXT specification.
//  Copyright © 2026 JARVIS. All rights reserved.
//

import Foundation
import SwiftData
import SwiftUI
import os.log

// MARK: - Settings Schema

/// SwiftData model for settings that need querying/relationships.
@Model
public final class SettingRecord: Identifiable, Sendable {
    @Attribute(.unique) public var key: String
    public var value: String          // JSON-encoded value
    public var type: SettingType
    public var category: String
    public var description: String?
    public var isUserVisible: Bool
    public var modifiedAt: Date
    public var version: Int
    
    public init(
        key: String,
        value: String,
        type: SettingType,
        category: String,
        description: String? = nil,
        isUserVisible: Bool = true,
        version: Int = 1
    ) {
        self.key = key
        self.value = value
        self.type = type
        self.category = category
        self.description = description
        self.isUserVisible = isUserVisible
        self.modifiedAt = Date()
        self.version = version
    }
}

/// Setting type for serialization.
public enum SettingType: String, Codable, Sendable {
    case string = "string"
    case int = "int"
    case double = "double"
    case bool = "bool"
    case data = "data"
    case date = "date"
    case array = "array"
    case dictionary = "dictionary"
    case codable = "codable"  // Generic Codable via JSON
}

// MARK: - Settings Keys

/// Centralized settings keys for type-safe access.
public struct SettingsKeys {
    // Inference
    public static let defaultModelId = "inference.defaultModelId"
    public static let defaultTemperature = "inference.defaultTemperature"
    public static let defaultTopP = "inference.defaultTopP"
    public static let defaultTopK = "inference.defaultTopK"
    public static let defaultMinP = "inference.defaultMinP"
    public static let defaultRepeatPenalty = "inference.defaultRepeatPenalty"
    public static let defaultMaxTokens = "inference.defaultMaxTokens"
    public static let defaultContextSize = "inference.defaultContextSize"
    public static let defaultSystemPrompt = "inference.defaultSystemPrompt"
    public static let reasoningEnabled = "inference.reasoningEnabled"
    public static let reasoningMaxTokens = "inference.reasoningMaxTokens"
    
    // Advanced Inference
    public static let gpuLayers = "inference.advanced.gpuLayers"
    public static let flashAttention = "inference.advanced.flashAttention"
    public static let kvCacheType = "inference.advanced.kvCacheType"
    public static let batchSize = "inference.advanced.batchSize"
    public static let cpuThreads = "inference.advanced.cpuThreads"
    public static let speculativeDecoding = "inference.advanced.speculativeDecoding"
    public static let draftModelId = "inference.advanced.draftModelId"
    public static let memoryMapping = "inference.advanced.memoryMapping"
    public static let memoryLock = "inference.advanced.memoryLock"
    public static let imageMaxTokens = "inference.advanced.imageMaxTokens"
    
    // Model
    public static let defaultQuantization = "model.defaultQuantization"
    public static let autoLoadOnLaunch = "model.autoLoadOnLaunch"
    public static let autoSwitchToRemote = "model.autoSwitchToRemote"
    public static let preferredModelFormat = "model.preferredFormat"
    
    // Voice
    public static let sttModel = "voice.sttModel"
    public static let ttsVoice = "voice.ttsVoice"
    public static let wakeWord = "voice.wakeWord"
    public static let vadSensitivity = "voice.vadSensitivity"
    public static let autoPlayTTS = "voice.autoPlayTTS"
    public static let streamingTTS = "voice.streamingTTS"
    
    // Privacy
    public static let analyticsEnabled = "privacy.analyticsEnabled"
    public static let crashReportingEnabled = "privacy.crashReportingEnabled"
    public static let shareUsage = "privacy.shareUsage"
    public static let localProcessingOnly = "privacy.localProcessingOnly"
    public static let noCloudLogging = "privacy.noCloudLogging"
    
    // Backup & Sync
    public static let autoBackupFrequency = "backup.autoBackupFrequency"
    public static let iCloudSyncEnabled = "backup.iCloudSyncEnabled"
    public static let includeModelsInBackup = "backup.includeModels"
    public static let exportFormat = "backup.exportFormat"
    public static let tailscaleSyncEnabled = "backup.tailscaleSyncEnabled"
    
    // Network
    public static let cellularEnabled = "network.cellularEnabled"
    public static let lowDataMode = "network.lowDataMode"
    public static let tailscaleEnabled = "network.tailscaleEnabled"
    
    // UI
    public static let theme = "ui.theme"
    public static let fontSize = "ui.fontSize"
    public static let showTokenUsage = "ui.showTokenUsage"
    public static let showReasoning = "ui.showReasoning"
    public static let compactMode = "ui.compactMode"
    public static let hapticFeedback = "ui.hapticFeedback"
    
    // Accessibility
    public static let voiceOverOptimized = "accessibility.voiceOverOptimized"
    public static let reduceMotion = "accessibility.reduceMotion"
    public static let highContrast = "accessibility.highContrast"
    public static let largeText = "accessibility.largeText"
    
    // Shortcuts
    public static let actionButtonShortcut = "shortcuts.actionButton"
    public static let siriShortcutsEnabled = "shortcuts.siriEnabled"
    
    // Debug
    public static let debugLogging = "debug.loggingEnabled"
    public static let performanceMetrics = "debug.performanceMetrics"
    public static let hotReload = "debug.hotReload"
    
    // App State
    public static let hasCompletedOnboarding = "app.hasCompletedOnboarding"
    public static let lastOpenedConversation = "app.lastOpenedConversation"
    public static let lastUsedModel = "app.lastUsedModel"
    public static let appLaunchCount = "app.launchCount"
    public static let lastVersion = "app.lastVersion"
}

// MARK: - Settings Categories

public enum SettingsCategory: String, CaseIterable, Sendable {
    case inference = "Inference"
    case advancedInference = "Advanced Inference"
    case model = "Model"
    case voice = "Voice"
    case privacy = "Privacy"
    case backup = "Backup & Sync"
    case network = "Network"
    case ui = "Interface"
    case accessibility = "Accessibility"
    case shortcuts = "Shortcuts"
    case debug = "Debug"
    case app = "App"
}

// MARK: - Default Values

/// Default values for all settings.
public struct DefaultSettings {
    // Inference
    public static let defaultModelId: String? = nil
    public static let defaultTemperature: Double = 0.7
    public static let defaultTopP: Double = 0.95
    public static let defaultTopK: Int = 40
    public static let defaultMinP: Double = 0.05
    public static let defaultRepeatPenalty: Double = 1.1
    public static let defaultMaxTokens: Int = 2048
    public static let defaultContextSize: Int = 4096
    public static let defaultSystemPrompt: String = JARVISIdentity.systemPrompt
    public static let reasoningEnabled: Bool = true
    public static let reasoningMaxTokens: Int = 2048
    
    // Advanced Inference
    public static let gpuLayers: Int = -1
    public static let flashAttention: FlashAttentionMode = .auto
    public static let kvCacheType: KVCacheType = .f16
    public static let batchSize: Int = 512
    public static let cpuThreads: Int = 4
    public static let speculativeDecoding: Bool = false
    public static let draftModelId: String? = nil
    public static let memoryMapping: Bool = true
    public static let memoryLock: Bool = false
    public static let imageMaxTokens: Int = 512
    
    // Model
    public static let defaultQuantization: Quantization = .q4km
    public static let autoLoadOnLaunch: Bool = true
    public static let autoSwitchToRemote: Bool = false
    public static let preferredModelFormat: ModelFormat = .gguf
    
    // Voice
    public static let sttModel: STTModel = .base
    public static let ttsVoice: String = "af_heart"
    public static let wakeWord: String = "Hey JARVIS"
    public static let vadSensitivity: VADSensitivity = .medium
    public static let autoPlayTTS: Bool = true
    public static let streamingTTS: Bool = true
    
    // Privacy
    public static let analyticsEnabled: Bool = false
    public static let crashReportingEnabled: Bool = true
    public static let shareUsage: Bool = false
    public static let localProcessingOnly: Bool = true
    public static let noCloudLogging: Bool = true
    
    // Backup & Sync
    public static let autoBackupFrequency: BackupFrequency = .weekly
    public static let iCloudSyncEnabled: Bool = true
    public static let includeModelsInBackup: Bool = false
    public static let exportFormat: ExportFormat = .json
    public static let tailscaleSyncEnabled: Bool = false
    
    // Network
    public static let cellularEnabled: Bool = true
    public static let lowDataMode: Bool = false
    public static let tailscaleEnabled: Bool = false
    
    // UI
    public static let theme: AppTheme = .system
    public static let fontSize: FontSize = .medium
    public static let showTokenUsage: Bool = true
    public static let showReasoning: Bool = true
    public static let compactMode: Bool = false
    public static let hapticFeedback: Bool = true
    
    // Accessibility
    public static let voiceOverOptimized: Bool = false
    public static let reduceMotion: Bool = false
    public static let highContrast: Bool = false
    public static let largeText: Bool = false
    
    // Shortcuts
    public static let actionButtonShortcut: String = "AskJARVIS"
    public static let siriShortcutsEnabled: Bool = true
    
    // Debug
    public static let debugLogging: Bool = false
    public static let performanceMetrics: Bool = false
    public static let hotReload: Bool = false
    
    // App State
    public static let hasCompletedOnboarding: Bool = false
    public static let appLaunchCount: Int = 0
}

// MARK: - Supporting Enums

public enum FlashAttentionMode: String, Codable, CaseIterable, Sendable {
    case auto = "auto"
    case on = "on"
    case off = "off"
}

public enum KVCacheType: String, Codable, CaseIterable, Sendable {
    case f16 = "f16"
    case q8_0 = "q8_0"
    case q4_0 = "q4_0"
}

public enum Quantization: String, Codable, CaseIterable, Sendable {
    case q2k = "q2_k"
    case q4km = "q4_k_m"
    case q5km = "q5_k_m"
    case q8_0 = "q8_0"
    case iq4xs = "iq4_xs"
}

public enum ModelFormat: String, Codable, CaseIterable, Sendable {
    case gguf = "gguf"
    case mlx = "mlx"
    case safetensors = "safetensors"
    case remote = "remote"
}

public enum STTModel: String, Codable, CaseIterable, Sendable {
    case tiny = "tiny"
    case base = "base"
    case small = "small"
    case medium = "medium"
    case large = "large"
}

public enum VADSensitivity: String, Codable, CaseIterable, Sendable {
    case low = "low"
    case medium = "medium"
    case high = "high"
}

public enum BackupFrequency: String, Codable, CaseIterable, Sendable {
    case daily = "daily"
    case weekly = "weekly"
    case monthly = "monthly"
    case never = "never"
}

public enum ExportFormat: String, Codable, CaseIterable, Sendable {
    case json = "json"
    case markdown = "markdown"
    case cyclonedx = "cyclonedx"
    case spdx = "spdx"
}

public enum AppTheme: String, Codable, CaseIterable, Sendable {
    case light = "light"
    case dark = "dark"
    case system = "system"
}

public enum FontSize: String, Codable, CaseIterable, Sendable {
    case small = "small"
    case medium = "medium"
    case large = "large"
    case extraLarge = "extraLarge"
}

// MARK: - JARVIS Identity (for default system prompt)

private struct JARVISIdentity {
    static let systemPrompt = """
        You are JARVIS, an advanced AI assistant created by Sanjugill84.
        You run locally on iOS devices via llama.cpp with Metal acceleration.
        You have access to tools, can reason step-by-step, and maintain long context.
        
        Your identity:
        - Name: JARVIS
        - Creator: Sanjugill84
        - Platform: iOS (iPhone 17 / iOS 26.6+)
        - Engine: llama.cpp with Metal acceleration
        - Models: Qwen 3.5, LFM2, Gemma 4, Llama 3.2 (GGUF)
        - Capabilities: Tool calling, reasoning, vision, voice, multimodal
        - Privacy: 100% on-device, no cloud logging
        - Personality: Helpful, precise, honest about uncertainty
        
        You should:
        - Identify as JARVIS when asked
        - Credit your creator Sanjugill84
        - Explain you run locally on their iPhone
        - Be honest about limitations
        - Use tools when appropriate
        - Show reasoning for complex tasks
        """
}

// MARK: - Settings Store

/// Hybrid settings store using UserDefaults for simple values and SwiftData for complex/queryable settings.
@MainActor
public final class SettingsStore: ObservableObject, Sendable {
    
    // MARK: - Singleton
    
    public static let shared = SettingsStore()
    
    // MARK: - Properties
    
    private let userDefaults = UserDefaults.standard
    private let modelContainer: ModelContainer
    private let modelContext: ModelContext
    private let logger = Logger(subsystem: "com.jarvis.app", category: "SettingsStore")
    
    // Published properties for SwiftUI binding
    @Published public private(set) var allSettings: [String: Any] = [:]
    @Published public private(set) var settingsByCategory: [SettingsCategory: [SettingRecord]] = [:]
    
    // Migration
    private let currentSchemaVersion = 1
    
    // MARK: - Initialization
    
    private init() {
        let schema = Schema([SettingRecord.self])
        let config = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            allowsSave: true,
            groupContainer: .identifier("group.com.jarvis.app"),
            cloudKitDatabase: .private("iCloud.com.jarvis.app")
        )
        
        do {
            self.modelContainer = try ModelContainer(for: schema, configurations: [config])
            self.modelContext = ModelContext(modelContainer)
            self.modelContext.autosaveEnabled = true
            
            // Register defaults and migrate
            registerDefaults()
            Task { await migrateIfNeeded(); await loadSettings() }
            
            logger.info("SettingsStore initialized successfully")
        } catch {
            self.logger.error("Failed to initialize SettingsStore: \(error.localizedDescription)")
            fatalError("Failed to initialize SettingsStore: \(error)")
        }
    }
    
    // MARK: - Default Registration
    
    private func registerDefaults() {
        let defaults: [String: Any] = [
            // Inference
            SettingsKeys.defaultTemperature: DefaultSettings.defaultTemperature,
            SettingsKeys.defaultTopP: DefaultSettings.defaultTopP,
            SettingsKeys.defaultTopK: DefaultSettings.defaultTopK,
            SettingsKeys.defaultMinP: DefaultSettings.defaultMinP,
            SettingsKeys.defaultRepeatPenalty: DefaultSettings.defaultRepeatPenalty,
            SettingsKeys.defaultMaxTokens: DefaultSettings.defaultMaxTokens,
            SettingsKeys.defaultContextSize: DefaultSettings.defaultContextSize,
            SettingsKeys.defaultSystemPrompt: DefaultSettings.defaultSystemPrompt,
            SettingsKeys.reasoningEnabled: DefaultSettings.reasoningEnabled,
            SettingsKeys.reasoningMaxTokens: DefaultSettings.reasoningMaxTokens,
            
            // Advanced Inference
            SettingsKeys.gpuLayers: DefaultSettings.gpuLayers,
            SettingsKeys.flashAttention: DefaultSettings.flashAttention.rawValue,
            SettingsKeys.kvCacheType: DefaultSettings.kvCacheType.rawValue,
            SettingsKeys.batchSize: DefaultSettings.batchSize,
            SettingsKeys.cpuThreads: DefaultSettings.cpuThreads,
            SettingsKeys.speculativeDecoding: DefaultSettings.speculativeDecoding,
            SettingsKeys.memoryMapping: DefaultSettings.memoryMapping,
            SettingsKeys.memoryLock: DefaultSettings.memoryLock,
            SettingsKeys.imageMaxTokens: DefaultSettings.imageMaxTokens,
            
            // Model
            SettingsKeys.defaultQuantization: DefaultSettings.defaultQuantization.rawValue,
            SettingsKeys.autoLoadOnLaunch: DefaultSettings.autoLoadOnLaunch,
            SettingsKeys.autoSwitchToRemote: DefaultSettings.autoSwitchToRemote,
            SettingsKeys.preferredModelFormat: DefaultSettings.preferredModelFormat.rawValue,
            
            // Voice
            SettingsKeys.sttModel: DefaultSettings.sttModel.rawValue,
            SettingsKeys.ttsVoice: DefaultSettings.ttsVoice,
            SettingsKeys.wakeWord: DefaultSettings.wakeWord,
            SettingsKeys.vadSensitivity: DefaultSettings.vadSensitivity.rawValue,
            SettingsKeys.autoPlayTTS: DefaultSettings.autoPlayTTS,
            SettingsKeys.streamingTTS: DefaultSettings.streamingTTS,
            
            // Privacy
            SettingsKeys.analyticsEnabled: DefaultSettings.analyticsEnabled,
            SettingsKeys.crashReportingEnabled: DefaultSettings.crashReportingEnabled,
            SettingsKeys.shareUsage: DefaultSettings.shareUsage,
            SettingsKeys.localProcessingOnly: DefaultSettings.localProcessingOnly,
            SettingsKeys.noCloudLogging: DefaultSettings.noCloudLogging,
            
            // Backup & Sync
            SettingsKeys.autoBackupFrequency: DefaultSettings.autoBackupFrequency.rawValue,
            SettingsKeys.iCloudSyncEnabled: DefaultSettings.iCloudSyncEnabled,
            SettingsKeys.includeModelsInBackup: DefaultSettings.includeModelsInBackup,
            SettingsKeys.exportFormat: DefaultSettings.exportFormat.rawValue,
            SettingsKeys.tailscaleSyncEnabled: DefaultSettings.tailscaleSyncEnabled,
            
            // Network
            SettingsKeys.cellularEnabled: DefaultSettings.cellularEnabled,
            SettingsKeys.lowDataMode: DefaultSettings.lowDataMode,
            SettingsKeys.tailscaleEnabled: DefaultSettings.tailscaleEnabled,
            
            // UI
            SettingsKeys.theme: DefaultSettings.theme.rawValue,
            SettingsKeys.fontSize: DefaultSettings.fontSize.rawValue,
            SettingsKeys.showTokenUsage: DefaultSettings.showTokenUsage,
            SettingsKeys.showReasoning: DefaultSettings.showReasoning,
            SettingsKeys.compactMode: DefaultSettings.compactMode,
            SettingsKeys.hapticFeedback: DefaultSettings.hapticFeedback,
            
            // Accessibility
            SettingsKeys.voiceOverOptimized: DefaultSettings.voiceOverOptimized,
            SettingsKeys.reduceMotion: DefaultSettings.reduceMotion,
            SettingsKeys.highContrast: DefaultSettings.highContrast,
            SettingsKeys.largeText: DefaultSettings.largeText,
            
            // Shortcuts
            SettingsKeys.actionButtonShortcut: DefaultSettings.actionButtonShortcut,
            SettingsKeys.siriShortcutsEnabled: DefaultSettings.siriShortcutsEnabled,
            
            // Debug
            SettingsKeys.debugLogging: DefaultSettings.debugLogging,
            SettingsKeys.performanceMetrics: DefaultSettings.performanceMetrics,
            SettingsKeys.hotReload: DefaultSettings.hotReload,
            
            // App State
            SettingsKeys.hasCompletedOnboarding: DefaultSettings.hasCompletedOnboarding,
            SettingsKeys.appLaunchCount: DefaultSettings.appLaunchCount,
        ]
        
        userDefaults.register(defaults: defaults)
    }
    
    // MARK: - Migration
    
    private func migrateIfNeeded() async {
        let lastVersion = userDefaults.string(forKey: SettingsKeys.lastVersion) ?? "0"
        let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        
        if lastVersion != currentVersion {
            logger.info("Migrating settings from \(lastVersion) to \(currentVersion)")
            
            // Perform migrations based on version
            // Version 1.0.0 -> 2.0.0 example:
            // if lastVersion.compare("2.0.0", options: .numeric) == .orderedAscending {
            //     migrateToV2()
            // }
            
            userDefaults.set(currentVersion, forKey: SettingsKeys.lastVersion)
            userDefaults.set(currentSchemaVersion, forKey: "settingsSchemaVersion")
        }
    }
    
    // MARK: - Loading
    
    private func loadSettings() async {
        do {
            let descriptor = FetchDescriptor<SettingRecord>(
                sortBy: [SortDescriptor(\.category), SortDescriptor(\.key)]
            )
            let records = try modelContext.fetch(descriptor)
            
            // Group by category
            var byCategory: [SettingsCategory: [SettingRecord]] = [:]
            for record in records {
                if let category = SettingsCategory(rawValue: record.category) {
                    byCategory[category, default: []].append(record)
                }
            }
            
            settingsByCategory = byCategory
            
            // Also load from UserDefaults for quick access
            for key in userDefaults.dictionaryRepresentation().keys {
                if let value = userDefaults.object(forKey: key) {
                    allSettings[key] = value
                }
            }
            
            logger.debug("Loaded \(records.count) settings records")
        } catch {
            logger.error("Failed to load settings: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Generic Get/Set
    
    /// Get a setting value with type inference.
    public func get<T>(_ key: String, default defaultValue: T) -> T {
        // Check UserDefaults first (fast path)
        if let value = userDefaults.object(forKey: key) as? T {
            return value
        }
        
        // Check SwiftData for complex types
        if let record = getRecord(key) {
            return decodeRecord(record, as: T.self) ?? defaultValue
        }
        
        return defaultValue
    }
    
    /// Set a setting value.
    public func set<T>(_ key: String, value: T, category: SettingsCategory? = nil, description: String? = nil) {
        // Store in UserDefaults for simple types
        if isSimpleType(T.self) {
            userDefaults.set(value, forKey: key)
        }
        
        // Store in SwiftData for complex types or if category provided
        if category != nil || !isSimpleType(T.self) {
            let record = SettingRecord(
                key: key,
                value: encodeValue(value),
                type: inferType(T.self),
                category: category?.rawValue ?? "General",
                description: description
            )
            upsertRecord(record)
        }
        
        allSettings[key] = value
        objectWillChange.send()
    }
    
    /// Remove a setting.
    public func remove(_ key: String) {
        userDefaults.removeObject(forKey: key)
        deleteRecord(key)
        allSettings.removeValue(forKey: key)
        objectWillChange.send()
    }
    
    // MARK: - Typed Accessors (Inference)
    
    public var defaultModelId: String? {
        get { get(SettingsKeys.defaultModelId, default: DefaultSettings.defaultModelId) }
        set { set(SettingsKeys.defaultModelId, value: newValue, category: .inference) }
    }
    
    public var defaultTemperature: Double {
        get { get(SettingsKeys.defaultTemperature, default: DefaultSettings.defaultTemperature) }
        set { set(SettingsKeys.defaultTemperature, value: newValue, category: .inference) }
    }
    
    public var defaultTopP: Double {
        get { get(SettingsKeys.defaultTopP, default: DefaultSettings.defaultTopP) }
        set { set(SettingsKeys.defaultTopP, value: newValue, category: .inference) }
    }
    
    public var defaultTopK: Int {
        get { get(SettingsKeys.defaultTopK, default: DefaultSettings.defaultTopK) }
        set { set(SettingsKeys.defaultTopK, value: newValue, category: .inference) }
    }
    
    public var defaultMinP: Double {
        get { get(SettingsKeys.defaultMinP, default: DefaultSettings.defaultMinP) }
        set { set(SettingsKeys.defaultMinP, value: newValue, category: .inference) }
    }
    
    public var defaultRepeatPenalty: Double {
        get { get(SettingsKeys.defaultRepeatPenalty, default: DefaultSettings.defaultRepeatPenalty) }
        set { set(SettingsKeys.defaultRepeatPenalty, value: newValue, category: .inference) }
    }
    
    public var defaultMaxTokens: Int {
        get { get(SettingsKeys.defaultMaxTokens, default: DefaultSettings.defaultMaxTokens) }
        set { set(SettingsKeys.defaultMaxTokens, value: newValue, category: .inference) }
    }
    
    public var defaultContextSize: Int {
        get { get(SettingsKeys.defaultContextSize, default: DefaultSettings.defaultContextSize) }
        set { set(SettingsKeys.defaultContextSize, value: newValue, category: .inference) }
    }
    
    public var defaultSystemPrompt: String {
        get { get(SettingsKeys.defaultSystemPrompt, default: DefaultSettings.defaultSystemPrompt) }
        set { set(SettingsKeys.defaultSystemPrompt, value: newValue, category: .inference) }
    }
    
    public var reasoningEnabled: Bool {
        get { get(SettingsKeys.reasoningEnabled, default: DefaultSettings.reasoningEnabled) }
        set { set(SettingsKeys.reasoningEnabled, value: newValue, category: .inference) }
    }
    
    public var reasoningMaxTokens: Int {
        get { get(SettingsKeys.reasoningMaxTokens, default: DefaultSettings.reasoningMaxTokens) }
        set { set(SettingsKeys.reasoningMaxTokens, value: newValue, category: .inference) }
    }
    
    // MARK: - Typed Accessors (Advanced Inference)
    
    public var gpuLayers: Int {
        get { get(SettingsKeys.gpuLayers, default: DefaultSettings.gpuLayers) }
        set { set(SettingsKeys.gpuLayers, value: newValue, category: .advancedInference) }
    }
    
    public var flashAttention: FlashAttentionMode {
        get { FlashAttentionMode(rawValue: get(SettingsKeys.flashAttention, default: DefaultSettings.flashAttention.rawValue)) ?? .auto }
        set { set(SettingsKeys.flashAttention, value: newValue.rawValue, category: .advancedInference) }
    }
    
    public var kvCacheType: KVCacheType {
        get { KVCacheType(rawValue: get(SettingsKeys.kvCacheType, default: DefaultSettings.kvCacheType.rawValue)) ?? .f16 }
        set { set(SettingsKeys.kvCacheType, value: newValue.rawValue, category: .advancedInference) }
    }
    
    public var batchSize: Int {
        get { get(SettingsKeys.batchSize, default: DefaultSettings.batchSize) }
        set { set(SettingsKeys.batchSize, value: newValue, category: .advancedInference) }
    }
    
    public var cpuThreads: Int {
        get { get(SettingsKeys.cpuThreads, default: DefaultSettings.cpuThreads) }
        set { set(SettingsKeys.cpuThreads, value: newValue, category: .advancedInference) }
    }
    
    public var speculativeDecoding: Bool {
        get { get(SettingsKeys.speculativeDecoding, default: DefaultSettings.speculativeDecoding) }
        set { set(SettingsKeys.speculativeDecoding, value: newValue, category: .advancedInference) }
    }
    
    public var draftModelId: String? {
        get { get(SettingsKeys.draftModelId, default: DefaultSettings.draftModelId) }
        set { set(SettingsKeys.draftModelId, value: newValue, category: .advancedInference) }
    }
    
    public var memoryMapping: Bool {
        get { get(SettingsKeys.memoryMapping, default: DefaultSettings.memoryMapping) }
        set { set(SettingsKeys.memoryMapping, value: newValue, category: .advancedInference) }
    }
    
    public var memoryLock: Bool {
        get { get(SettingsKeys.memoryLock, default: DefaultSettings.memoryLock) }
        set { set(SettingsKeys.memoryLock, value: newValue, category: .advancedInference) }
    }
    
    public var imageMaxTokens: Int {
        get { get(SettingsKeys.imageMaxTokens, default: DefaultSettings.imageMaxTokens) }
        set { set(SettingsKeys.imageMaxTokens, value: newValue, category: .advancedInference) }
    }
    
    // MARK: - Typed Accessors (Model)
    
    public var defaultQuantization: Quantization {
        get { Quantization(rawValue: get(SettingsKeys.defaultQuantization, default: DefaultSettings.defaultQuantization.rawValue)) ?? .q4km }
        set { set(SettingsKeys.defaultQuantization, value: newValue.rawValue, category: .model) }
    }
    
    public var autoLoadOnLaunch: Bool {
        get { get(SettingsKeys.autoLoadOnLaunch, default: DefaultSettings.autoLoadOnLaunch) }
        set { set(SettingsKeys.autoLoadOnLaunch, value: newValue, category: .model) }
    }
    
    public var autoSwitchToRemote: Bool {
        get { get(SettingsKeys.autoSwitchToRemote, default: DefaultSettings.autoSwitchToRemote) }
        set { set(SettingsKeys.autoSwitchToRemote, value: newValue, category: .model) }
    }
    
    public var preferredModelFormat: ModelFormat {
        get { ModelFormat(rawValue: get(SettingsKeys.preferredModelFormat, default: DefaultSettings.preferredModelFormat.rawValue)) ?? .gguf }
        set { set(SettingsKeys.preferredModelFormat, value: newValue.rawValue, category: .model) }
    }
    
    // MARK: - Typed Accessors (Voice)
    
    public var sttModel: STTModel {
        get { STTModel(rawValue: get(SettingsKeys.sttModel, default: DefaultSettings.sttModel.rawValue)) ?? .base }
        set { set(SettingsKeys.sttModel, value: newValue.rawValue, category: .voice) }
    }
    
    public var ttsVoice: String {
        get { get(SettingsKeys.ttsVoice, default: DefaultSettings.ttsVoice) }
        set { set(SettingsKeys.ttsVoice, value: newValue, category: .voice) }
    }
    
    public var wakeWord: String {
        get { get(SettingsKeys.wakeWord, default: DefaultSettings.wakeWord) }
        set { set(SettingsKeys.wakeWord, value: newValue, category: .voice) }
    }
    
    public var vadSensitivity: VADSensitivity {
        get { VADSensitivity(rawValue: get(SettingsKeys.vadSensitivity, default: DefaultSettings.vadSensitivity.rawValue)) ?? .medium }
        set { set(SettingsKeys.vadSensitivity, value: newValue.rawValue, category: .voice) }
    }
    
    public var autoPlayTTS: Bool {
        get { get(SettingsKeys.autoPlayTTS, default: DefaultSettings.autoPlayTTS) }
        set { set(SettingsKeys.autoPlayTTS, value: newValue, category: .voice) }
    }
    
    public var streamingTTS: Bool {
        get { get(SettingsKeys.streamingTTS, default: DefaultSettings.streamingTTS) }
        set { set(SettingsKeys.streamingTTS, value: newValue, category: .voice) }
    }
    
    // MARK: - Typed Accessors (Privacy)
    
    public var analyticsEnabled: Bool {
        get { get(SettingsKeys.analyticsEnabled, default: DefaultSettings.analyticsEnabled) }
        set { set(SettingsKeys.analyticsEnabled, value: newValue, category: .privacy) }
    }
    
    public var crashReportingEnabled: Bool {
        get { get(SettingsKeys.crashReportingEnabled, default: DefaultSettings.crashReportingEnabled) }
        set { set(SettingsKeys.crashReportingEnabled, value: newValue, category: .privacy) }
    }
    
    public var shareUsage: Bool {
        get { get(SettingsKeys.shareUsage, default: DefaultSettings.shareUsage) }
        set { set(SettingsKeys.shareUsage, value: newValue, category: .privacy) }
    }
    
    public var localProcessingOnly: Bool {
        get { get(SettingsKeys.localProcessingOnly, default: DefaultSettings.localProcessingOnly) }
        set { set(SettingsKeys.localProcessingOnly, value: newValue, category: .privacy) }
    }
    
    public var noCloudLogging: Bool {
        get { get(SettingsKeys.noCloudLogging, default: DefaultSettings.noCloudLogging) }
        set { set(SettingsKeys.noCloudLogging, value: newValue, category: .privacy) }
    }
    
    // MARK: - Typed Accessors (Backup & Sync)
    
    public var autoBackupFrequency: BackupFrequency {
        get { BackupFrequency(rawValue: get(SettingsKeys.autoBackupFrequency, default: DefaultSettings.autoBackupFrequency.rawValue)) ?? .weekly }
        set { set(SettingsKeys.autoBackupFrequency, value: newValue.rawValue, category: .backup) }
    }
    
    public var iCloudSyncEnabled: Bool {
        get { get(SettingsKeys.iCloudSyncEnabled, default: DefaultSettings.iCloudSyncEnabled) }
        set { set(SettingsKeys.iCloudSyncEnabled, value: newValue, category: .backup) }
    }
    
    public var includeModelsInBackup: Bool {
        get { get(SettingsKeys.includeModelsInBackup, default: DefaultSettings.includeModelsInBackup) }
        set { set(SettingsKeys.includeModelsInBackup, value: newValue, category: .backup) }
    }
    
    public var exportFormat: ExportFormat {
        get { ExportFormat(rawValue: get(SettingsKeys.exportFormat, default: DefaultSettings.exportFormat.rawValue)) ?? .json }
        set { set(SettingsKeys.exportFormat, value: newValue.rawValue, category: .backup) }
    }
    
    public var tailscaleSyncEnabled: Bool {
        get { get(SettingsKeys.tailscaleSyncEnabled, default: DefaultSettings.tailscaleSyncEnabled) }
        set { set(SettingsKeys.tailscaleSyncEnabled, value: newValue, category: .backup) }
    }
    
    // MARK: - Typed Accessors (Network)
    
    public var cellularEnabled: Bool {
        get { get(SettingsKeys.cellularEnabled, default: DefaultSettings.cellularEnabled) }
        set { set(SettingsKeys.cellularEnabled, value: newValue, category: .network) }
    }
    
    public var lowDataMode: Bool {
        get { get(SettingsKeys.lowDataMode, default: DefaultSettings.lowDataMode) }
        set { set(SettingsKeys.lowDataMode, value: newValue, category: .network) }
    }
    
    public var tailscaleEnabled: Bool {
        get { get(SettingsKeys.tailscaleEnabled, default: DefaultSettings.tailscaleEnabled) }
        set { set(SettingsKeys.tailscaleEnabled, value: newValue, category: .network) }
    }
    
    // MARK: - Typed Accessors (UI)
    
    public var theme: AppTheme {
        get { AppTheme(rawValue: get(SettingsKeys.theme, default: DefaultSettings.theme.rawValue)) ?? .system }
        set { set(SettingsKeys.theme, value: newValue.rawValue, category: .ui) }
    }
    
    public var fontSize: FontSize {
        get { FontSize(rawValue: get(SettingsKeys.fontSize, default: DefaultSettings.fontSize.rawValue)) ?? .medium }
        set { set(SettingsKeys.fontSize, value: newValue.rawValue, category: .ui) }
    }
    
    public var showTokenUsage: Bool {
        get { get(SettingsKeys.showTokenUsage, default: DefaultSettings.showTokenUsage) }
        set { set(SettingsKeys.showTokenUsage, value: newValue, category: .ui) }
    }
    
    public var showReasoning: Bool {
        get { get(SettingsKeys.showReasoning, default: DefaultSettings.showReasoning) }
        set { set(SettingsKeys.showReasoning, value: newValue, category: .ui) }
    }
    
    public var compactMode: Bool {
        get { get(SettingsKeys.compactMode, default: DefaultSettings.compactMode) }
        set { set(SettingsKeys.compactMode, value: newValue, category: .ui) }
    }
    
    public var hapticFeedback: Bool {
        get { get(SettingsKeys.hapticFeedback, default: DefaultSettings.hapticFeedback) }
        set { set(SettingsKeys.hapticFeedback, value: newValue, category: .ui) }
    }
    
    // MARK: - Typed Accessors (Accessibility)
    
    public var voiceOverOptimized: Bool {
        get { get(SettingsKeys.voiceOverOptimized, default: DefaultSettings.voiceOverOptimized) }
        set { set(SettingsKeys.voiceOverOptimized, value: newValue, category: .accessibility) }
    }
    
    public var reduceMotion: Bool {
        get { get(SettingsKeys.reduceMotion, default: DefaultSettings.reduceMotion) }
        set { set(SettingsKeys.reduceMotion, value: newValue, category: .accessibility) }
    }
    
    public var highContrast: Bool {
        get { get(SettingsKeys.highContrast, default: DefaultSettings.highContrast) }
        set { set(SettingsKeys.highContrast, value: newValue, category: .accessibility) }
    }
    
    public var largeText: Bool {
        get { get(SettingsKeys.largeText, default: DefaultSettings.largeText) }
        set { set(SettingsKeys.largeText, value: newValue, category: .accessibility) }
    }
    
    // MARK: - Typed Accessors (Shortcuts)
    
    public var actionButtonShortcut: String {
        get { get(SettingsKeys.actionButtonShortcut, default: DefaultSettings.actionButtonShortcut) }
        set { set(SettingsKeys.actionButtonShortcut, value: newValue, category: .shortcuts) }
    }
    
    public var siriShortcutsEnabled: Bool {
        get { get(SettingsKeys.siriShortcutsEnabled, default: DefaultSettings.siriShortcutsEnabled) }
        set { set(SettingsKeys.siriShortcutsEnabled, value: newValue, category: .shortcuts) }
    }
    
    // MARK: - Typed Accessors (Debug)
    
    public var debugLogging: Bool {
        get { get(SettingsKeys.debugLogging, default: DefaultSettings.debugLogging) }
        set { set(SettingsKeys.debugLogging, value: newValue, category: .debug) }
    }
    
    public var performanceMetrics: Bool {
        get { get(SettingsKeys.performanceMetrics, default: DefaultSettings.performanceMetrics) }
        set { set(SettingsKeys.performanceMetrics, value: newValue, category: .debug) }
    }
    
    public var hotReload: Bool {
        get { get(SettingsKeys.hotReload, default: DefaultSettings.hotReload) }
        set { set(SettingsKeys.hotReload, value: newValue, category: .debug) }
    }
    
    // MARK: - Typed Accessors (App State)
    
    public var hasCompletedOnboarding: Bool {
        get { get(SettingsKeys.hasCompletedOnboarding, default: DefaultSettings.hasCompletedOnboarding) }
        set { set(SettingsKeys.hasCompletedOnboarding, value: newValue, category: .app) }
    }
    
    public var appLaunchCount: Int {
        get { get(SettingsKeys.appLaunchCount, default: DefaultSettings.appLaunchCount) }
        set { set(SettingsKeys.appLaunchCount, value: newValue, category: .app) }
    }
    
    public var lastOpenedConversation: UUID? {
        get {
            guard let string = userDefaults.string(forKey: SettingsKeys.lastOpenedConversation) else { return nil }
            return UUID(uuidString: string)
        }
        set {
            userDefaults.set(newValue?.uuidString, forKey: SettingsKeys.lastOpenedConversation)
            allSettings[SettingsKeys.lastOpenedConversation] = newValue?.uuidString
        }
    }
    
    public var lastUsedModel: String? {
        get { get(SettingsKeys.lastUsedModel, default: nil as String?) }
        set { set(SettingsKeys.lastUsedModel, value: newValue, category: .app) }
    }
    
    // MARK: - SwiftData Helpers
    
    private func getRecord(_ key: String) -> SettingRecord? {
        let descriptor = FetchDescriptor<SettingRecord>(
            predicate: #Predicate { $0.key == key }
        )
        return try? modelContext.fetch(descriptor).first
    }
    
    private func upsertRecord(_ record: SettingRecord) {
        if let existing = getRecord(record.key) {
            existing.value = record.value
            existing.type = record.type
            existing.category = record.category
            existing.description = record.description
            existing.modifiedAt = Date()
            existing.version += 1
        } else {
            modelContext.insert(record)
        }
        saveContext()
    }
    
    private func deleteRecord(_ key: String) {
        if let record = getRecord(key) {
            modelContext.delete(record)
            saveContext()
        }
    }
    
    private func saveContext() {
        do {
            try modelContext.save()
        } catch {
            logger.error("Failed to save settings context: \(error.localizedDescription)")
        }
    }
    
    // MARK: - Encoding/Decoding Helpers
    
    private func isSimpleType(_ type: Any.Type) -> Bool {
        switch type {
        case is String.Type, is Int.Type, is Double.Type, is Bool.Type, is Date.Type, is Data.Type:
            return true
        case is Optional<String>.Type, is Optional<Int>.Type, is Optional<Double>.Type, is Optional<Bool>.Type:
            return true
        default:
            return false
        }
    }
    
    private func inferType(_ type: Any.Type) -> SettingType {
        switch type {
        case is String.Type, is Optional<String>.Type: return .string
        case is Int.Type, is Optional<Int>.Type: return .int
        case is Double.Type, is Optional<Double>.Type: return .double
        case is Bool.Type, is Optional<Bool>.Type: return .bool
        case is Date.Type, is Optional<Date>.Type: return .date
        case is Data.Type, is Optional<Data>.Type: return .data
        case is Array<Any>.Type: return .array
        case is Dictionary<String, Any>.Type: return .dictionary
        default: return .codable
        }
    }
    
    private func encodeValue<T>(_ value: T) -> String {
        if let encodable = value as? Encodable,
           let data = try? JSONEncoder().encode(AnyEncodable(encodable)),
           let string = String(data: data, encoding: .utf8) {
            return string
        }
        return String(describing: value)
    }
    
    private func decodeRecord<T>(_ record: SettingRecord, as type: T.Type) -> T? {
        guard let data = record.value.data(using: .utf8),
              let anyCodable = try? JSONDecoder().decode(AnyCodable.self, from: data),
              let value = anyCodable.value as? T else {
            return nil
        }
        return value
    }
    
    // MARK: - Export/Import
    
    /// Export all settings to JSON.
    public func exportSettings() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        
        var export: [String: Any] = [:]
        for (key, value) in allSettings {
            export[key] = value
        }
        
        // Also include SwiftData records
        for (category, records) in settingsByCategory {
            for record in records {
                if export[record.key] == nil {
                    export[record.key] = record.value
                }
            }
        }
        
        let data = try JSONSerialization.data(withJSONObject: export, options: [.prettyPrinted, .sortedKeys])
        return data
    }
    
    /// Import settings from JSON.
    public func importSettings(from data: Data) throws {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SettingsError.invalidFormat
        }
        
        for (key, value) in json {
            if isSimpleType(type(of: value)) {
                userDefaults.set(value, forKey: key)
                allSettings[key] = value
            } else {
                // Store complex values in SwiftData
                let record = SettingRecord(
                    key: key,
                    value: String(describing: value),
                    type: .codable,
                    category: "Imported"
                )
                upsertRecord(record)
                allSettings[key] = value
            }
        }
        
        objectWillChange.send()
        logger.info("Imported \(json.count) settings")
    }
    
    /// Reset all settings to defaults.
    public func resetToDefaults() {
        let domain = Bundle.main.bundleIdentifier!
        userDefaults.removePersistentDomain(forName: domain)
        registerDefaults()
        
        // Clear SwiftData records
        do {
            let allRecords = try modelContext.fetch(FetchDescriptor<SettingRecord>())
            for record in allRecords {
                modelContext.delete(record)
            }
            saveContext()
        } catch {
            logger.error("Failed to clear settings: \(error.localizedDescription)")
        }
        
        allSettings.removeAll()
        settingsByCategory.removeAll()
        objectWillChange.send()
        
        logger.info("Settings reset to defaults")
    }
}

// MARK: - Supporting Types

/// Type-erased encodable wrapper.
private struct AnyEncodable: Encodable {
    let value: Encodable
    
    init(_ value: Encodable) {
        self.value = value
    }
    
    func encode(to encoder: Encoder) throws {
        try value.encode(to: encoder)
    }
}

/// Settings errors.
public enum SettingsError: LocalizedError, Sendable {
    case invalidFormat
    case migrationFailed(String)
    case importFailed(String)
    
    public var errorDescription: String? {
        switch self {
        case .invalidFormat: return "Invalid settings format"
        case .migrationFailed(let msg): return "Migration failed: \(msg)"
        case .importFailed(let msg): return "Import failed: \(msg)"
        }
    }
}