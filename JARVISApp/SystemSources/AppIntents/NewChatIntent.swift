//
//  NewChatIntent.swift
//  JARVISApp
//
//  Start a new conversation with optional model selection.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct NewChatIntent: AppIntent {
    static let title: LocalizedStringResource = "New JARVIS Chat"
    static let description = IntentDescription(
        "Start a fresh conversation. Optionally specify a model and system prompt.",
        categoryName: "Chat",
        searchKeywords: ["new", "chat", "conversation", "fresh", "start"]
    )

    @Parameter(title: "Title", description: "Optional title for the new conversation")
    var title: String?

    @Parameter(title: "Model", description: "Model to use for this conversation")
    var model: JARVISModelEntity?

    @Parameter(title: "System Prompt", description: "Custom system prompt for this conversation")
    var systemPrompt: String?

    @Parameter(title: "First Message", description: "Optional first message to send")
    var firstMessage: String?

    public init() {}

    public init(title: String? = nil, model: JARVISModelEntity? = nil, systemPrompt: String? = nil, firstMessage: String? = nil) {
        self.title = title
        self.model = model
        self.systemPrompt = systemPrompt
        self.firstMessage = firstMessage
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let appState = await MainActor.run { AppState.shared }
        let modelManager = await MainActor.run { ModelManager.shared }

        // Select model if specified
        if let modelEntity = model,
           let selectedModel = await MainActor.run ({ modelManager.availableModels.first(where: { $0.id == modelEntity.id }) }) {
            await MainActor.run { appState.selectModel(selectedModel) }
        }

        // Create new conversation
        let convTitle = title ?? "New Conversation"
        let conv = await MainActor.run { appState.memoryManager.createConversation(title: convTitle) }

        // Set system prompt if provided
        if let prompt = systemPrompt {
            await MainActor.run { conv.systemPrompt = prompt }
            await MainActor.run { appState.memoryManager.save() }
        }

        // Set model ID on conversation
        if let currentModel = await MainActor.run ({ appState.currentModel }) {
            await MainActor.run { conv.modelId = currentModel.id }
            await MainActor.run { appState.memoryManager.save() }
        }

        // Add to conversations and set as active
        await MainActor.run {
            appState.conversations.insert(conv, at: 0)
            appState.activeConversation = conv
        }

        // Send first message if provided
        if let firstMsg = firstMessage {
            let userMessage = Message(text: firstMsg, isUser: true, modelUsed: appState.currentModel?.id)
            await MainActor.run { appState.memoryManager.addMessage(userMessage, to: conv) }

            var fullResponse = ""
            for try await event in appState.inferenceManager.streamEvents(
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
                latencyMs: appState.inferenceManager.inferenceLatencyMs
            )
            await MainActor.run { appState.memoryManager.addMessage(assistantMessage, to: conv) }

            return .result(
                value: "Started new conversation: \(convTitle)\n\nJARVIS: \(fullResponse)",
                dialog: "Started new conversation. JARVIS replied.",
                view: NewChatResultView(conversation: conv, firstResponse: fullResponse)
            )
        }

        return .result(
            value: "Started new conversation: \(convTitle)",
            dialog: "Ready to chat in '\(convTitle)'",
            view: NewChatResultView(conversation: conv, firstResponse: nil)
        )
    }
}

/// Result view for New Chat intent
@available(iOS 16.0, *)
struct NewChatResultView: View {
    let conversation: Conversation
    let firstResponse: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .foregroundColor(.cyan)
                Text(conversation.title)
                    .font(.headline)
                Spacer()
                if let modelId = conversation.modelId {
                    Text(modelId)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color(UIColor.tertiarySystemBackground))
                        .cornerRadius(6)
                }
            }

            if let response = firstResponse {
                Divider()
                Text("JARVIS:")
                    .font(.caption.weight(.medium))
                    .foregroundColor(.secondary)
                Text(response)
                    .font(.body)
                    .textSelection(.enabled)
            } else {
                Text("Conversation ready. Send a message to begin.")
                    .font(.body)
                    .foregroundColor(.secondary)
            }
        }
        .padding()
    }
}

/// Intent to clear current conversation and start fresh
@available(iOS 16.0, *)
@preconcurrency
struct ClearCurrentChatIntent: AppIntent {
    static let title: LocalizedStringResource = "Clear Current Chat"
    static let description = IntentDescription("Clear the current conversation and start a new one")

    @Parameter(title: "Confirm", description: "Confirm you want to clear the current chat", default: false)
    var confirm: Bool

    public init() {}

    public init(confirm: Bool = false) {
        self.confirm = confirm
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard confirm else {
            throw IntentError("Please confirm to clear the current chat")
        }

        let appState = await MainActor.run { AppState.shared }
        await MainActor.run { appState.startNewConversation() }

        return .result(
            value: "Started new conversation",
            dialog: "Chat cleared. New conversation started."
        )
    }
}
