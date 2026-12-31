//
//  ToggleInferenceIntent.swift
//  JARVISApp
//
//  Pause/resume generation intent.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct ToggleInferenceIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle JARVIS Inference"
    static let description = IntentDescription(
        "Pause or resume the current text generation. Useful for long responses you want to stop early.",
        categoryName: "Control",
        searchKeywords: ["pause", "resume", "stop", "cancel", "generation", "inference"]
    )

    @Parameter(title: "Action", description: "Inference control action")
    var action: InferenceAction

    public init() {}

    public init(action: InferenceAction) {
        self.action = action
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let inferenceManager = await MainActor.run { AppState.shared.inferenceManager }

        switch action {
        case .pause:
            if await MainActor.run ({ inferenceManager.isGenerating }) {
                await MainActor.run { inferenceManager.cancelCurrentGeneration() }
                return .result(
                    value: "Generation paused.",
                    dialog: "Generation paused."
                )
            } else {
                return .result(
                    value: "No active generation to pause.",
                    dialog: "Nothing is generating right now."
                )
            }

        case .resume:
            // Resume isn't directly supported in the current architecture
            // since generation is a one-shot stream. We'd need to re-send the last prompt.
            return .result(
                value: "Resume not directly supported. Please re-send your message to continue.",
                dialog: "To continue, please send your message again."
            )

        case .stop:
            if await MainActor.run ({ inferenceManager.isGenerating }) {
                await MainActor.run { inferenceManager.cancelCurrentGeneration() }
                return .result(
                    value: "Generation stopped.",
                    dialog: "Generation stopped."
                )
            } else {
                return .result(
                    value: "No active generation to stop.",
                    dialog: "Nothing is generating right now."
                )
            }

        case .status:
            let isGenerating = await MainActor.run ({ inferenceManager.isGenerating })
            let isLoading = await MainActor.run ({ inferenceManager.isLoading })
            let modelName = await MainActor.run ({ inferenceManager.currentModel?.name ?? "None" })

            var status = "Model: \(modelName)\n"
            if isLoading { status += "Status: Loading model…\n" }
            else if isGenerating { status += "Status: Generating…\n" }
            else { status += "Status: Idle\n" }

            if let stats = await MainActor.run ({ inferenceManager.lastStats }) {
                status += "Last: \(stats.generatedTokens) tokens at \(String(format: "%.1f", stats.tokensPerSecond)) tok/s"
            }

            return .result(
                value: status,
                dialog: isGenerating ? "Currently generating." : "Inference is idle."
            )
        }
    }
}

@available(iOS 16.0, *)
enum InferenceAction: String, AppEnum, CaseIterable, Sendable {
    case pause = "pause"
    case resume = "resume"
    case stop = "stop"
    case status = "status"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Inference Action"
    static var caseDisplayRepresentations: [InferenceAction: DisplayRepresentation] = [
        .pause: "Pause",
        .resume: "Resume",
        .stop: "Stop",
        .status: "Status"
    ]
}

/// Intent to regenerate the last response
@available(iOS 16.0, *)
@preconcurrency
struct RegenerateResponseIntent: AppIntent {
    static let title: LocalizedStringResource = "Regenerate JARVIS Response"
    static let description = IntentDescription("Regenerate the last assistant response in the current conversation")

    @Parameter(title: "Different Model", description: "Use a different model for regeneration")
    var differentModel: JARVISModelEntity?

    public init() {}

    public init(differentModel: JARVISModelEntity? = nil) {
        self.differentModel = differentModel
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let appState = await MainActor.run { AppState.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }
        let modelManager = await MainActor.run { ModelManager.shared }

        guard let conv = await MainActor.run ({ appState.activeConversation }) else {
            throw IntentError("No active conversation")
        }

        // Remove the last assistant message
        await MainActor.run {
            if let lastIdx = conv.messages.lastIndex(where: { !$0.isUser }) {
                conv.messages.remove(at: lastIdx)
                appState.memoryManager.save()
            }
        }

        // Switch model if requested
        if let modelEntity = differentModel,
           let selectedModel = await MainActor.run ({ modelManager.availableModels.first(where: { $0.id == modelEntity.id }) }) {
            await MainActor.run { appState.selectModel(selectedModel) }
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

        return .result(
            value: "Regenerated response: \(fullResponse)",
            dialog: "Response regenerated.",
            view: AskJARVISResultView(response: fullResponse, modelName: appState.currentModel?.name ?? "Unknown")
        )
    }
}
