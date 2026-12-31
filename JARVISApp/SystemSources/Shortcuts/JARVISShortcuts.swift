import Foundation
import AppIntents

/// JARVIS Shortcuts integration
struct JARVISShortcuts {

    /// Predefined shortcuts for common JARVIS actions
    static let shortcuts: [AppShortcut] = [
        AppShortcut(
            intent: JARVISStartVoiceIntent(),
            phrases: [
                "Start voice session with \(.applicationName)",
                "Talk to \(.applicationName)",
                "Hey \(.applicationName), listen"
            ],
            shortTitle: "Voice Session",
            systemImageName: "waveform"
        ),
        AppShortcut(
            intent: JARVISSendMessageIntent(message: ""),
            phrases: [
                "Ask \(.applicationName) .",
                "Tell \(.applicationName) .",
                "Message \(.applicationName) ."
            ],
            shortTitle: "Send Message",
            systemImageName: "bubble.left.and.bubble.right"
        ),
        AppShortcut(
            intent: JARVISSwitchModelIntent(model: ""),
            phrases: [
                "Switch model in \(.applicationName)",
                "Change model in \(.applicationName)",
                "Use different model in \(.applicationName)"
            ],
            shortTitle: "Switch Model",
            systemImageName: "brain.head.profile"
        ),
        AppShortcut(
            intent: JARVISRunDiagnosticsIntent(),
            phrases: [
                "Run diagnostics on \(.applicationName)",
                "Check \(.applicationName) status",
                "How is \(.applicationName) doing"
            ],
            shortTitle: "Run Diagnostics",
            systemImageName: "stethoscope"
        ),
        AppShortcut(
            intent: JARVISGetStatusIntent(),
            phrases: [
                "What's \(.applicationName) status",
                "Get \(.applicationName) info",
                "\(.applicationName) status"
            ],
            shortTitle: "Get Status",
            systemImageName: "info.circle"
        )
    ]
}

/// Shortcut parameter suggestions
extension JARVISSendMessageIntent {
    static var messageSuggestions: [String] {
        [
            "What's the weather like?",
            "Explain quantum computing",
            "Write a Swift function",
            "Summarize this article",
            "Help me debug this code"
        ]
    }
}

extension JARVISSwitchModelIntent {
    static var modelSuggestions: [String] {
        [
            "Qwen 3.5 3B",
            "Qwen 3.5 7B",
            "Llama 3.2 3B",
            "Phi-3.5 Mini",
            "Remote JARVIS VM"
        ]
    }
}

/// Shortcut phrases for Siri
struct JARVISShortcutPhrases {
    static let voiceStart = [
        "Start voice session with JARVIS",
        "Talk to JARVIS",
        "Hey JARVIS, listen",
        "JARVIS, start listening"
    ]

    static let voiceStop = [
        "Stop voice session with JARVIS",
        "JARVIS, stop listening",
        "End voice session"
    ]

    static let chat = [
        "Ask JARVIS .",
        "Tell JARVIS .",
        "Message JARVIS .",
        "Hey JARVIS, ."
    ]

    static let model = [
        "Switch model in JARVIS",
        "Change JARVIS model",
        "Use different model in JARVIS"
    ]

    static let diagnostics = [
        "Run diagnostics on JARVIS",
        "Check JARVIS status",
        "How is JARVIS doing"
    ]

    static let status = [
        "What's JARVIS status",
        "Get JARVIS info",
        "JARVIS status"
    ]
}

/// Shortcut suggestions provider
struct JARVISShortcutSuggestionsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        JARVISShortcuts.shortcuts
    }

    static var shortcutTileColor: ShortcutTileColor = .cyan
}