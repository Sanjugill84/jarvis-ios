import Foundation
import UniformTypeIdentifiers

/// Persistent memory: conversations and messages stored via JSON file persistence.
@MainActor
final class MemoryManager: ObservableObject {
    static let shared = MemoryManager()

    private let conversationsURL: URL

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.conversationsURL = docs.appendingPathComponent("conversations.json", isDirectory: false)
    }

    // MARK: - Core Persistence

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
            try data.write(to: conversationsURL)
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

    // MARK: - Export / Import

    /// Export format for conversations.
    struct ExportFormat: Codable {
        let version: Int
        let exportedAt: Date
        let appVersion: String
        let conversations: [Conversation]
    }

    /// Export all conversations to JSON data.
    func exportConversationsJSON() throws -> Data {
        let format = ExportFormat(
            version: 1,
            exportedAt: Date(),
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown",
            conversations: conversationsCache
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(format)
    }

    /// Export conversations to a file URL.
    func exportConversations(to url: URL) throws {
        let data = try exportConversationsJSON()
        try data.write(to: url, options: .atomic)
    }

    /// Export conversations as Markdown.
    func exportConversationsMarkdown() -> String {
        var output = "# JARVIS Conversations Export\n\n"
        output += "Exported: \(DateFormatter.iso8601.string(from: Date()))\n"
        output += "Conversations: \(conversationsCache.count)\n\n"

        for conv in conversationsCache {
            output += "## \(conv.title)\n"
            output += "*Created: \(DateFormatter.iso8601.string(from: conv.createdAt))*  "
            output += "*Updated: \(DateFormatter.iso8601.string(from: conv.updatedAt))*\n\n"

            for msg in conv.messages {
                let role = msg.isUser ? "**You**" : "**JARVIS**"
                output += "\(role) *\(DateFormatter.iso8601.string(from: msg.timestamp))*\n\n"
                output += "\(msg.text)\n\n"
                if let model = msg.modelUsed {
                    output += "*Model: \(model)*  "
                }
                if let latency = msg.latencyMs {
                    output += "*Latency: \(Int(latency))ms*  "
                }
                output += "\n---\n\n"
            }
        }
        return output
    }

    /// Export conversations as Markdown to a file URL.
    func exportConversationsMarkdown(to url: URL) throws {
        let markdown = exportConversationsMarkdown()
        try markdown.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Import conversations from JSON data.
    /// - Parameter merge: If true, merge with existing conversations. If false, replace all.
    /// - Returns: Number of conversations imported.
    @discardableResult
    func importConversations(from data: Data, merge: Bool = true) throws -> Int {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let format = try decoder.decode(ExportFormat.self, from: data)

        if merge {
            // Merge: add conversations that don't already exist (by ID)
            let existingIDs = Set(conversationsCache.map { $0.id })
            let newConversations = format.conversations.filter { !existingIDs.contains($0.id) }
            conversationsCache.insert(contentsOf: newConversations, at: 0)
        } else {
            // Replace all
            conversationsCache = format.conversations
        }
        save()
        return format.conversations.count
    }

    /// Import conversations from a file URL.
    @discardableResult
    func importConversations(from url: URL, merge: Bool = true) throws -> Int {
        let data = try Data(contentsOf: url)
        return try importConversations(from: data, merge: merge)
    }

    /// Supported export formats.
    enum ExportType: String, CaseIterable, Identifiable {
        case json = "JSON"
        case markdown = "Markdown"

        var id: String { rawValue }
        var fileExtension: String {
            switch self {
            case .json: return "json"
            case .markdown: return "md"
            }
        }
        var utType: UTType {
            switch self {
            case .json: return .json
            case .markdown: return .plainText
            }
        }
    }
}

// MARK: - DateFormatter Extension

private extension DateFormatter {
    static let iso8601: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZZZZZ"
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()
}