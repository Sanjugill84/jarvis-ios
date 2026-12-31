//
//  AskJARVISShortcut.swift
//  JARVISApp
//
//  Shortcuts integration for voice input and quick queries.
//

import Foundation
import AppIntents

// MARK: - Ask JARVIS Shortcut (Voice Input)

@available(iOS 16.0, *)
struct AskJARVISShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Ask JARVIS"
    static var description: LocalizedStringResource = "Ask JARVIS a question using voice or text"

    static var phrases: [LocalizedStringResource] = [
        "Ask \(.applicationName)",
        "Hey \(.applicationName)",
        "Question for \(.applicationName)",
        "Ask JARVIS"
    ]

    static var intent: some AppIntent {
        AskJARVISIntent()
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Ask \(\.$message) with \(\.$model)")
    }
}

/// Shortcut to ask with specific model
@available(iOS 16.0, *)
struct AskJARVISWithModelShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Ask JARVIS (Model)"
    static var description: LocalizedStringResource = "Ask JARVIS using a specific model"

    static var phrases: [LocalizedStringResource] = [
        "Ask \(.applicationName) with model",
        "Use model with \(.applicationName)"
    ]

    static var intent: some AppIntent {
        AskJARVISIntent()
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Ask \(\.$message) using \(\.$model)")
    }
}

/// Shortcut for quick coding help
@available(iOS 16.0, *)
struct CodeHelpShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Code Help"
    static var description: LocalizedStringResource = "Get coding help from JARVIS"

    static var phrases: [LocalizedStringResource] = [
        "Code help with \(.applicationName)",
        "Help me code with \(.applicationName)",
        "JARVIS help me code"
    ]

    static var intent: some AppIntent {
        AskJARVISIntent(
            message: "Help me with this code: ",
            model: nil,
            conversation: nil,
            useVoice: false,
            enableTools: true
        )
    }
}

/// Shortcut for quick explanation
@available(iOS 16.0, *)
struct ExplainShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Explain This"
    static var description: LocalizedStringResource = "Get JARVIS to explain a concept"

    static var phrases: [LocalizedStringResource] = [
        "Explain with \(.applicationName)",
        "\(.applicationName) explain",
        "JARVIS explain"
    ]

    static var intent: some AppIntent {
        AskJARVISIntent(
            message: "Explain this simply: ",
            model: nil,
            conversation: nil,
            useVoice: false,
            enableTools: false
        )
    }
}

/// Shortcut for brainstorming
@available(iOS 16.0, *)
struct BrainstormShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Brainstorm"
    static var description: LocalizedStringResource = "Brainstorm ideas with JARVIS"

    static var phrases: [LocalizedStringResource] = [
        "Brainstorm with \(.applicationName)",
        "\(.applicationName) brainstorm",
        "Ideas from \(.applicationName)"
    ]

    static var intent: some AppIntent {
        AskJARVISIntent(
            message: "Brainstorm ideas for: ",
            model: nil,
            conversation: nil,
            useVoice: false,
            enableTools: true
        )
    }
}

/// Shortcut to continue last conversation
@available(iOS 16.0, *)
struct ContinueChatShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Continue Chat"
    static var description: LocalizedStringResource = "Continue the last JARVIS conversation"

    static var phrases: [LocalizedStringResource] = [
        "Continue chat with \(.applicationName)",
        "Resume \(.applicationName)",
        "Continue JARVIS"
    ]

    static var intent: some AppIntent {
        ResumeLastTaskIntent()
    }
}

// MARK: - App Shortcuts Provider (registers all shortcuts)

struct JARVISShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        [
            AskJARVISShortcut(),
            AskJARVISWithModelShortcut(),
            CodeHelpShortcut(),
            ExplainShortcut(),
            BrainstormShortcut(),
            ContinueChatShortcut(),
            SwitchModelShortcut(),
            SwitchToLastModelShortcut(),
            NewChatShortcut(),
            NewChatWithModelShortcut(),
            RunBenchmarkShortcut(),
            QuickBenchmarkShortcut(),
            ToggleVoiceShortcut(),
            SpeakLastShortcut(),
            GetModelStatusShortcut(),
            ExportChatShortcut()
        ]
    }
}

// Additional shortcuts defined in other files:
// - SwitchModelShortcut.swift
// - NewChatShortcut.swift
// - RunBenchmarkShortcut.swift
