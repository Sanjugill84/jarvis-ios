//
//  ConversationStore.swift
//  JARVISApp
//
//  SQLite + SwiftData persistence for conversations with full metadata support.
//  Provides indexing for search, migration support, and thread-safe access.
//
//  Created by JARVIS-NEXT specification.
//  Copyright © 2026 JARVIS. All rights reserved.
//

import Foundation
import SwiftData
import SwiftUI
import os.log

// MARK: - Conversation Schema

/// SwiftData model for a conversation with full metadata.
/// Supports search indexing, sync status, and versioning for migrations.
@Model
public final class ConversationRecord: Identifiable, Sendable {
    // Primary identifier
    @Attribute(.unique) public var id: UUID
    
    // Core conversation data
    public var title: String
    public var summary: String?           // Auto-generated summary
    public var systemPrompt: String?      // System prompt used
    public var modelId: String?           // Model identifier used
    public var connectionMode: String?    // "local", "remote", "foundation"
    
    // Timestamps
    public var createdAt: Date
    public var updatedAt: Date
    public var lastMessageAt: Date?
    
    // Message relationship (to-many, ordered by timestamp)
    @Relationship(deleteRule: .cascade, inverse: \MessageRecord.conversation)
    public var messages: [MessageRecord]
    
    // Metadata & settings
    public var temperature: Double?
    public var topP: Double?
    public var maxTokens: Int?
    public var reasoningEnabled: Bool
    public var reasoningMaxTokens: Int?
    
    // Sync & backup
    public var syncStatus: SyncStatus
    public var lastSyncedAt: Date?
    public var deviceId: String           // Originating device
    public var version: Int               // Schema version for migrations
    
    // User interactions
    public var isPinned: Bool
    public var isArchived: Bool
    public var tags: [String]             // User-defined tags
    
    // Search indexing
    public var searchableText: String     // Aggregated text for full-text search
    
    // Statistics
    public var totalTokensIn: Int
    public var totalTokensOut: Int
    public var messageCount: Int
    
    public init(
        id: UUID = UUID(),
        title: String,
        systemPrompt: String? = nil,
        modelId: String? = nil,
        connectionMode: String? = nil,
        temperature: Double? = nil,
        topP: Double? = nil,
        maxTokens: Int? = nil,
        reasoningEnabled: Bool = false,
        reasoningMaxTokens: Int? = nil,
        deviceId: String = UIDevice.current.identifierForVendor?.uuidString ?? "unknown",
        version: Int = ConversationStore.currentSchemaVersion
    ) {
        self.id = id
        self.title = title
        self.systemPrompt = systemPrompt
        self.modelId = modelId
        self.connectionMode = connectionMode
        self.temperature = temperature
        self.topP = topP
        self.maxTokens = maxTokens
        self.reasoningEnabled = reasoningEnabled
        self.reasoningMaxTokens = reasoningMaxTokens
        self.createdAt = Date()
        self.updatedAt = Date()
        self.syncStatus = .pending
        self.deviceId = deviceId
        self.version = version
        self.isPinned = false
        self.isArchived = false
        self.tags = []
        self.searchableText = ""
        self.totalTokensIn = 0
        self.totalTokensOut = 0
        self.messageCount = 0
        self.messages = []
    }
}

/// Sync status for conversation records.
public enum SyncStatus: String, Codable, Sendable {
    case synced = "synced"
    case pending = "pending"
    case conflict = "conflict"
    case error = "error"
}

/// SwiftData model for a message with rich metadata.
/// Supports text, reasoning blocks, tool calls, media attachments.
@Model
public final class MessageRecord: Identifiable, Sendable {
    // Primary identifier
    @Attribute(.unique) public var id: UUID
    
    // Core message data
    public var text: String
    public var isUser: Bool
    public var role: MessageRole
    
    // Model & inference metadata
    public var modelUsed: String?
    public var tokensIn: Int?
    public var tokensOut: Int?
    public var latencyMs: Double?
    public var finishReason: String?
    
    // Reasoning / thinking blocks (for Qwen, etc.)
    public var reasoningText: String?
    public var reasoningTokens: Int?
    public var reasoningDurationMs: Double?
    
    // Tool calls
    public var toolCalls: [ToolCallRecord]?
    public var toolResults: [ToolResultRecord]?
    
    // Media attachments
    public var mediaAttachments: [MediaAttachmentRecord]?
    
    // Timestamps
    public var timestamp: Date
    public var createdAt: Date
    
    // Sync & status
    public var syncStatus: SyncStatus
    public var isStreaming: Bool
    public var isComplete: Bool
    
    // User interactions
    public var isPinned: Bool
    public var isBookmarked: Bool
    public var reactions: [String]        // e.g., "👍", "👎", "❤️"
    
    // Parent conversation (inverse relationship)
    @Relationship(deleteRule: .nullify, inverse: \ConversationRecord.messages)
    public var conversation: ConversationRecord?
    
    public init(
        id: UUID = UUID(),
        text: String,
        isUser: Bool,
        role: MessageRole = .user,
        modelUsed: String? = nil,
        tokensIn: Int? = nil,
        tokensOut: Int? = nil,
        latencyMs: Double? = nil,
        finishReason: String? = nil,
        reasoningText: String? = nil,
        reasoningTokens: Int? = nil,
        reasoningDurationMs: Double? = nil,
        toolCalls: [ToolCallRecord]? = nil,
        toolResults: [ToolResultRecord]? = nil,
        mediaAttachments: [MediaAttachmentRecord]? = nil,
        conversation: ConversationRecord? = nil
    ) {
        self.id = id
        self.text = text
        self.isUser = isUser
        self.role = role
        self.modelUsed = modelUsed
        self.tokensIn = tokensIn
        self.tokensOut = tokensOut
        self.latencyMs = latencyMs
        self.finishReason = finishReason
        self.reasoningText = reasoningText
        self.reasoningTokens = reasoningTokens
        self.reasoningDurationMs = reasoningDurationMs
        self.toolCalls = toolCalls
        self.toolResults = toolResults
        self.mediaAttachments = mediaAttachments
        self.timestamp = Date()
        self.createdAt = Date()
        self.syncStatus = .pending
        self.isStreaming = false
        self.isComplete = true
        self.isPinned = false
        self.isBookmarked = false
        self.reactions = []
        self.conversation = conversation
    }
}

/// Message role enumeration.
public enum MessageRole: String, Codable, Sendable {
    case system = "system"
    case user = "user"
    case assistant = "assistant"
    case tool = "tool"
}

/// Tool call record for persistence.
@Model
public final class ToolCallRecord: Identifiable, Sendable {
    @Attribute(.unique) public var id: UUID
    public var name: String
    public var arguments: String          // JSON string
    public var callId: String?            // For matching with results
    
    @Relationship(deleteRule: .cascade)
    public var message: MessageRecord?
    
    public init(
        id: UUID = UUID(),
        name: String,
        arguments: String,
        callId: String? = nil
    ) {
        self.id = id
        self.name = name
        self.arguments = arguments
        self.callId = callId
    }
}

/// Tool result record for persistence.
@Model
public final class ToolResultRecord: Identifiable, Sendable {
    @Attribute(.unique) public var id: UUID
    public var callId: String
    public var output: String?
    public var error: String?
    public var success: Bool
    
    @Relationship(deleteRule: .cascade)
    public var message: MessageRecord?
    
    public init(
        id: UUID = UUID(),
        callId: String,
        output: String? = nil,
        error: String? = nil,
        success: Bool
    ) {
        self.id = id
        self.callId = callId
        self.output = output
        self.error = error
        self.success = success
    }
}

/// Media attachment record for persistence.
@Model
public final class MediaAttachmentRecord: Identifiable, Sendable {
    @Attribute(.unique) public var id: UUID
    public var type: MediaType
    public var url: String                // Local file URL or remote URL
    public var thumbnailUrl: String?
    public var mimeType: String?
    public var fileSize: Int64?
    public var width: Int?
    public var height: Int?
    public var duration: Double?          // For audio/video
    
    @Relationship(deleteRule: .cascade)
    public var message: MessageRecord?
    
    public init(
        id: UUID = UUID(),
        type: MediaType,
        url: String,
        thumbnailUrl: String? = nil,
        mimeType: String? = nil,
        fileSize: Int64? = nil,
        width: Int? = nil,
        height: Int? = nil,
        duration: Double? = nil
    ) {
        self.id = id
        self.type = type
        self.url = url
        self.thumbnailUrl = thumbnailUrl
        self.mimeType = mimeType
        self.fileSize = fileSize
        self.width = width
        self.height = height
        self.duration = duration
    }
}

/// Media type enumeration.
public enum MediaType: String, Codable, Sendable {
    case image = "image"
    case audio = "audio"
    case video = "video"
    case document = "document"
    case other = "other"
}

// MARK: - Conversation Store

/// Thread-safe conversation store using SwiftData.
/// Provides CRUD operations, search, sync support, and migration handling.
@MainActor
public final class ConversationStore: ObservableObject, Sendable {
    
    // MARK: - Singleton
    
    public static let shared = ConversationStore()
    
    // MARK: - Schema Version
    
    /// Current schema version for migrations.
    public static let currentSchemaVersion = 1
    
    // MARK: - Properties
    
    private let modelContainer: ModelContainer
    private let modelContext: ModelContext
    private let logger = Logger(subsystem: "com.jarvis.app", category: "ConversationStore")
    
    @Published public private(set) var conversations: [ConversationRecord] = []
    @Published public private(set) var isLoading = false
    @Published public private(set) var error: Error?
    
    // MARK: - Initialization
    
    private init() {
        let schema = Schema([
            ConversationRecord.self,
            MessageRecord.self,
            ToolCallRecord.self,
            ToolResultRecord.self,
            MediaAttachmentRecord.self
        ])
        
        let config = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: false,
            allowsSave: true,
            groupContainer: .identifier("group.com.jarvis.app"),
            cloudKitDatabase: .private("iCloud.com.jarvis.app")
        )
        
        do {
            self.modelContainer = try ModelContainer(for: schema, configurations: [config])
            self.modelContext = ModelContext(modelContainer)
            self.modelContext.autosaveEnabled = true
            
            // Load initial data
            Task { await loadConversations() }
            
            logger.info("ConversationStore initialized successfully")
        } catch {
            self.logger.error("Failed to initialize ConversationStore: \(error.localizedDescription)")
            fatalError("Failed to initialize ConversationStore: \(error)")
        }
    }
    
    // MARK: - Public API
    
    /// Load all conversations (non-archived by default).
    public func loadConversations(includeArchived: Bool = false) async {
        isLoading = true
        error = nil
        
        do {
            var descriptor = FetchDescriptor<ConversationRecord>(
                sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
            )
            
            if !includeArchived {
                descriptor.predicate = #Predicate { !$0.isArchived }
            }
            
            conversations = try modelContext.fetch(descriptor)
            logger.debug("Loaded \(self.conversations.count) conversations")
        } catch {
            self.error = error
            logger.error("Failed to load conversations: \(error.localizedDescription)")
        }
        
        isLoading = false
    }
    
    /// Create a new conversation.
    @discardableResult
    public func createConversation(
        title: String,
        systemPrompt: String? = nil,
        modelId: String? = nil,
        connectionMode: String? = nil,
        temperature: Double? = nil,
        topP: Double? = nil,
        maxTokens: Int? = nil,
        reasoningEnabled: Bool = false,
        reasoningMaxTokens: Int? = nil
    ) -> ConversationRecord {
        let conversation = ConversationRecord(
            title: title,
            systemPrompt: systemPrompt,
            modelId: modelId,
            connectionMode: connectionMode,
            temperature: temperature,
            topP: topP,
            maxTokens: maxTokens,
            reasoningEnabled: reasoningEnabled,
            reasoningMaxTokens: reasoningMaxTokens
        )
        
        modelContext.insert(conversation)
        saveContext()
        
        conversations.insert(conversation, at: 0)
        logger.info("Created conversation: \(conversation.id) - \(title)")
        
        return conversation
    }
    
    /// Update conversation metadata.
    public func updateConversation(
        _ conversation: ConversationRecord,
        title: String? = nil,
        systemPrompt: String? = nil,
        modelId: String? = nil,
        connectionMode: String? = nil,
        temperature: Double? = nil,
        topP: Double? = nil,
        maxTokens: Int? = nil,
        reasoningEnabled: Bool? = nil,
        reasoningMaxTokens: Int? = nil,
        tags: [String]? = nil,
        isPinned: Bool? = nil,
        isArchived: Bool? = nil
    ) {
        if let title = title { conversation.title = title }
        if let systemPrompt = systemPrompt { conversation.systemPrompt = systemPrompt }
        if let modelId = modelId { conversation.modelId = modelId }
        if let connectionMode = connectionMode { conversation.connectionMode = connectionMode }
        if let temperature = temperature { conversation.temperature = temperature }
        if let topP = topP { conversation.topP = topP }
        if let maxTokens = maxTokens { conversation.maxTokens = maxTokens }
        if let reasoningEnabled = reasoningEnabled { conversation.reasoningEnabled = reasoningEnabled }
        if let reasoningMaxTokens = reasoningMaxTokens { conversation.reasoningMaxTokens = reasoningMaxTokens }
        if let tags = tags { conversation.tags = tags }
        if let isPinned = isPinned { conversation.isPinned = isPinned }
        if let isArchived = isArchived { conversation.isArchived = isArchived }
        
        conversation.updatedAt = Date()
        conversation.syncStatus = .pending
        
        saveContext()
        objectWillChange.send()
        logger.debug("Updated conversation: \(conversation.id)")
    }
    
    /// Delete a conversation and all its messages.
    public func deleteConversation(_ conversation: ConversationRecord) {
        modelContext.delete(conversation)
        saveContext()
        
        conversations.removeAll { $0.id == conversation.id }
        logger.info("Deleted conversation: \(conversation.id)")
    }
    
    /// Get a conversation by ID.
    public func getConversation(id: UUID) -> ConversationRecord? {
        return conversations.first { $0.id == id }
    }
    
    /// Search conversations by text.
    public func searchConversations(query: String, includeArchived: Bool = false) async -> [ConversationRecord] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return conversations
        }
        
        do {
            var descriptor = FetchDescriptor<ConversationRecord>(
                predicate: #Predicate { conversation in
                    conversation.searchableText.localizedStandardContains(query) ||
                    conversation.title.localizedStandardContains(query)
                },
                sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
            )
            
            if !includeArchived {
                descriptor.predicate = #Predicate { conversation in
                    (!conversation.isArchived) &&
                    (conversation.searchableText.localizedStandardContains(query) ||
                     conversation.title.localizedStandardContains(query))
                }
            }
            
            return try modelContext.fetch(descriptor)
        } catch {
            logger.error("Search failed: \(error.localizedDescription)")
            return []
        }
    }
    
    /// Get conversations by tag.
    public func getConversations(tag: String) -> [ConversationRecord] {
        return conversations.filter { $0.tags.contains(tag) }
    }
    
    /// Get pinned conversations.
    public var pinnedConversations: [ConversationRecord] {
        return conversations.filter { $0.isPinned }
    }
    
    /// Get archived conversations.
    public var archivedConversations: [ConversationRecord] {
        return conversations.filter { $0.isArchived }
    }
    
    /// Update searchable text for a conversation (call after adding messages).
    public func updateSearchableText(for conversation: ConversationRecord) {
        let messageTexts = conversation.messages.map { $0.text }.joined(separator: " ")
        let titleAndTags = conversation.title + " " + conversation.tags.joined(separator: " ")
        conversation.searchableText = titleAndTags + " " + messageTexts
        conversation.messageCount = conversation.messages.count
        conversation.totalTokensIn = conversation.messages.compactMap { $0.tokensIn }.reduce(0, +)
        conversation.totalTokensOut = conversation.messages.compactMap { $0.tokensOut }.reduce(0, +)
        conversation.lastMessageAt = conversation.messages.last?.timestamp
        saveContext()
    }
    
    // MARK: - Message Operations
    
    /// Add a message to a conversation.
    @discardableResult
    public func addMessage(
        to conversation: ConversationRecord,
        text: String,
        isUser: Bool,
        role: MessageRole = .user,
        modelUsed: String? = nil,
        tokensIn: Int? = nil,
        tokensOut: Int? = nil,
        latencyMs: Double? = nil,
        finishReason: String? = nil,
        reasoningText: String? = nil,
        reasoningTokens: Int? = nil,
        reasoningDurationMs: Double? = nil,
        toolCalls: [ToolCallRecord]? = nil,
        toolResults: [ToolResultRecord]? = nil,
        mediaAttachments: [MediaAttachmentRecord]? = nil
    ) -> MessageRecord {
        let message = MessageRecord(
            text: text,
            isUser: isUser,
            role: role,
            modelUsed: modelUsed,
            tokensIn: tokensIn,
            tokensOut: tokensOut,
            latencyMs: latencyMs,
            finishReason: finishReason,
            reasoningText: reasoningText,
            reasoningTokens: reasoningTokens,
            reasoningDurationMs: reasoningDurationMs,
            toolCalls: toolCalls,
            toolResults: toolResults,
            mediaAttachments: mediaAttachments,
            conversation: conversation
        )
        
        modelContext.insert(message)
        conversation.messages.append(message)
        conversation.updatedAt = Date()
        conversation.syncStatus = .pending
        
        // Update searchable text
        updateSearchableText(for: conversation)
        
        saveContext()
        logger.debug("Added message to conversation \(conversation.id): \(message.id)")
        
        return message
    }
    
    /// Update a message (e.g., during streaming).
    public func updateMessage(
        _ message: MessageRecord,
        text: String? = nil,
        isStreaming: Bool? = nil,
        isComplete: Bool? = nil,
        tokensOut: Int? = nil,
        latencyMs: Double? = nil,
        finishReason: String? = nil,
        reasoningText: String? = nil,
        reasoningTokens: Int? = nil,
        reasoningDurationMs: Double? = nil,
        toolCalls: [ToolCallRecord]? = nil,
        toolResults: [ToolResultRecord]? = nil
    ) {
        if let text = text { message.text = text }
        if let isStreaming = isStreaming { message.isStreaming = isStreaming }
        if let isComplete = isComplete { message.isComplete = isComplete }
        if let tokensOut = tokensOut { message.tokensOut = tokensOut }
        if let latencyMs = latencyMs { message.latencyMs = latencyMs }
        if let finishReason = finishReason { message.finishReason = finishReason }
        if let reasoningText = reasoningText { message.reasoningText = reasoningText }
        if let reasoningTokens = reasoningTokens { message.reasoningTokens = reasoningTokens }
        if let reasoningDurationMs = reasoningDurationMs { message.reasoningDurationMs = reasoningDurationMs }
        if let toolCalls = toolCalls { message.toolCalls = toolCalls }
        if let toolResults = toolResults { message.toolResults = toolResults }
        
        message.syncStatus = .pending
        saveContext()
    }
    
    /// Delete a message.
    public func deleteMessage(_ message: MessageRecord) {
        if let conversation = message.conversation {
            conversation.messages.removeAll { $0.id == message.id }
            conversation.updatedAt = Date()
            conversation.syncStatus = .pending
            updateSearchableText(for: conversation)
        }
        modelContext.delete(message)
        saveContext()
    }
    
    /// Toggle pin on a message.
    public func toggleMessagePin(_ message: MessageRecord) {
        message.isPinned.toggle()
        message.syncStatus = .pending
        saveContext()
    }
    
    /// Toggle bookmark on a message.
    public func toggleMessageBookmark(_ message: MessageRecord) {
        message.isBookmarked.toggle()
        message.syncStatus = .pending
        saveContext()
    }
    
    /// Add reaction to a message.
    public func addReaction(_ reaction: String, to message: MessageRecord) {
        if !message.reactions.contains(reaction) {
            message.reactions.append(reaction)
            message.syncStatus = .pending
            saveContext()
        }
    }
    
    /// Remove reaction from a message.
    public func removeReaction(_ reaction: String, from message: MessageRecord) {
        message.reactions.removeAll { $0 == reaction }
        message.syncStatus = .pending
        saveContext()
    }
    
    // MARK: - Sync Operations
    
    /// Get all conversations pending sync.
    public func getPendingSyncConversations() -> [ConversationRecord] {
        return conversations.filter { $0.syncStatus == .pending || $0.syncStatus == .error }
    }
    
    /// Get all messages pending sync.
    public func getPendingSyncMessages() -> [MessageRecord] {
        return conversations.flatMap { $0.messages }.filter { $0.syncStatus == .pending || $0.syncStatus == .error }
    }
    
    /// Mark conversation as synced.
    public func markConversationSynced(_ conversation: ConversationRecord, serverTimestamp: Date? = nil) {
        conversation.syncStatus = .synced
        conversation.lastSyncedAt = serverTimestamp ?? Date()
        saveContext()
    }
    
    /// Mark conversation sync error.
    public func markConversationSyncError(_ conversation: ConversationRecord, error: String) {
        conversation.syncStatus = .error
        saveContext()
        logger.error("Sync error for conversation \(conversation.id): \(error)")
    }
    
    /// Resolve conflict (last-write-wins by default).
    public func resolveConflict(local: ConversationRecord, remote: ConversationRecord) -> ConversationRecord {
        // Last-write-wins based on updatedAt
        if remote.updatedAt > local.updatedAt {
            // Apply remote changes
            local.title = remote.title
            local.systemPrompt = remote.systemPrompt
            local.modelId = remote.modelId
            local.connectionMode = remote.connectionMode
            local.temperature = remote.temperature
            local.topP = remote.topP
            local.maxTokens = remote.maxTokens
            local.reasoningEnabled = remote.reasoningEnabled
            local.reasoningMaxTokens = remote.reasoningMaxTokens
            local.tags = remote.tags
            local.isPinned = remote.isPinned
            local.isArchived = remote.isArchived
            local.updatedAt = remote.updatedAt
        }
        // Local wins if local is newer (no changes needed)
        local.syncStatus = .synced
        local.lastSyncedAt = Date()
        saveContext()
        return local
    }
    
    // MARK: - Migration Support
    
    /// Perform schema migration if needed.
    public func migrateIfNeeded() async {
        // Check current version and migrate
        // This is a placeholder for future schema migrations
        logger.info("Migration check complete - current version: \(ConversationStore.currentSchemaVersion)")
    }
    
    /// Export conversation to JSON for backup/transfer.
    public func exportConversation(_ conversation: ConversationRecord) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        
        // Create exportable representation
        let export = ConversationExport(
            conversation: conversation,
            messages: conversation.messages.sorted { $0.timestamp < $1.timestamp }
        )
        
        return try encoder.encode(export)
    }
    
    /// Import conversation from JSON.
    public func importConversation(from data: Data) throws -> ConversationRecord {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        
        let export = try decoder.decode(ConversationExport.self, from: data)
        
        let conversation = createConversation(
            title: export.title,
            systemPrompt: export.systemPrompt,
            modelId: export.modelId,
            connectionMode: export.connectionMode,
            temperature: export.temperature,
            topP: export.topP,
            maxTokens: export.maxTokens,
            reasoningEnabled: export.reasoningEnabled,
            reasoningMaxTokens: export.reasoningMaxTokens
        )
        
        conversation.id = export.id
        conversation.createdAt = export.createdAt
        conversation.updatedAt = export.updatedAt
        conversation.tags = export.tags
        conversation.isPinned = export.isPinned
        conversation.isArchived = export.isArchived
        
        for msgExport in export.messages {
            let toolCalls = msgExport.toolCalls?.map { ToolCallRecord(
                id: $0.id,
                name: $0.name,
                arguments: $0.arguments,
                callId: $0.callId
            ) }
            
            let toolResults = msgExport.toolResults?.map { ToolResultRecord(
                id: $0.id,
                callId: $0.callId,
                output: $0.output,
                error: $0.error,
                success: $0.success
            ) }
            
            let mediaAttachments = msgExport.mediaAttachments?.map { MediaAttachmentRecord(
                id: $0.id,
                type: $0.type,
                url: $0.url,
                thumbnailUrl: $0.thumbnailUrl,
                mimeType: $0.mimeType,
                fileSize: $0.fileSize,
                width: $0.width,
                height: $0.height,
                duration: $0.duration
            ) }
            
            let message = MessageRecord(
                id: msgExport.id,
                text: msgExport.text,
                isUser: msgExport.isUser,
                role: msgExport.role,
                modelUsed: msgExport.modelUsed,
                tokensIn: msgExport.tokensIn,
                tokensOut: msgExport.tokensOut,
                latencyMs: msgExport.latencyMs,
                finishReason: msgExport.finishReason,
                reasoningText: msgExport.reasoningText,
                reasoningTokens: msgExport.reasoningTokens,
                reasoningDurationMs: msgExport.reasoningDurationMs,
                toolCalls: toolCalls,
                toolResults: toolResults,
                mediaAttachments: mediaAttachments,
                conversation: conversation
            )
            message.timestamp = msgExport.timestamp
            message.createdAt = msgExport.createdAt
            message.isStreaming = msgExport.isStreaming
            message.isComplete = msgExport.isComplete
            message.isPinned = msgExport.isPinned
            message.isBookmarked = msgExport.isBookmarked
            message.reactions = msgExport.reactions
            message.syncStatus = msgExport.syncStatus
            
            modelContext.insert(message)
            conversation.messages.append(message)
        }
        
        updateSearchableText(for: conversation)
        saveContext()
        
        logger.info("Imported conversation: \(conversation.id)")
        return conversation
    }
    
    // MARK: - Private Helpers
    
    private func saveContext() {
        do {
            try modelContext.save()
        } catch {
            self.error = error
            logger.error("Failed to save context: \(error.localizedDescription)")
        }
    }
}

// MARK: - Export/Import Models

/// Exportable conversation representation.
public struct ConversationExport: Codable, Sendable {
    public let id: UUID
    public let title: String
    public let summary: String?
    public let systemPrompt: String?
    public let modelId: String?
    public let connectionMode: String?
    public let createdAt: Date
    public let updatedAt: Date
    public let temperature: Double?
    public let topP: Double?
    public let maxTokens: Int?
    public let reasoningEnabled: Bool
    public let reasoningMaxTokens: Int?
    public let tags: [String]
    public let isPinned: Bool
    public let isArchived: Bool
    public let messages: [MessageExport]
    
    public init(conversation: ConversationRecord, messages: [MessageRecord]) {
        self.id = conversation.id
        self.title = conversation.title
        self.summary = conversation.summary
        self.systemPrompt = conversation.systemPrompt
        self.modelId = conversation.modelId
        self.connectionMode = conversation.connectionMode
        self.createdAt = conversation.createdAt
        self.updatedAt = conversation.updatedAt
        self.temperature = conversation.temperature
        self.topP = conversation.topP
        self.maxTokens = conversation.maxTokens
        self.reasoningEnabled = conversation.reasoningEnabled
        self.reasoningMaxTokens = conversation.reasoningMaxTokens
        self.tags = conversation.tags
        self.isPinned = conversation.isPinned
        self.isArchived = conversation.isArchived
        self.messages = messages.map { MessageExport(message: $0) }
    }
}

/// Exportable message representation.
public struct MessageExport: Codable, Sendable {
    public let id: UUID
    public let text: String
    public let isUser: Bool
    public let role: MessageRole
    public let modelUsed: String?
    public let tokensIn: Int?
    public let tokensOut: Int?
    public let latencyMs: Double?
    public let finishReason: String?
    public let reasoningText: String?
    public let reasoningTokens: Int?
    public let reasoningDurationMs: Double?
    public let timestamp: Date
    public let createdAt: Date
    public let isStreaming: Bool
    public let isComplete: Bool
    public let isPinned: Bool
    public let isBookmarked: Bool
    public let reactions: [String]
    public let syncStatus: SyncStatus
    public let toolCalls: [ToolCallExport]?
    public let toolResults: [ToolResultExport]?
    public let mediaAttachments: [MediaAttachmentExport]?
    
    public init(message: MessageRecord) {
        self.id = message.id
        self.text = message.text
        self.isUser = message.isUser
        self.role = message.role
        self.modelUsed = message.modelUsed
        self.tokensIn = message.tokensIn
        self.tokensOut = message.tokensOut
        self.latencyMs = message.latencyMs
        self.finishReason = message.finishReason
        self.reasoningText = message.reasoningText
        self.reasoningTokens = message.reasoningTokens
        self.reasoningDurationMs = message.reasoningDurationMs
        self.timestamp = message.timestamp
        self.createdAt = message.createdAt
        self.isStreaming = message.isStreaming
        self.isComplete = message.isComplete
        self.isPinned = message.isPinned
        self.isBookmarked = message.isBookmarked
        self.reactions = message.reactions
        self.syncStatus = message.syncStatus
        self.toolCalls = message.toolCalls?.map { ToolCallExport(record: $0) }
        self.toolResults = message.toolResults?.map { ToolResultExport(record: $0) }
        self.mediaAttachments = message.mediaAttachments?.map { MediaAttachmentExport(record: $0) }
    }
}

/// Exportable tool call representation.
public struct ToolCallExport: Codable, Sendable {
    public let id: UUID
    public let name: String
    public let arguments: String
    public let callId: String?
    
    public init(record: ToolCallRecord) {
        self.id = record.id
        self.name = record.name
        self.arguments = record.arguments
        self.callId = record.callId
    }
}

/// Exportable tool result representation.
public struct ToolResultExport: Codable, Sendable {
    public let id: UUID
    public let callId: String
    public let output: String?
    public let error: String?
    public let success: Bool
    
    public init(record: ToolResultRecord) {
        self.id = record.id
        self.callId = record.callId
        self.output = record.output
        self.error = record.error
        self.success = record.success
    }
}

/// Exportable media attachment representation.
public struct MediaAttachmentExport: Codable, Sendable {
    public let id: UUID
    public let type: MediaType
    public let url: String
    public let thumbnailUrl: String?
    public let mimeType: String?
    public let fileSize: Int64?
    public let width: Int?
    public let height: Int?
    public let duration: Double?
    
    public init(record: MediaAttachmentRecord) {
        self.id = record.id
        self.type = record.type
        self.url = record.url
        self.thumbnailUrl = record.thumbnailUrl
        self.mimeType = record.mimeType
        self.fileSize = record.fileSize
        self.width = record.width
        self.height = record.height
        self.duration = record.duration
    }
}