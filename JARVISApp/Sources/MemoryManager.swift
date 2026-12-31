import Foundation
import JARVISIdentity

/// Memory manager for conversation persistence
@MainActor
final class MemoryManager: ObservableObject {
    static let shared = MemoryManager()

    @Published var conversations: [ChatConversation] = []

    private let storageKey = "JARVISConversations"
    private let userDefaults = UserDefaults.standard

    private init() {
        loadConversations()
    }

    func loadConversations() -> [ChatConversation] {
        guard let data = userDefaults.data(forKey: storageKey),
              let conversations = try? JSONDecoder().decode([ChatConversation].self, from: data) else {
            return []
        }
        self.conversations = conversations
        return conversations
    }

    func saveConversations(_ conversations: [ChatConversation]) {
        self.conversations = conversations
        if let data = try? JSONEncoder().encode(conversations) {
            userDefaults.set(data, forKey: storageKey)
        }
    }

    func addMessage(_ message: JARVISIdentity.Message, to conversation: ChatConversation) {
        conversation.messages.append(message)
        conversation.updatedAt = Date()
        
        // Update title from first user message if still default
        if conversation.title == "New ChatConversation" && message.isUser {
            conversation.title = String(message.text.prefix(50))
        }
        
        saveConversations(conversations)
    }

    func searchMessages(query: String) -> [JARVISIdentity.Message] {
        conversations.flatMap { $0.messages }
            .filter { $0.text.localizedCaseInsensitiveContains(query) }
    }

    func clearAllMemory() {
        conversations.removeAll()
        userDefaults.removeObject(forKey: storageKey)
    }
}