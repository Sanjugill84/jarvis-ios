//
//  ToggleVoiceIntent.swift
//  JARVISApp
//
//  Start/stop voice mode intent.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct ToggleVoiceIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle JARVIS Voice"
    static let description = IntentDescription(
        "Start or stop voice interaction with JARVIS. Enables speech-to-text and text-to-speech.",
        categoryName: "Voice",
        searchKeywords: ["voice", "speak", "listen", "tts", "stt", "speech"]
    )

    @Parameter(title: "Action", description: "Voice action to perform")
    var action: VoiceAction

    @Parameter(title: "Auto Speak Responses", description: "Automatically speak JARVIS responses", default: true)
    var autoSpeak: Bool

    @Parameter(title: "Voice", description: "Voice identifier (e.g., com.apple.ttsbundle.Samantha-compact)")
    var voiceIdentifier: String?

    public init() {}

    public init(action: VoiceAction, autoSpeak: Bool = true, voiceIdentifier: String? = nil) {
        self.action = action
        self.autoSpeak = autoSpeak
        self.voiceIdentifier = voiceIdentifier
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let voiceManager = await MainActor.run { VoiceManager.shared }
        let appState = await MainActor.run { AppState.shared }

        switch action {
        case .start:
            await MainActor.run { voiceManager.voiceEnabled = true }
            await MainActor.run { appState.voiceEnabled = true }

            // If we have an active conversation with a last assistant message, speak it
            if let conv = await MainActor.run ({ appState.activeConversation }),
               let lastMsg = conv.messages.last(where: { !$0.isUser }),
               autoSpeak {
                await MainActor.run { voiceManager.speak(lastMsg.text) }
            }

            return .result(
                value: "Voice mode started. JARVIS is listening.",
                dialog: "Voice mode activated. I'm listening."
            )

        case .stop:
            await MainActor.run { voiceManager.stopListening() }
            await MainActor.run { voiceManager.stopSpeaking() }
            await MainActor.run { voiceManager.voiceEnabled = false }
            await MainActor.run { appState.voiceEnabled = false }

            return .result(
                value: "Voice mode stopped.",
                dialog: "Voice mode deactivated."
            )

        case .toggle:
            let currentlyEnabled = await MainActor.run { voiceManager.voiceEnabled }
            if currentlyEnabled {
                await MainActor.run { voiceManager.stopListening() }
                await MainActor.run { voiceManager.stopSpeaking() }
                await MainActor.run { voiceManager.voiceEnabled = false }
                await MainActor.run { appState.voiceEnabled = false }
                return .result(
                    value: "Voice mode stopped.",
                    dialog: "Voice mode deactivated."
                )
            } else {
                await MainActor.run { voiceManager.voiceEnabled = true }
                await MainActor.run { appState.voiceEnabled = true }
                return .result(
                    value: "Voice mode started. JARVIS is listening.",
                    dialog: "Voice mode activated. I'm listening."
                )
            }

        case .speakLast:
            if let conv = await MainActor.run ({ appState.activeConversation }),
               let lastMsg = conv.messages.last(where: { !$0.isUser }) {
                await MainActor.run { voiceManager.speak(lastMsg.text) }
                return .result(
                    value: "Speaking last response.",
                    dialog: "Speaking last response."
                )
            } else {
                throw IntentError("No previous response to speak")
            }

        case .listenOnce:
            await MainActor.run { voiceManager.voiceEnabled = true }
            return .result(
                value: "Listening for one command...",
                dialog: "I'm listening."
            )
        }
    }
}

@available(iOS 16.0, *)
enum VoiceAction: String, AppEnum, CaseIterable, Sendable {
    case start = "start"
    case stop = "stop"
    case toggle = "toggle"
    case speakLast = "speakLast"
    case listenOnce = "listenOnce"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Voice Action"
    static var caseDisplayRepresentations: [VoiceAction: DisplayRepresentation] = [
        .start: "Start Voice",
        .stop: "Stop Voice",
        .toggle: "Toggle Voice",
        .speakLast: "Speak Last Response",
        .listenOnce: "Listen Once"
    ]
}

/// Intent to configure voice settings
@available(iOS 16.0, *)
@preconcurrency
struct ConfigureVoiceIntent: AppIntent {
    static let title: LocalizedStringResource = "Configure JARVIS Voice"
    static let description = IntentDescription("Configure voice synthesis settings")

    @Parameter(title: "Rate", description: "Speech rate (0.0-1.0)", default: 0.5)
    var rate: Double

    @Parameter(title: "Pitch", description: "Speech pitch (0.5-2.0)", default: 1.0)
    var pitch: Double

    @Parameter(title: "Volume", description: "Speech volume (0.0-1.0)", default: 1.0)
    var volume: Double

    @Parameter(title: "Language", description: "Voice language (e.g., en-US, en-GB)", default: "en-US")
    var language: String

    public init() {}

    public init(rate: Double = 0.5, pitch: Double = 1.0, volume: Double = 1.0, language: String = "en-US") {
        self.rate = max(0, min(1, rate))
        self.pitch = max(0.5, min(2, pitch))
        self.volume = max(0, min(1, volume))
        self.language = language
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        // Store voice settings in UserDefaults
        let defaults = UserDefaults.standard
        defaults.set(rate, forKey: "jarvis.voice.rate")
        defaults.set(pitch, forKey: "jarvis.voice.pitch")
        defaults.set(volume, forKey: "jarvis.voice.volume")
        defaults.set(language, forKey: "jarvis.voice.language")

        // Apply to voice manager (would need VoiceManager to expose these settings)
        let voiceManager = await MainActor.run { VoiceManager.shared }
        // Note: VoiceManager would need to be updated to use these settings

        return .result(
            value: "Voice configured: \(language), rate \(rate), pitch \(pitch), volume \(volume)",
            dialog: "Voice settings updated."
        )
    }
}
