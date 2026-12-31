//
//  InferenceToggleControl.swift
//  JARVISApp
//
//  Control Center control to pause/resume generation.
//

import SwiftUI
import WidgetKit
import AppIntents

// MARK: - Inference Toggle Control

struct InferenceToggleControl: ControlWidget {
    static let kind: String = "InferenceToggleControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: InferenceToggleProvider()) { value in
            ControlWidgetButton(action: ToggleInferenceControlIntent()) {
                Label {
                    Text(value.isGenerating ? "Generating…" : "Generate")
                        .font(.caption.weight(.medium))
                } icon: {
                    Image(systemName: value.isGenerating ? "pause.circle.fill" : "play.circle.fill")
                        .foregroundStyle(value.isGenerating ? .orange : .green)
                        .symbolEffect(.pulse, options: .repeating, value: value.isGenerating)
                }
            }
            .controlWidgetValue(value.isGenerating ? "Generating" : "Ready")
        }
        .displayName("JARVIS Inference")
        .description("Pause/resume text generation")
    }
}

// MARK: - Provider

struct InferenceToggleProvider: ControlValueProvider {
    var previewValue: InferenceValue {
        InferenceValue(isGenerating: false, isModelLoaded: true, modelName: "Qwen 3.5 1.5B", tokensPerSecond: 38.5)
    }

    func currentValue() async throws -> InferenceValue {
        let inferenceManager = await MainActor.run { AppState.shared.inferenceManager }
        let appState = await MainActor.run { AppState.shared }

        let isGenerating = await MainActor.run { inferenceManager.isGenerating }
        let isLoaded = await MainActor.run { inferenceManager.isModelLoaded }
        let modelName = await MainActor.run { appState.currentModel?.name ?? "No Model" }
        let lastStats = await MainActor.run { inferenceManager.lastStats }

        return InferenceValue(
            isGenerating: isGenerating,
            isModelLoaded: isLoaded,
            modelName: modelName,
            tokensPerSecond: lastStats?.tokensPerSecond ?? 0
        )
    }

    func values(for keys: [String]) async throws -> [String: InferenceValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

// MARK: - Value Type

struct InferenceValue: Equatable {
    let isGenerating: Bool
    let isModelLoaded: Bool
    let modelName: String
    let tokensPerSecond: Double
}

// MARK: - Toggle Inference Intent

@available(iOS 18.0, *)
struct ToggleInferenceControlIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Toggle JARVIS Inference"
    static let description = IntentDescription("Pause or resume current generation")

    func perform() async throws -> some IntentResult {
        let inferenceManager = await MainActor.run { AppState.shared.inferenceManager }

        if await MainActor.run ({ inferenceManager.isGenerating }) {
            await MainActor.run { inferenceManager.cancelCurrentGeneration() }
            return .result(dialog: "Generation paused", value: "Paused")
        } else {
            // Can't resume a cancelled generation, would need to re-send prompt
            return .result(
                dialog: "No active generation to resume. Send a message to start.",
                value: "Idle"
            )
        }
    }
}

/// Stop inference control
@available(iOS 18.0, *)
struct StopInferenceControl: ControlWidget {
    static let kind: String = "StopInferenceControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: StopInferenceProvider()) { value in
            ControlWidgetButton(action: StopInferenceIntent()) {
                Label {
                    Text("Stop Generation")
                        .font(.caption.weight(.medium))
                } icon: {
                    Image(systemName: "stop.circle.fill")
                        .foregroundStyle(.red)
                }
            }
            .controlWidgetValue("Stop")
        }
        .displayName("JARVIS Stop Generation")
        .description("Stop current text generation")
    }
}

struct StopInferenceProvider: ControlValueProvider {
    var previewValue: StopInferenceValue {
        StopInferenceValue(isGenerating: false)
    }

    func currentValue() async throws -> StopInferenceValue {
        let inferenceManager = await MainActor.run { AppState.shared.inferenceManager }
        return StopInferenceValue(isGenerating: await MainActor.run { inferenceManager.isGenerating })
    }

    func values(for keys: [String]) async throws -> [String: StopInferenceValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

struct StopInferenceValue: Equatable {
    let isGenerating: Bool
}

@available(iOS 18.0, *)
struct StopInferenceIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Stop JARVIS Generation"
    static let description = IntentDescription("Stop current text generation completely")

    func perform() async throws -> some IntentResult {
        let inferenceManager = await MainActor.run { AppState.shared.inferenceManager }
        await MainActor.run { inferenceManager.cancelCurrentGeneration() }
        return .result(dialog: "Generation stopped", value: "Stopped")
    }
}

/// Regenerate last response control
@available(iOS 18.0, *)
struct RegenerateControl: ControlWidget {
    static let kind: String = "RegenerateControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: RegenerateProvider()) { value in
            ControlWidgetButton(action: RegenerateIntent()) {
                Label {
                    Text(value.canRegenerate ? "Regenerate" : "No Response")
                        .font(.caption.weight(.medium))
                } icon: {
                    Image(systemName: "arrow.clockwise.circle.fill")
                        .foregroundStyle(.blue)
                }
            }
            .controlWidgetValue(value.canRegenerate ? "Ready" : "None")
        }
        .displayName("JARVIS Regenerate")
        .description("Regenerate the last response")
    }
}

struct RegenerateProvider: ControlValueProvider {
    var previewValue: RegenerateValue {
        RegenerateValue(canRegenerate: true)
    }

    func currentValue() async throws -> RegenerateValue {
        let appState = await MainActor.run { AppState.shared }
        let conv = await MainActor.run { appState.activeConversation }
        let canRegen = conv?.messages.contains(where: { !$0.isUser }) ?? false
        return RegenerateValue(canRegenerate: canRegen)
    }

    func values(for keys: [String]) async throws -> [String: RegenerateValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

struct RegenerateValue: Equatable {
    let canRegenerate: Bool
}

@available(iOS 18.0, *)
struct RegenerateIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Regenerate JARVIS Response"
    static let description = IntentDescription("Regenerate the last assistant response")

    func perform() async throws -> some IntentResult {
        let appState = await MainActor.run { AppState.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }

        guard let conv = await MainActor.run ({ appState.activeConversation }) else {
            throw IntentError("No active conversation")
        }

        // Remove last assistant message
        await MainActor.run {
            if let lastIdx = conv.messages.lastIndex(where: { !$0.isUser }) {
                conv.messages.remove(at: lastIdx)
                appState.memoryManager.save()
            }
        }

        // Re-generate
        var fullResponse = ""
        for try await event in inferenceManager.streamEvents(
            messages: conv.messages,
            systemPrompt: conv.systemPrompt,
            model: appState.currentModel,
            connectionMode: appState.connectionMode,
            enableToolCalling: true
        ) {
            if case .delta(let text) = event {
                fullResponse += text
            }
        }

        let assistantMessage = Message(
            text: fullResponse,
            isUser: false,
            modelUsed: appState.currentModel?.id,
            latencyMs: inferenceManager.inferenceLatencyMs
        )
        await MainActor.run { appState.memoryManager.addMessage(assistantMessage, to: conv) }

        return .result(dialog: "Response regenerated", value: "Regenerated")
    }
}

/// Inference status control (shows current stats)
@available(iOS 18.0, *)
struct InferenceStatusControl: ControlWidget {
    static let kind: String = "InferenceStatusControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: InferenceStatusProvider()) { value in
            ControlWidgetButton(action: ShowInferenceStatsIntent()) {
                Label {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(value.isGenerating ? "Generating" : (value.isModelLoaded ? "Ready" : "No Model"))
                            .font(.caption.weight(.medium))
                        if value.tokensPerSecond > 0 {
                            Text("\(String(format: "%.1f", value.tokensPerSecond)) tok/s")
                                .font(.caption2.monospaced())
                                .foregroundStyle(.teal)
                        }
                    }
                } icon: {
                    Image(systemName: value.isGenerating ? "cpu.fill" : (value.isModelLoaded ? "cpu" : "cpu.fill"))
                        .foregroundStyle(value.isGenerating ? .green : (value.isModelLoaded ? .cyan : .gray))
                        .symbolEffect(.pulse, options: .repeating, value: value.isGenerating)
                }
            }
            .controlWidgetValue("\(value.tokensPerSecond > 0 ? String(format: "%.0f", value.tokensPerSecond) : "—") tok/s")
        }
        .displayName("JARVIS Inference Status")
        .description("Show current inference performance")
    }
}

struct InferenceStatusProvider: ControlValueProvider {
    var previewValue: InferenceStatusValue {
        InferenceStatusValue(isGenerating: true, isModelLoaded: true, tokensPerSecond: 38.5, latencyMs: 42)
    }

    func currentValue() async throws -> InferenceStatusValue {
        let inferenceManager = await MainActor.run { AppState.shared.inferenceManager }
        let appState = await MainActor.run { AppState.shared }

        let isGenerating = await MainActor.run { inferenceManager.isGenerating }
        let isLoaded = await MainActor.run { inferenceManager.isModelLoaded }
        let lastStats = await MainActor.run { inferenceManager.lastStats }
        let latencyMs = await MainActor.run { inferenceManager.inferenceLatencyMs }

        return InferenceStatusValue(
            isGenerating: isGenerating,
            isModelLoaded: isLoaded,
            tokensPerSecond: lastStats?.tokensPerSecond ?? 0,
            latencyMs: latencyMs
        )
    }

    func values(for keys: [String]) async throws -> [String: InferenceStatusValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

struct InferenceStatusValue: Equatable {
    let isGenerating: Bool
    let isModelLoaded: Bool
    let tokensPerSecond: Double
    let latencyMs: Double
}

@available(iOS 18.0, *)
struct ShowInferenceStatsIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Show JARVIS Inference Stats"
    static let description = IntentDescription("Open inference statistics in the app")

    func perform() async throws -> some IntentResult {
        return .result(dialog: "Opening inference statistics")
    }
}

/// Start Live Activity for inference
@available(iOS 18.0, *)
struct StartInferenceLiveActivityControl: ControlWidget {
    static let kind: String = "StartInferenceLiveActivityControl"

    var body: some ControlWidgetConfiguration {
        AppIntentControlConfiguration(kind: kind, provider: StartLiveActivityProvider()) { value in
            ControlWidgetButton(action: StartInferenceLiveActivityIntent()) {
                Label {
                    Text("Live Activity")
                        .font(.caption.weight(.medium))
                } icon: {
                    Image(systemName: "waveform.circle.fill")
                        .foregroundStyle(.purple)
                }
            }
            .controlWidgetValue(value.isActivityActive ? "Active" : "Start")
        }
        .displayName("JARVIS Live Activity")
        .description("Start/stop inference Live Activity")
    }
}

struct StartLiveActivityProvider: ControlValueProvider {
    var previewValue: StartLiveActivityValue {
        StartLiveActivityValue(isActivityActive: false)
    }

    func currentValue() async throws -> StartLiveActivityValue {
        // Would check if there's an active Live Activity
        return StartLiveActivityValue(isActivityActive: false)
    }

    func values(for keys: [String]) async throws -> [String: StartLiveActivityValue] {
        let value = try await currentValue()
        return keys.reduce(into: [:]) { $0[$1] = value }
    }
}

struct StartLiveActivityValue: Equatable {
    let isActivityActive: Bool
}

@available(iOS 18.0, *)
struct StartInferenceLiveActivityIntent: ControlWidgetIntent {
    static let title: LocalizedStringResource = "Start Inference Live Activity"
    static let description = IntentDescription("Start a Live Activity for the current inference session")

    func perform() async throws -> some IntentResult {
        let appState = await MainActor.run { AppState.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }

        let model = await MainActor.run { appState.currentModel }
        guard let model else {
            throw IntentError("No model selected")
        }

        try await InferenceLiveActivityManager.shared.startActivity(
            sessionId: UUID().uuidString,
            conversationId: await MainActor.run { appState.activeConversation?.id.uuidString },
            modelName: model.name,
            modelId: model.id,
            quantization: await MainActor.run { inferenceManager.runtimeInfo?.quantization }
        )

        return .result(dialog: "Started Live Activity", value: "Active")
    }
}
