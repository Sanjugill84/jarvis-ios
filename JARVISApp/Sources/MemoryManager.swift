import Foundation
import SwiftData

/// Persistent memory: conversations and messages stored via SwiftData.
@MainActor
final class MemoryManager: ObservableObject {
    static let shared = MemoryManager()

    private var modelContext: ModelContext?

    private init() {}

    /// Connect the SwiftData model context from SwiftUI's environment.
    func setup(context: ModelContext) {
        self.modelContext = context
    }

    /// Load all conversations from persistent storage.
    func loadConversations() -> [Conversation] {
        guard let context = modelContext else { return [] }
        do {
            let descriptor = FetchDescriptor<Conversation>(
                sortBy: [SortDescriptor(\Conversation.updatedAt, order: .reverse)]
            )
            return try context.fetch(descriptor)
        } catch {
            print("MemoryManager: failed to load conversations: \(error)")
            return []
        }
    }

    /// Save changes to persistent storage.
    func save() {
        guard let context = modelContext else { return }
        do {
            try context.save()
        } catch {
            print("MemoryManager: failed to save: \(error)")
        }
    }

    /// Add a message to a conversation and persist.
    func addMessage(_ message: Message, to conversation: Conversation) {
        guard let context = modelContext else { return }
        context.insert(message)
        conversation.messages.append(message)
        conversation.updatedAt = Date()
        save()
    }

    /// Create and persist a new conversation.
    func createConversation(title: String) -> Conversation {
        guard let context = modelContext else {
            return Conversation(title: title)
        }
        let conv = Conversation(title: title)
        context.insert(conv)
        save()
        return conv
    }

    /// Delete a conversation and persist.
    func deleteConversation(_ conversation: Conversation) {
        guard let context = modelContext else { return }
        context.delete(conversation)
        save()
    }
}
