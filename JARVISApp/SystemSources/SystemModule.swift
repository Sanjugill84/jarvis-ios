//
//  SystemModule.swift
//  JARVISApp
//
//  Main System Integration module - exports all AppIntents, Widgets, LiveActivities,
//  ControlCenter controls, and Shortcuts for JARVIS iOS system integration.
//
//  This file serves as the entry point for all system integration features.
//  Import this module to access all JARVIS system integrations.
//

import Foundation
import AppIntents
import WidgetKit
import ActivityKit

// MARK: - App Intents (15+)
// AskJARVISIntent.swift
// SwitchModelIntent.swift
// NewChatIntent.swift
// RunBenchmarkIntent.swift
// ToggleVoiceIntent.swift
// GetModelStatusIntent.swift
// GetBenchmarksIntent.swift
// ToggleInferenceIntent.swift
// ExportConversationsIntent.swift
// ImportModelIntent.swift
// ClearHistoryIntent.swift
// SetSystemPromptIntent.swift
// ToggleReasoningIntent.swift
// ExportBenchmarksIntent.swift
// JARVISEntities.swift

// MARK: - Widgets (4)
// ModelStatusWidget.swift
// QuickPromptWidget.swift
// TokenUsageWidget.swift
// BenchmarkWidget.swift

// MARK: - Live Activities (3)
// InferenceLiveActivity.swift
// DownloadLiveActivity.swift
// BenchmarkLiveActivity.swift

// MARK: - Control Center (4)
// ModelToggleControl.swift
// VoiceToggleControl.swift
// InferenceToggleControl.swift
// ModelSelectorControl.swift

// MARK: - Shortcuts (4+)
// AskJARVISShortcut.swift
// SwitchModelShortcut.swift
// NewChatShortcut.swift
// RunBenchmarkShortcut.swift

/// System Integration namespace for JARVIS
public enum JARVISSystem {
    /// All App Intents provided by JARVIS
    public static let appIntents: [any AppIntent.Type] = [
        AskJARVISIntent.self,
        SwitchModelIntent.self,
        NewChatIntent.self,
        RunBenchmarkIntent.self,
        ToggleVoiceIntent.self,
        GetModelStatusIntent.self,
        GetBenchmarksIntent.self,
        ToggleInferenceIntent.self,
        ExportConversationsIntent.self,
        ImportModelIntent.self,
        ClearHistoryIntent.self,
        SetSystemPromptIntent.self,
        ToggleReasoningIntent.self,
        ExportBenchmarksIntent.self,
        // Additional intents
        ListModelsIntent.self,
        ClearCurrentChatIntent.self,
        ConfigureVoiceIntent.self,
        RegenerateResponseIntent.self,
        CompareModelsIntent.self,
        ImportConversationsIntent.self,
        DownloadModelIntent.self,
        DeleteModelIntent.self,
        DeleteConversationIntent.self,
        ArchiveConversationsIntent.self,
        ResetSystemPromptIntent.self,
        GetSystemPromptIntent.self,
        ApplySystemPromptPresetIntent.self,
        ConfigureReasoningIntent.self,
        ShowLastReasoningIntent.self,
        ClearBenchmarksIntent.self,
        QuickSwitchModelShortcutIntent.self,
        UseLocalModelIntent.self,
        UseCloudModelIntent.self,
        DownloadRecommendedModelIntent.self,
        FreshStartIntent.self,
        ContinueConversationIntent.self,
        DeleteCurrentConversationIntent.self,
        ArchiveOldConversationsIntent.self,
        BenchmarkSpecificModelIntent.self,
        CompareWithBestIntent.self,
        ClearBenchmarksIntent.self,
        BenchmarkWithLiveActivityIntent.self,
    ]

    /// All Widget configurations
    public static let widgets: [any Widget.Type] = [
        ModelStatusWidget.self,
        QuickPromptWidget.self,
        TokenUsageWidget.self,
        BenchmarkWidget.self,
    ]

    /// All Live Activity types
    public static let liveActivities: [any ActivityAttributes.Type] = [
        InferenceLiveActivityAttributes.self,
        DownloadLiveActivityAttributes.self,
        BenchmarkLiveActivityAttributes.self,
    ]

    /// All Control Widget configurations (iOS 18+)
    @available(iOS 18.0, *)
    public static let controlWidgets: [any ControlWidget.Type] = [
        ModelToggleControl.self,
        ModelSelectorControl.self,
        VoiceToggleControl.self,
        SpeakLastResponseControl.self,
        StopSpeakingControl.self,
        VoiceSettingsControl.self,
        InferenceToggleControl.self,
        StopInferenceControl.self,
        RegenerateControl.self,
        InferenceStatusControl.self,
        StartInferenceLiveActivityControl.self,
        QuickModelSwitchControl.self,
        ModelInfoControl.self,
    ]

    /// All App Shortcuts
    public static let appShortcuts: [any AppShortcut.Type] = [
        AskJARVISShortcut.self,
        AskJARVISWithModelShortcut.self,
        CodeHelpShortcut.self,
        ExplainShortcut.self,
        BrainstormShortcut.self,
        ContinueChatShortcut.self,
        SwitchModelShortcut.self,
        SwitchToLastModelShortcut.self,
        UseLocalModelShortcut.self,
        UseCloudModelShortcut.self,
        ListModelsShortcut.self,
        DownloadRecommendedModelShortcut.self,
        NewChatShortcut.self,
        NewChatWithModelShortcut.self,
        NewCodeChatShortcut.self,
        NewCreativeChatShortcut.self,
        NewAnalysisChatShortcut.self,
        FreshStartShortcut.self,
        ContinueWithMessageShortcut.self,
        DeleteConversationShortcut.self,
        ArchiveChatsShortcut.self,
        RunBenchmarkShortcut.self,
        QuickBenchmarkShortcut.self,
        ThoroughBenchmarkShortcut.self,
        BenchmarkModelShortcut.self,
        CompareWithBestShortcut.self,
        ShowBenchmarksShortcut.self,
        ExportBenchmarksShortcut.self,
        ClearBenchmarksShortcut.self,
        BenchmarkWithLiveActivityShortcut.self,
    ]
}

// MARK: - App Intent Donation

/// Call this on app launch to register all intents with the system
@available(iOS 16.0, *)
public func donateAllJARVISIntents() {
    // App Intents are auto-discovered by the system
    // No manual INIntentDonationCenter donation required
}

/// Donate a specific intent after user action
@available(iOS 16.0, *)
public func donateJARVISIntent(_ intent: some AppIntent) {
    // App Intents are auto-registered
}

/// Shortcut phrases for common actions
public struct JARVISShortcutPhrases {
    public static let askJARVIS = "Ask JARVIS"
    public static let newChat = "New chat"
    public static let switchModel = "Switch model"
    public static let runBenchmark = "Run benchmark"
    public static let toggleVoice = "Toggle voice"
    public static let modelStatus = "Model status"
    public static let showBenchmarks = "Show benchmarks"
    public static let continueChat = "Continue chat"
    public static let explain = "Explain"
    public static let codeHelp = "Code help"
    public static let brainstorm = "Brainstorm"
}

// MARK: - System Capability Checks

/// Check if App Intents are available
public var isAppIntentsAvailable: Bool {
    if #available(iOS 16.0, *) {
        return true
    }
    return false
}

/// Check if Widgets are available
public var isWidgetsAvailable: Bool {
    if #available(iOS 14.0, *) {
        return true
    }
    return false
}

/// Check if Live Activities are available
public var isLiveActivitiesAvailable: Bool {
    if #available(iOS 16.1, *) {
        return ActivityAuthorizationInfo().areActivitiesEnabled
    }
    return false
}

/// Check if Control Center widgets are available
public var isControlCenterAvailable: Bool {
    if #available(iOS 18.0, *) {
        return true
    }
    return false
}

/// Check if Shortcuts are available
public var isShortcutsAvailable: Bool {
    if #available(iOS 16.0, *) {
        return true
    }
    return false
}

// MARK: - Version Info

public struct JARVISSystemVersion {
    public static let appIntentsVersion = "1.0"
    public static let widgetsVersion = "1.0"
    public static let liveActivitiesVersion = "1.0"
    public static let controlCenterVersion = "1.0"
    public static let shortcutsVersion = "1.0"

    public static let minimumIOSVersion = "17.0"
    public static let recommendedIOSVersion = "18.0"
}
