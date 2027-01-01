import Foundation
import SwiftUI

/// Settings manager for JARVIS
@MainActor
final class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    // General
    @Published var appTheme: AppTheme = .system
    @Published var language: String = "en"
    @Published var hapticFeedbackEnabled: Bool = true
    @Published var reducedMotionEnabled: Bool = false

    // Inference
    @Published var defaultContextLength: Int = 4096
    @Published var defaultQuantization: String = "Q4_K_M"
    @Published var autoLoadLastModel: Bool = true
    @Published var enableGPUOffload: Bool = true
    @Published var enableANE: Bool = true

    // Voice
    @Published var voiceEnabled: Bool = true
    @Published var voiceLanguage: String = "en-US"
    @Published var voiceAutoSend: Bool = false
    @Published var sttEngine: STTEngine = .whisperKit
    @Published var ttsEngine: TTSEngine = .kokoro
    @Published var selectedTTSVoice: String = ""

    // Network
    @Published var mcpServerURL: String = "https://jarvis-ec2.taildddc83.ts.net:8766"
    @Published var mcpToken: String = ""
    @Published var autoConnectMCP: Bool = true
    @Published var connectionTimeout: TimeInterval = 30
    @Published var enableLocalNetwork: Bool = true

    // Privacy
    @Published var analyticsEnabled: Bool = false
    @Published var crashReportingEnabled: Bool = true
    @Published var dataRetentionDays: Int = 30
    @Published var autoDeleteConversations: Bool = false

    // Advanced
    @Published var developerMode: Bool = false
    @Published var showDebugInfo: Bool = false
    @Published var logLevel: LogLevel = .info

    private let userDefaults = UserDefaults.standard
    private let settingsKey = "JARVISSettings"

    private init() {}

    func initialize() {
        loadSettings()
    }

    func loadSettings() {
        if let data = userDefaults.data(forKey: settingsKey),
           let settings = try? JSONDecoder().decode(SettingsData.self, from: data) {
            applySettings(settings)
        }
    }

    func saveSettings() {
        let settings = SettingsData(
            appTheme: appTheme,
            language: language,
            hapticFeedbackEnabled: hapticFeedbackEnabled,
            reducedMotionEnabled: reducedMotionEnabled,
            defaultContextLength: defaultContextLength,
            defaultQuantization: defaultQuantization,
            autoLoadLastModel: autoLoadLastModel,
            enableGPUOffload: enableGPUOffload,
            enableANE: enableANE,
            voiceEnabled: voiceEnabled,
            voiceLanguage: voiceLanguage,
            voiceAutoSend: voiceAutoSend,
            sttEngine: sttEngine,
            ttsEngine: ttsEngine,
            selectedTTSVoice: selectedTTSVoice,
            mcpServerURL: mcpServerURL,
            mcpToken: mcpToken,
            autoConnectMCP: autoConnectMCP,
            connectionTimeout: connectionTimeout,
            enableLocalNetwork: enableLocalNetwork,
            analyticsEnabled: analyticsEnabled,
            crashReportingEnabled: crashReportingEnabled,
            dataRetentionDays: dataRetentionDays,
            autoDeleteConversations: autoDeleteConversations,
            developerMode: developerMode,
            showDebugInfo: showDebugInfo,
            logLevel: logLevel
        )

        if let data = try? JSONEncoder().encode(settings) {
            userDefaults.set(data, forKey: settingsKey)
        }
    }

    private func applySettings(_ settings: SettingsData) {
        appTheme = settings.appTheme
        language = settings.language
        hapticFeedbackEnabled = settings.hapticFeedbackEnabled
        reducedMotionEnabled = settings.reducedMotionEnabled
        defaultContextLength = settings.defaultContextLength
        defaultQuantization = settings.defaultQuantization
        autoLoadLastModel = settings.autoLoadLastModel
        enableGPUOffload = settings.enableGPUOffload
        enableANE = settings.enableANE
        voiceEnabled = settings.voiceEnabled
        voiceLanguage = settings.voiceLanguage
        voiceAutoSend = settings.voiceAutoSend
        sttEngine = settings.sttEngine
        ttsEngine = settings.ttsEngine
        selectedTTSVoice = settings.selectedTTSVoice
        mcpServerURL = settings.mcpServerURL
        mcpToken = settings.mcpToken
        autoConnectMCP = settings.autoConnectMCP
        connectionTimeout = settings.connectionTimeout
        enableLocalNetwork = settings.enableLocalNetwork
        analyticsEnabled = settings.analyticsEnabled
        crashReportingEnabled = settings.crashReportingEnabled
        dataRetentionDays = settings.dataRetentionDays
        autoDeleteConversations = settings.autoDeleteConversations
        developerMode = settings.developerMode
        showDebugInfo = settings.showDebugInfo
        logLevel = settings.logLevel
    }

    func resetToDefaults() {
        appTheme = .system
        language = "en"
        hapticFeedbackEnabled = true
        reducedMotionEnabled = false
        defaultContextLength = 4096
        defaultQuantization = "Q4_K_M"
        autoLoadLastModel = true
        enableGPUOffload = true
        enableANE = true
        voiceEnabled = true
        voiceLanguage = "en-US"
        voiceAutoSend = false
        sttEngine = .whisperKit
        ttsEngine = .kokoro
        selectedTTSVoice = ""
        mcpServerURL = "https://jarvis-ec2.taildddc83.ts.net:8766"
        mcpToken = ""
        autoConnectMCP = true
        connectionTimeout = 30
        enableLocalNetwork = true
        analyticsEnabled = false
        crashReportingEnabled = true
        dataRetentionDays = 30
        autoDeleteConversations = false
        developerMode = false
        showDebugInfo = false
        logLevel = .info
        saveSettings()
    }

    func exportSettings() -> Data? {
        let settings = SettingsData(
            appTheme: appTheme,
            language: language,
            hapticFeedbackEnabled: hapticFeedbackEnabled,
            reducedMotionEnabled: reducedMotionEnabled,
            defaultContextLength: defaultContextLength,
            defaultQuantization: defaultQuantization,
            autoLoadLastModel: autoLoadLastModel,
            enableGPUOffload: enableGPUOffload,
            enableANE: enableANE,
            voiceEnabled: voiceEnabled,
            voiceLanguage: voiceLanguage,
            voiceAutoSend: voiceAutoSend,
            sttEngine: sttEngine,
            ttsEngine: ttsEngine,
            selectedTTSVoice: selectedTTSVoice,
            mcpServerURL: mcpServerURL,
            mcpToken: mcpToken,
            autoConnectMCP: autoConnectMCP,
            connectionTimeout: connectionTimeout,
            enableLocalNetwork: enableLocalNetwork,
            analyticsEnabled: analyticsEnabled,
            crashReportingEnabled: crashReportingEnabled,
            dataRetentionDays: dataRetentionDays,
            autoDeleteConversations: autoDeleteConversations,
            developerMode: developerMode,
            showDebugInfo: showDebugInfo,
            logLevel: logLevel
        )
        return try? JSONEncoder().encode(settings)
    }

    func importSettings(_ data: Data) -> Bool {
        guard let settings = try? JSONDecoder().decode(SettingsData.self, from: data) else { return false }
        applySettings(settings)
        saveSettings()
        return true
    }
}

// MARK: - Settings Types

enum AppTheme: String, Codable, CaseIterable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"
}

enum STTEngine: String, Codable, CaseIterable {
    case whisperKit = "WhisperKit (On-device)"
    case speechFramework = "Speech Framework (Apple)"
    case remote = "Remote (VM)"
}

enum TTSEngine: String, Codable, CaseIterable {
    case kokoro = "Kokoro (On-device)"
    case avSpeech = "AVSpeech (Apple)"
    case remote = "Remote (VM)"
}

enum LogLevel: String, Codable, CaseIterable {
    case debug = "Debug"
    case info = "Info"
    case warning = "Warning"
    case error = "Error"
    case none = "None"
}

struct SettingsData: Codable {
    let appTheme: AppTheme
    let language: String
    let hapticFeedbackEnabled: Bool
    let reducedMotionEnabled: Bool
    let defaultContextLength: Int
    let defaultQuantization: String
    let autoLoadLastModel: Bool
    let enableGPUOffload: Bool
    let enableANE: Bool
    let voiceEnabled: Bool
    let voiceLanguage: String
    let voiceAutoSend: Bool
    let sttEngine: STTEngine
    let ttsEngine: TTSEngine
    let selectedTTSVoice: String
    let mcpServerURL: String
    let mcpToken: String
    let autoConnectMCP: Bool
    let connectionTimeout: TimeInterval
    let enableLocalNetwork: Bool
    let analyticsEnabled: Bool
    let crashReportingEnabled: Bool
    let dataRetentionDays: Int
    let autoDeleteConversations: Bool
    let developerMode: Bool
    let showDebugInfo: Bool
    let logLevel: LogLevel
}
    func importSettings(_ data: Data) -> Bool {
        do {
            let settings = try JSONDecoder().decode(SettingsData.self, from: data)
            applySettings(settings)
            saveSettings()
            return true
        } catch {
            return false
        }
    }

    /// Set a preference value by key
    func setPreference(key: String, value: Any) {
        // Map keys to settings properties
        switch key {
        case "voiceEnabled": settingsData.voiceEnabled = value as? Bool ?? true
        case "autoConnectMCP": settingsData.autoConnectMCP = value as? Bool ?? true
        case "inferenceBackend": settingsData.inferenceBackend = value as? String ?? "auto"
        case "contextLength": settingsData.contextLength = value as? Int ?? 4096
        case "temperature": settingsData.temperature = value as? Double ?? 0.7
        case "topP": settingsData.topP = value as? Double ?? 0.9
        case "topK": settingsData.topK = value as? Int ?? 40
        default: break
        }
        saveSettings()
    }

    /// Get a preference value by key
    func getPreference(key: String) -> Any? {
        switch key {
        case "voiceEnabled": return settingsData.voiceEnabled
        case "autoConnectMCP": return settingsData.autoConnectMCP
        case "inferenceBackend": return settingsData.inferenceBackend
        case "contextLength": return settingsData.contextLength
        case "temperature": return settingsData.temperature
        case "topP": return settingsData.topP
        case "topK": return settingsData.topK
        default: return nil
        }
    }

