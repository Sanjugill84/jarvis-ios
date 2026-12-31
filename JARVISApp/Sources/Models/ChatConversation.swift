import Foundation
import SwiftData

/// A conversation in the chat interface.
@Model
public final class ChatConversation: Identifiable, Codable, Sendable {
    public let id: UUID
    public var title: String
    public var systemPrompt: String?
    public var modelId: String?
    public var messages: [Message] = []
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
    
    public var unreadCount: Int {
        messages.filter { !$0.isUser && !$0.isRead }.count
    }
    
    public var lastMessage: Message? {
        messages.last
    }
    
    public var preview: String {
        lastMessage?.text ?? "No messages"
    }
}

extension ChatConversation {
    public var unreadCount: Int {
        messages.filter { !$0.isUser && !$0.isRead }.count
    }
    
    public var lastMessage: Message? {
        messages.last
    }
    
    public var preview: String {
        lastMessage?.text ?? "No messages"
    }
}