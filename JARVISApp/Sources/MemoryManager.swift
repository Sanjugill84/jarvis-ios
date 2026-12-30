import Foundation

/// Persistent conversation memory. New writes are AES-GCM encrypted; existing
/// plaintext JSON is migrated once and removed only after encrypted write succeeds.
@MainActor
final class MemoryManager: ObservableObject {
    static let shared = MemoryManager()

    private let conversationsURL: URL
    private let legacyConversationsURL: URL
    private let vaultPurpose = "conversation-memory"
    private var vaultReadFailed = false

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.conversationsURL = docs.appendingPathComponent("conversations.vault", isDirectory: false)
        self.legacyConversationsURL = docs.appendingPathComponent("conversations.json", isDirectory: false)
    }

    /// Load all conversations, migrating the legacy JSON file without losing it
    /// if encryption or persistence fails.
    func loadConversations() -> [Conversation] {
        if FileManager.default.fileExists(atPath: conversationsURL.path) {
            do {
                let data = try JARVISLocalVault.read(from: conversationsURL, purpose: vaultPurpose)
                let conversations = try JSONDecoder().decode([Conversation].self, from: data)
                return conversations.sorted { $0.updatedAt > $1.updatedAt }
            } catch {
                // Never overwrite an unreadable encrypted vault with an empty cache.
                vaultReadFailed = true
                print("MemoryManager: encrypted memory could not be opened: \(error)")
                return []
            }
        }

        guard let legacyData = try? Data(contentsOf: legacyConversationsURL) else { return [] }
        do {
            let conversations = try JSONDecoder().decode([Conversation].self, from: legacyData)
            do {
                try JARVISLocalVault.write(legacyData, to: conversationsURL, purpose: vaultPurpose)
                // Keep the source file until the encrypted file can be read back.
                let verification = try JARVISLocalVault.read(from: conversationsURL, purpose: vaultPurpose)
                _ = try JSONDecoder().decode([Conversation].self, from: verification)
                try FileManager.default.removeItem(at: legacyConversationsURL)
                vaultReadFailed = false
            } catch {
                print("MemoryManager: migration not completed; original JSON preserved: \(error)")
            }
            return conversations.sorted { $0.updatedAt > $1.updatedAt }
        } catch {
            vaultReadFailed = true
            print("MemoryManager: failed to decode legacy conversations: \(error)")
            return []
        }
    }

    /// Save all conversations using AES-GCM with a purpose-specific Keychain key.
    func save() {
        guard !vaultReadFailed else {
            print("MemoryManager: save blocked to protect the unreadable encrypted memory file.")
            return
        }
        do {
            let data = try JSONEncoder().encode(conversationsCache)
            try JARVISLocalVault.write(data, to: conversationsURL, purpose: vaultPurpose)
        } catch {
            print("MemoryManager: encrypted save failed: \(error)")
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
