//
//  AskJARVISIntent.swift
//  JARVISApp
//
//  Natural language chat intent for Siri, Shortcuts, and Spotlight.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct AskJARVISIntent: AppIntent {
    static let title: LocalizedStringResource = "Ask JARVIS"
    static let description = IntentDescription(
        "Send a message to JARVIS and get a response. Supports natural language queries, coding help, and general assistance.",
        categoryName: "Chat",
        searchKeywords: ["ask", "chat", "question", "help", "jarvis"]
    )

    @Parameter(title: "Message", description: "What you want to ask JARVIS")
    var message: String

    @Parameter(title: "Model", description: "Optional model to use (uses current model if not specified)")
    var model: JARVISModelEntity?

    @Parameter(title: "Conversation", description: "Optional existing conversation to continue")
    var conversation: JARVISConversationEntity?

    @Parameter(title: "Use Voice", description: "Read response aloud", default: false)
    var useVoice: Bool

    @Parameter(title: "Enable Tools", description: "Allow JARVIS to use tools", default: true)
    var enableTools: Bool

    public init() {}

    public init(message: String, model: JARVISModelEntity? = nil, conversation: JARVISConversationEntity? = nil, useVoice: Bool = false, enableTools: Bool = true) {
        self.message = message
        self.model = model
        self.conversation = conversation
        self.useVoice = useVoice
        self.enableTools = enableTools
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let appState = await MainActor.run { AppState.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }

        // Select model if specified
        if let modelEntity = model,
           let selectedModel = await MainActor.run({ ModelManager.shared.availableModels.first(where: { $0.id == modelEntity.id }) }) {
            await MainActor.run { appState.selectModel(selectedModel) }
        }

        // Get or create conversation
        let conv: Conversation
        if let convEntity = conversation,
           let existingConv = await MainActor.run({ appState.conversations.first(where: { $0.id.uuidString == convEntity.id }) }) {
            conv = existingConv
        } else {
            conv = await MainActor.run { appState.memoryManager.createConversation(title: "Siri Chat") }
            await MainActor.run { appState.conversations.insert(conv, at: 0) }
        }

        // Add user message
        let userMessage = Message(text: message, isUser: true, modelUsed: appState.currentModel?.id)
        await MainActor.run { appState.memoryManager.addMessage(userMessage, to: conv) }

        // Set as active conversation
        await MainActor.run { appState.activeConversation = conv }

        // Stream response
        var fullResponse = ""
        let systemPrompt = conv.systemPrompt

        do {
            for try await event in inferenceManager.streamEvents(
                messages: conv.messages,
                systemPrompt: systemPrompt,
                model: appState.currentModel,
                connectionMode: appState.connectionMode,
                enableToolCalling: enableTools
            ) {
                if case .delta(let text) = event {
                    fullResponse += text
                }
            }

            // Add assistant message
            let assistantMessage = Message(
                text: fullResponse,
                isUser: false,
                modelUsed: appState.currentModel?.id,
                tokensIn: nil,
                tokensOut: nil,
                latencyMs: inferenceManager.inferenceLatencyMs
            )
            await MainActor.run { appState.memoryManager.addMessage(assistantMessage, to: conv) }

            // Speak if requested
            if useVoice {
                await MainActor.run { VoiceManager.shared.speak(fullResponse) }
            }

            return .result(
                value: fullResponse,
                dialog: "JARVIS: \(fullResponse)",
                view: AskJARVISResultView(response: fullResponse, modelName: appState.currentModel?.name ?? "Unknown")
            )
        } catch {
            let errorMsg = "Error: \(error.localizedDescription)"
            return .result(
                value: errorMsg,
                dialog: errorMsg,
                view: AskJARVISResultView(response: errorMsg, modelName: appState.currentModel?.name ?? "Unknown", isError: true)
            )
        }
    }
}

/// Result view for Ask JARVIS intent
@available(iOS 16.0, *)
struct AskJARVISResultView: View {
    let response: String
    let modelName: String
    let isError: Bool

    init(response: String, modelName: String, isError: Bool = false) {
        self.response = response
        self.modelName = modelName
        self.isError = isError
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: isError ? "exclamationmark.triangle.fill" : "cpu.fill")
                    .foregroundColor(isError ? .red : .cyan)
                Text("JARVIS (\(modelName))")
                    .font(.headline)
                Spacer()
            }

            ScrollView {
                Text(response)
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 300)
        }
        .padding()
    }
}
