import Foundation
import JARVISIdentity

/// A conversation in the chat interface.
public final class ChatConversation: Identifiable, Codable, Sendable {
    public let id: UUID
    public var title: String
    public var systemPrompt: String?
    public var modelId: String?
    public var messages: [JARVISIdentity.Message] = []
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    
    public init(
        id: UUID = UUID(),
        title: String,
        systemPrompt: String? = nil,
        modelId: String? = nil
    ) {
        self.id = id
        self.title = title
        self.systemPrompt = systemPrompt
        self.modelId = modelId
    }
    
    // MARK: - Codable
    
    private enum CodingKeys: String, CodingKey {
        case id, title, systemPrompt, modelId, messages, createdAt, updatedAt
    }
    
    public required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.title = try container.decode(String.self, forKey: .title)
        self.systemPrompt = try container.decodeIfPresent(String.self, forKey: .systemPrompt)
        self.modelId = try container.decodeIfPresent(String.self, forKey: .modelId)
        self.messages = try container.decode([JARVISIdentity.Message].self, forKey: .messages)
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
        self.updatedAt = try container.decode(Date.self, forKey: .updatedAt)
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encodeIfPresent(systemPrompt, forKey: .systemPrompt)
        try container.encodeIfPresent(modelId, forKey: .modelId)
        try container.encode(messages, forKey: .messages)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
    }
    
    public var unreadCount: Int {
        messages.filter { !$0.isUser && !$0.isRead }.count
    }
    
    public var lastMessage: JARVISIdentity.Message? {
        messages.last
    }
    
    public var preview: String {
        lastMessage?.text ?? "No messages"
    }
}