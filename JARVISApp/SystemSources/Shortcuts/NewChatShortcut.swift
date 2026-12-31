//
//  NewChatShortcut.swift
//  JARVISApp
//
//  Shortcuts for starting new conversations instantly.
//

import Foundation
import AppIntents

// MARK: - New Chat Shortcut

@available(iOS 16.0, *)
struct NewChatShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "New Chat"
    static var description: LocalizedStringResource = "Start a new JARVIS conversation"

    static var phrases: [LocalizedStringResource] = [
        "New chat with \(.applicationName)",
        "Start chat \(.applicationName)",
        "Fresh conversation \(.applicationName)",
        "New JARVIS chat"
    ]

    static var intent: some AppIntent {
        NewChatIntent()
    }

    static var parameterSummary: some ParameterSummary {
        Summary("Start new chat \(\.$title)")
    }
}

/// Shortcut for new chat with specific model
@available(iOS 16.0, *)
struct NewChatWithModelShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "New Chat (Model)"
    static var description: LocalizedStringResource = "Start a new conversation with a specific model"

    static var phrases: [LocalizedStringResource] = [
        "New chat with model in \(.applicationName)",
        "Start conversation with model \(.applicationName)"
    ]

    static var intent: some AppIntent {
        NewChatIntent()
    }

    static var parameterSummary: some ParameterSummary {
        Summary("New chat \(\.$title) using \(\.$model)")
    }
}

/// Shortcut for new coding chat
@available(iOS 16.0, *)
struct NewCodeChatShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Code Chat"
    static var description: LocalizedStringResource = "Start a new coding-focused conversation"

    static var phrases: [LocalizedStringResource] = [
        "Code chat with \(.applicationName)",
        "Coding conversation \(.applicationName)",
        "Programming chat \(.applicationName)"
    ]

    static var intent: some AppIntent {
        NewChatIntent(
            title: "Code Session",
            model: nil,
            systemPrompt: "You are a senior software engineer. Provide clean, idiomatic code with explanations. Follow best practices. Include error handling and tests.",
            firstMessage: nil
        )
    }
}

/// Shortcut for new creative chat
@available(iOS 16.0, *)
struct NewCreativeChatShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Creative Chat"
    static var description: LocalizedStringResource = "Start a new creative writing conversation"

    static var phrases: [LocalizedStringResource] = [
        "Creative chat with \(.applicationName)",
        "Writing chat \(.applicationName)",
        "Creative writing \(.applicationName)"
    ]

    static var intent: some AppIntent {
        NewChatIntent(
            title: "Creative Writing",
            model: nil,
            systemPrompt: "You are a creative writing assistant. Help with storytelling, character development, dialogue, and narrative structure. Be imaginative and engaging.",
            firstMessage: nil
        )
    }
}

/// Shortcut for new analysis chat
@available(iOS 16.0, *)
struct NewAnalysisChatShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Analysis Chat"
    static var description: LocalizedStringResource = "Start a new data analysis conversation"

    static var phrases: [LocalizedStringResource] = [
        "Analysis chat with \(.applicationName)",
        "Data analysis \(.applicationName)",
        "Analyze with \(.applicationName)"
    ]

    static var intent: some AppIntent {
        NewChatIntent(
            title: "Data Analysis",
            model: nil,
            systemPrompt: "You are a data analyst. Break down complex problems, provide structured analysis, cite sources, and present actionable insights with evidence.",
            firstMessage: nil
        )
    }
}

/// Shortcut to clear and start fresh
@available(iOS 16.0, *)
struct FreshStartShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Fresh Start"
    static var description: LocalizedStringResource = "Clear current chat and start completely fresh"

    static var phrases: [LocalizedStringResource] = [
        "Fresh start \(.applicationName)",
        "Reset chat \(.applicationName)",
        "Clear and start \(.applicationName)"
    ]

    static var intent: some AppIntent {
        FreshStartIntent()
    }
}

@available(iOS 16.0, *)
struct FreshStartIntent: AppIntent {
    static let title: LocalizedStringResource = "Fresh Start"
    static let description = IntentDescription("Clear current conversation and start a new one")

    @Parameter(title: "Confirm", description: "Confirm you want to clear current chat", default: false)
    var confirm: Bool

    init() {}

    init(confirm: Bool) {
        self.confirm = confirm
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard confirm else {
            throw IntentError("Please confirm to clear the current chat")
        }

        let appState = await MainActor.run { AppState.shared }
        await MainActor.run { appState.startNewConversation() }

        return .result(
            value: "Started fresh conversation",
            dialog: "Chat cleared. New conversation started."
        )
    }
}

/// Shortcut to continue last conversation with new message
@available(iOS 16.0, *)
struct ContinueWithMessageShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Continue With"
    static var description: LocalizedStringResource = "Add a message to the current conversation"

    static var phrases: [LocalizedStringResource] = [
        "Continue \(.applicationName) with",
        "Add to \(.applicationName)",
        "Reply in \(.applicationName)"
    ]

    static var intent: some AppIntent {
        ContinueConversationIntent()
    }
}

@available(iOS 16.0, *)
struct ContinueConversationIntent: AppIntent {
    static let title: LocalizedStringResource = "Continue Conversation"
    static let description = IntentDescription("Add a message to the current active conversation")

    @Parameter(title: "Message", description: "Message to send")
    var message: String

    init() {}

    init(message: String) {
        self.message = message
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let appState = await MainActor.run { AppState.shared }
        let inferenceManager = await MainActor.run { appState.inferenceManager }

        guard let conv = await MainActor.run ({ appState.activeConversation }) else {
            throw IntentError("No active conversation. Start a new chat first.")
        }

        // Add user message
        let userMessage = Message(text: message, isUser: true, modelUsed: appState.currentModel?.id)
        await MainActor.run { appState.memoryManager.addMessage(userMessage, to: conv) }

        // Generate response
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
            value: "JARVIS: \(fullResponse)",
            dialog: "JARVIS replied."
        )
    }
}

/// Shortcut to delete current conversation
@available(iOS 16.0, *)
struct DeleteConversationShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Delete Chat"
    static var description: LocalizedStringResource = "Delete the current conversation"

    static var phrases: [LocalizedStringResource] = [
        "Delete chat \(.applicationName)",
        "Remove conversation \(.applicationName)",
        "Delete JARVIS chat"
    ]

    static var intent: some AppIntent {
        DeleteCurrentConversationIntent()
    }
}

@available(iOS 16.0, *)
struct DeleteCurrentConversationIntent: AppIntent {
    static let title: LocalizedStringResource = "Delete Current Conversation"
    static let description = IntentDescription("Delete the currently active conversation")

    @Parameter(title: "Confirm", description: "Confirm deletion", default: false)
    var confirm: Bool

    init() {}

    init(confirm: Bool) {
        self.confirm = confirm
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard confirm else {
            throw IntentError("Please confirm to delete the current conversation")
        }

        let appState = await MainActor.run { AppState.shared }
        let memoryManager = await MainActor.run { MemoryManager.shared }

        guard let conv = await MainActor.run ({ appState.activeConversation }) else {
            throw IntentError("No active conversation to delete")
        }

        let title = conv.title
        await MainActor.run { memoryManager.deleteConversation(conv) }
        await MainActor.run {
            appState.conversations.removeAll { $0.id == conv.id }
            appState.activeConversation = appState.conversations.first
        }

        return .result(
            value: "Deleted conversation: \(title)",
            dialog: "Conversation deleted."
        )
    }
}

/// Shortcut to archive old conversations
@available(iOS 16.0, *)
struct ArchiveChatsShortcut: AppShortcut {
    static var shortTitle: LocalizedStringResource = "Archive Chats"
    static var description: LocalizedStringResource = "Archive conversations older than 30 days"

    static var phrases: [LocalizedStringResource] = [
        "Archive chats \(.applicationName)",
        "Archive old conversations \(.applicationName)",
        "Clean up \(.applicationName)"
    ]

    static var intent: some AppIntent {
        ArchiveOldConversationsIntent()
    }
}

@available(iOS 16.0, *)
struct ArchiveOldConversationsIntent: AppIntent {
    static let title: LocalizedStringResource = "Archive Old Conversations"
    static let description = IntentDescription("Archive conversations older than specified days")

    @Parameter(title: "Days", description: "Archive conversations older than this many days", default: 30)
    var days: Int

    init() {}

    init(days: Int) {
        self.days = days
    }

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let memoryManager = await MainActor.run { MemoryManager.shared }
        let conversations = await MainActor.run { memoryManager.allConversations }
        let cutoff = Date().addingTimeInterval(-Double(days) * 86400)
        let toArchive = conversations.filter { $0.updatedAt < cutoff }

        // In a real implementation, this would move to archive storage
        // For now, just report
        return .result(
            value: "Found \(toArchive.count) conversations older than \(days) days. Archiving not yet implemented.",
            dialog: "\(toArchive.count) conversations qualify for archiving."
        )
    }
}
