//
//  ClearHistoryIntent.swift
//  JARVISApp
//
//  Clear conversation history with confirmation.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct ClearHistoryIntent: AppIntent {
    static let title: LocalizedStringResource = "Clear JARVIS History"
    static let description = IntentDescription(
        "Clear all conversation history. This action cannot be undone.",
        categoryName: "Data",
        searchKeywords: ["clear", "delete", "history", "conversations", "reset", "wipe"]
    )

    @Parameter(title: "Confirm", description: "Type 'DELETE' to confirm (case-sensitive)", default: "")
    var confirmation: String

    @Parameter(title: "Scope", description: "What to clear", default: .all)
    var scope: ClearScope

    @Parameter(title: "Keep Current", description: "Keep the active conversation", default: false)
    var keepCurrent: Bool

    public init() {}

    public init(confirmation: String = "", scope: ClearScope = .all, keepCurrent: Bool = false) {
        self.confirmation = confirmation
        self.scope = scope
        self.keepCurrent = keepCurrent
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard confirmation == "DELETE" else {
            throw IntentError("Please type 'DELETE' to confirm this irreversible action")
        }

        let memoryManager = await MainActor.run { MemoryManager.shared }
        let appState = await MainActor.run { AppState.shared }

        let conversations = await MainActor.run { memoryManager.allConversations }
        guard !conversations.isEmpty else {
            return .result(value: "No conversations to clear", dialog: "History is already empty")
        }

        var deletedCount = 0

        switch scope {
        case .all:
            if keepCurrent, let active = await MainActor.run ({ appState.activeConversation }) {
                // Delete all except active
                for conv in conversations where conv.id != active.id {
                    await MainActor.run { memoryManager.deleteConversation(conv) }
                    deletedCount += 1
                }
                await MainActor.run {
                    appState.conversations = [active]
                }
            } else {
                // Delete all
                for conv in conversations {
                    await MainActor.run { memoryManager.deleteConversation(conv) }
                    deletedCount += 1
                }
                await MainActor.run {
                    appState.conversations = []
                    appState.activeConversation = nil
                    appState.startNewConversation()
                }
            }

        case .olderThan(let days):
            let cutoff = Date().addingTimeInterval(-Double(days) * 86400)
            let toDelete = conversations.filter { $0.updatedAt < cutoff }
            for conv in toDelete {
                if keepCurrent && conv.id == (await MainActor.run { appState.activeConversation?.id }) {
                    continue
                }
                await MainActor.run { memoryManager.deleteConversation(conv) }
                deletedCount += 1
            }
            await MainActor.run {
                appState.conversations = conversations.filter { !toDelete.contains($0) || (keepCurrent && $0.id == appState.activeConversation?.id) }
            }

        case .exceptPinned:
            // In a real app, conversations would have a pinned property
            // For now, treat as all
            throw IntentError("Pinned conversations not yet supported")
        }

        return .result(
            value: "Cleared \(deletedCount) conversation\(deletedCount == 1 ? "" : "s")\(keepCurrent ? " (kept current)" : "")",
            dialog: "History cleared. \(deletedCount) conversations removed."
        )
    }
}

@available(iOS 16.0, *)
enum ClearScope: String, AppEnum, CaseIterable, Sendable {
    case all = "all"
    case olderThan = "olderThan"
    case exceptPinned = "exceptPinned"

    static var typeDisplayRepresentation: TypeDisplayRepresentation = "Clear Scope"
    static var caseDisplayRepresentations: [ClearScope: DisplayRepresentation] = [
        .all: "All Conversations",
        .olderThan: "Older Than X Days",
        .exceptPinned: "Except Pinned"
    ]
}

/// Parameter for olderThan scope
@available(iOS 16.0, *)
struct ClearScopeOlderThanParameter: ParameterSummary {
    static var summary: String = "Clear conversations older than \(days) days"

    @Parameter(title: "Days", description: "Delete conversations older than this many days")
    var days: Int
}

/// Intent to delete a specific conversation
@available(iOS 16.0, *)
@preconcurrency
struct DeleteConversationIntent: AppIntent {
    static let title: LocalizedStringResource = "Delete JARVIS Conversation"
    static let description = IntentDescription("Delete a specific conversation by title or ID")

    @Parameter(title: "Conversation", description: "Conversation to delete")
    var conversation: JARVISConversationEntity

    @Parameter(title: "Confirm", description: "Confirm deletion", default: false)
    var confirm: Bool

    public init() {}

    public init(conversation: JARVISConversationEntity, confirm: Bool = false) {
        self.conversation = conversation
        self.confirm = confirm
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard confirm else {
            throw IntentError("Please confirm to delete this conversation")
        }

        let memoryManager = await MainActor.run { MemoryManager.shared }
        let appState = await MainActor.run { AppState.shared }

        guard let conv = await MainActor.run ({ appState.conversations.first(where: { $0.id.uuidString == conversation.id }) }) else {
            throw IntentError("Conversation not found")
        }

        let title = conv.title
        await MainActor.run { memoryManager.deleteConversation(conv) }
        await MainActor.run {
            appState.conversations.removeAll { $0.id == conv.id }
            if appState.activeConversation?.id == conv.id {
                appState.activeConversation = appState.conversations.first
            }
        }

        return .result(
            value: "Deleted conversation: \(title)",
            dialog: "Conversation deleted."
        )
    }
}

/// Intent to archive conversations (move to archive, not delete)
@available(iOS 16.0, *)
@preconcurrency
struct ArchiveConversationsIntent: AppIntent {
    static let title: LocalizedStringResource = "Archive JARVIS Conversations"
    static let description = IntentDescription("Archive old conversations to reduce clutter")

    @Parameter(title: "Older Than Days", description: "Archive conversations older than this many days", default: 30)
    var olderThanDays: Int

    @Parameter(title: "Confirm", description: "Confirm archiving", default: false)
    var confirm: Bool

    public init() {}

    public init(olderThanDays: Int = 30, confirm: Bool = false) {
        self.olderThanDays = olderThanDays
        self.confirm = confirm
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard confirm else {
            throw IntentError("Please confirm to archive conversations")
        }

        // In a real implementation, this would move conversations to an archive file
        // For now, we'll just report what would be archived
        let memoryManager = await MainActor.run { MemoryManager.shared }
        let conversations = await MainActor.run { memoryManager.allConversations }
        let cutoff = Date().addingTimeInterval(-Double(olderThanDays) * 86400)
        let toArchive = conversations.filter { $0.updatedAt < cutoff }

        return .result(
            value: "Would archive \(toArchive.count) conversations older than \(olderThanDays) days",
            dialog: "Archiving not yet implemented. \(toArchive.count) conversations qualify."
        )
    }
}
