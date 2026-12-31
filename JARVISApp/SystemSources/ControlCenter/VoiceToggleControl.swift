//
//  VoiceToggleControl.swift
//  JARVISApp
//
//  Control Center control to start/stop voice listening.
//

import SwiftUI
import WidgetKit
import AppIntents

// MARK: - Voice Toggle Control

struct VoiceToggleControl: ControlWidget {
    static let kind: String = "VoiceToggleControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: VoiceToggleProvider()) { value in
            ControlWidgetButton(action: ToggleVoiceControlIntent()) {
                Label {
                    Text(value.isListening ? "Listening…" : "Voice")
                        .font(.caption.weight(.medium))
                } icon: {
                    Image(systemName: value.isListening ? "mic.fill" : "mic")
                        .foregroundStyle(value.isListening ? .red : .primary)
                        .symbolEffect(.pulse, options: .repeating, value: value.isListening)
                }
            }
            .controlWidgetValue(value.isListening ? "Listening" : "Voice")
        }
        .displayName("JARVIS Voice")
        .description("Start/stop voice listening")
    }
}

// MARK: - Provider

struct VoiceToggleProvider: ControlValueProvider {
    var previewValue: VoiceValue {
        VoiceValue(isListening: false, isSpeaking: false, voiceEnabled: true)
    }

    func currentValue() async throws -> VoiceValue {
        let voiceManager = await MainActor.run { VoiceManager.shared }
        let appState = await MainActor.run { AppState.shared }

        return VoiceValue(
            isListening: await MainActor.run { voiceManager.isListening },
            isSpeaking: await MainActor.run { voiceManager.isSpeaking },
            voiceEnabled: await MainActor.run { appState.voiceEnabled }
        )
    }

    func values(for keys: [String]) async throws -> [String: VoiceValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

// MARK: - Value Type

struct VoiceValue: Equatable {
    let isListening: Bool
    let isSpeaking: Bool
    let voiceEnabled: Bool
}

// MARK: - Toggle Voice Intent

@available(iOS 18.0, *)
struct ToggleVoiceControlIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Toggle JARVIS Voice"
    static let description = IntentDescription("Start or stop voice listening")

    func perform() async throws -> some IntentResult {
        let voiceManager = await MainActor.run { VoiceManager.shared }
        let appState = await MainActor.run { AppState.shared }

        let currentlyListening = await MainActor.run { voiceManager.isListening }

        if currentlyListening {
            await MainActor.run { voiceManager.stopListening() }
            await MainActor.run { voiceManager.voiceEnabled = false }
            await MainActor.run { appState.voiceEnabled = false }
            return .result(dialog: "Voice listening stopped", value: "Stopped")
        } else {
            await MainActor.run { voiceManager.voiceEnabled = true }
            await MainActor.run { appState.voiceEnabled = true }

            // Start listening with a callback to handle results
            // Note: In a real implementation, this would integrate with the app's voice flow
            await MainActor.run {
                voiceManager.startListening { transcript in
                    // Handle transcript - would typically send to JARVIS
                    Task {
                        let appState = await MainActor.run { AppState.shared }
                        // Could trigger AskJARVISIntent here
                    }
                }
            }

            return .result(dialog: "Voice listening started", value: "Listening")
        }
    }
}

/// Separate controls for speak/stop speaking
@available(iOS 18.0, *)
struct SpeakLastResponseControl: ControlWidget {
    static let kind: String = "SpeakLastResponseControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: SpeakLastProvider()) { value in
            ControlWidgetButton(action: SpeakLastIntent()) {
                Label {
                    Text(value.hasLastResponse ? "Speak Last" : "No Response")
                        .font(.caption.weight(.medium))
                } icon: {
                    Image(systemName: "speaker.wave.2.fill")
                        .foregroundStyle(value.isSpeaking ? .green : .blue)
                        .symbolEffect(.pulse, options: .repeating, value: value.isSpeaking)
                }
            }
            .controlWidgetValue(value.hasLastResponse ? "Ready" : "None")
        }
        .displayName("JARVIS Speak Last")
        .description("Speak the last JARVIS response")
    }
}

struct SpeakLastProvider: ControlValueProvider {
    var previewValue: SpeakLastValue {
        SpeakLastValue(hasLastResponse: true, isSpeaking: false)
    }

    func currentValue() async throws -> SpeakLastValue {
        let voiceManager = await MainActor.run { VoiceManager.shared }
        let appState = await MainActor.run { AppState.shared }

        let conv = await MainActor.run { appState.activeConversation }
        let hasResponse = conv?.messages.contains(where: { !$0.isUser }) ?? false
        let lastResponse = conv?.messages.last(where: { !$0.isUser })?.text ?? ""

        return SpeakLastValue(
            hasLastResponse: hasResponse && !lastResponse.isEmpty,
            isSpeaking: await MainActor.run { voiceManager.isSpeaking }
        )
    }

    func values(for keys: [String]) async throws -> [String: SpeakLastValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

struct SpeakLastValue: Equatable {
    let hasLastResponse: Bool
    let isSpeaking: Bool
}

@available(iOS 18.0, *)
struct SpeakLastIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Speak Last JARVIS Response"
    static let description = IntentDescription("Read aloud the last assistant response")

    func perform() async throws -> some IntentResult {
        let voiceManager = await MainActor.run { VoiceManager.shared }
        let appState = await MainActor.run { AppState.shared }

        guard let conv = await MainActor.run ({ appState.activeConversation }),
              let lastMsg = conv.messages.last(where: { !$0.isUser }),
              !lastMsg.text.isEmpty else {
            throw IntentError("No previous response to speak")
        }

        await MainActor.run { voiceManager.speak(lastMsg.text) }

        return .result(dialog: "Speaking last response", value: "Speaking")
    }
}

/// Stop speaking control
@available(iOS 18.0, *)
struct StopSpeakingControl: ControlWidget {
    static let kind: String = "StopSpeakingControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: StopSpeakingProvider()) { value in
            ControlWidgetButton(action: StopSpeakingIntent()) {
                Label {
                    Text("Stop Speaking")
                        .font(.caption.weight(.medium))
                } icon: {
                    Image(systemName: "speaker.slash.fill")
                        .foregroundStyle(.red)
                }
            }
            .controlWidgetValue("Stop")
        }
        .displayName("JARVIS Stop Speaking")
        .description("Stop current speech synthesis")
    }
}

struct StopSpeakingProvider: ControlValueProvider {
    var previewValue: StopSpeakingValue {
        StopSpeakingValue(isSpeaking: false)
    }

    func currentValue() async throws -> StopSpeakingValue {
        let voiceManager = await MainActor.run { VoiceManager.shared }
        return StopSpeakingValue(isSpeaking: await MainActor.run { voiceManager.isSpeaking })
    }

    func values(for keys: [String]) async throws -> [String: StopSpeakingValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

struct StopSpeakingValue: Equatable {
    let isSpeaking: Bool
}

@available(iOS 18.0, *)
struct StopSpeakingIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Stop JARVIS Speaking"
    static let description = IntentDescription("Stop current text-to-speech")

    func perform() async throws -> some IntentResult {
        let voiceManager = await MainActor.run { VoiceManager.shared }
        await MainActor.run { voiceManager.stopSpeaking() }
        return .result(dialog: "Speech stopped", value: "Stopped")
    }
}

/// Voice settings control (opens voice settings)
@available(iOS 18.0, *)
struct VoiceSettingsControl: ControlWidget {
    static let kind: String = "VoiceSettingsControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: VoiceSettingsProvider()) { value in
            ControlWidgetButton(action: OpenVoiceSettingsIntent()) {
                Label {
                    Text("Voice Settings")
                        .font(.caption.weight(.medium))
                } icon: {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundStyle(.purple)
                }
            }
            .controlWidgetValue("Settings")
        }
        .displayName("JARVIS Voice Settings")
        .description("Open voice configuration")
    }
}

struct VoiceSettingsProvider: ControlValueProvider {
    var previewValue: VoiceSettingsValue {
        VoiceSettingsValue(voiceEnabled: true)
    }

    func currentValue() async throws -> VoiceSettingsValue {
        let appState = await MainActor.run { AppState.shared }
        return VoiceSettingsValue(voiceEnabled: await MainActor.run { appState.voiceEnabled })
    }

    func values(for keys: [String]) async throws -> [String: VoiceSettingsValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

struct VoiceSettingsValue: Equatable {
    let voiceEnabled: Bool
}

@available(iOS 18.0, *)
struct OpenVoiceSettingsIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Open Voice Settings"
    static let description = IntentDescription("Open JARVIS voice settings in the app")

    func perform() async throws -> some IntentResult {
        return .result(dialog: "Opening voice settings")
    }
}
