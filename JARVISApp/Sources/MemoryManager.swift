import Foundation
import SwiftData

/// Persistent memory: conversations and messages stored via SwiftData.
@MainActor
final class MemoryManager: ObservableObject {
    static let shared = MemoryManager()

    private var modelContainer: ModelContainer?
    private var modelContext: ModelContext?

    private init() {}

    func setup(container: ModelContainer, context: ModelContext) {
        self.modelContainer = container
        self.modelContext = context
    }

    /// Load all conversations from persistent storage.
    func loadConversations() -> [Conversation] {
        guard let context = modelContext else { return [] }
        do {
            let descriptor = FetchDescriptor<Conversation>(sortBy: [SortDescriptor(\Conversation.updatedAt, order: .reverse)])
            return try context.fetch(descriptor)
        } catch {
            print("MemoryManager: failed to load conversations: \(error)")
            return []
        }
    }

    /// Save conversations to persistent storage.
    func saveConversations(_ conversations: [Conversation]) {
        guard let context = modelContext else { return }
        for conv in conversations {
            context.insert(conv)
        }
        do {
            try context.save()
        } catch {
            print("MemoryManager: failed to save conversations: \(error)")
        }
    }

    /// Add a message to a conversation.
    func addMessage(_ message: Message, to conversation: Conversation) {
        guard let context = modelContext else { return }
        context.insert(message)
        conversation.messages.append(message)
        conversation.updatedAt = Date()
        do {
            try context.save()
        } catch {
            print("MemoryManager: failed to add message: \(error)")
        }
    }

    /// Delete a conversation.
    func deleteConversation(_ conversation: Conversation) {
        guard let context = modelContext else { return }
        context.delete(conversation)
        do {
            try context.save()
        } catch {
            print("MemoryManager: failed to delete conversation: \(error)")
        }
    }
}
