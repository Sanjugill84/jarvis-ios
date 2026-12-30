import Foundation

/// Persistent memory: conversations and messages stored via JSON file persistence.
@MainActor
final class MemoryManager: ObservableObject {
    static let shared = MemoryManager()

    private let conversationsURL: URL

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.conversationsURL = docs.appendingPathComponent("conversations.json", isDirectory: false)
        protectExistingMemoryFile()
    }

    /// Apply iOS Data Protection to existing pre-upgrade conversation data.
    private func protectExistingMemoryFile() {
        guard let existingData = try? Data(contentsOf: conversationsURL) else { return }
        try? existingData.write(
            to: conversationsURL,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }

    /// Load all conversations from persistent storage.
    func loadConversations() -> [Conversation] {
        guard let data = try? Data(contentsOf: conversationsURL) else { return [] }
        do {
            let conversations = try JSONDecoder().decode([Conversation].self, from: data)
            return conversations.sorted { $0.updatedAt > $1.updatedAt }
        } catch {
            print("MemoryManager: failed to load conversations: \(error)")
            return []
        }
    }

    /// Save all conversations to persistent storage.
    func save() {
        do {
            let data = try JSONEncoder().encode(conversationsCache)
            try data.write(
                to: conversationsURL,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } catch {
            print("MemoryManager: failed to save: \(error)")
        }
    }

    private var conversationsCache: [Conversation] = []

    /// Load conversations into cache.
    func loadIntoCache() {
        conversationsCache = loadConversations()
    }

    /// Add a message to a conversation and persist.
    func addMessage(_ message: Message, to conversation: Conversation) {
        if let index = conversationsCache.firstIndex(where: { $0.id == conversation.id }) {
            conversationsCache[index].messages.append(message)
            conversationsCache[index].updatedAt = Date()
            save()
        }
    }

    /// Create and persist a new conversation.
    func createConversation(title: String) -> Conversation {
        let conv = Conversation(title: title)
        conversationsCache.insert(conv, at: 0)
        save()
        return conv
    }

    /// Delete a conversation and persist.
    func deleteConversation(_ conversation: Conversation) {
        conversationsCache.removeAll { $0.id == conversation.id }
        save()
    }

    /// Get all cached conversations.
    var allConversations: [Conversation] {
        return conversationsCache
    }

    /// Set the cached conversations (used after initial load).
    func setConversations(_ conversations: [Conversation]) {
        conversationsCache = conversations
    }
}
