//
//  MessageStore.swift
//  JARVISApp
//
//  Rich message persistence with full metadata support.
//  Handles text, reasoning blocks, tool calls, media, token usage, latency, and model tracking.
//
//  Created by JARVIS-NEXT specification.
//  Copyright © 2026 JARVIS. All rights reserved.
//

import Foundation
import SwiftData
import os.log

// MARK: - Message Store

/// Specialized store for message-level operations and queries.
/// Provides advanced filtering, search, and analytics on messages.
@MainActor
public final class MessageStore: ObservableObject, Sendable {
    
    // MARK: - Singleton
    
    public static let shared = MessageStore()
    
    // MARK: - Properties
    
    private let conversationStore = ConversationStore.shared
    private let logger = Logger(subsystem: "com.jarvis.app", category: "MessageStore")
    
    @Published public private(set) var recentMessages: [MessageRecord] = []
    @Published public private(set) var pinnedMessages: [MessageRecord] = []
    @Published public private(set) var bookmarkedMessages: [MessageRecord] = []
    @Published public private(set) var isLoading = false
    
    // MARK: - Initialization
    
    private init() {
        Task { await refreshCaches() }
    }
    
    // MARK: - Public API - Message Queries
    
    /// Get all messages across all conversations.
    public func getAllMessages(includeArchived: Bool = false) -> [MessageRecord] {
        let conversations = includeArchived
            ? conversationStore.conversations
            : conversationStore.conversations.filter { !$0.isArchived }
        
        return conversations.flatMap { $0.messages }.sorted { $0.timestamp > $1.timestamp }
    }
    
    /// Get messages for a specific conversation.
    public func getMessages(for conversation: ConversationRecord) -> [MessageRecord] {
        return conversation.messages.sorted { $0.timestamp < $1.timestamp }
    }
    
    /// Get messages by role.
    public func getMessages(role: MessageRole, includeArchived: Bool = false) -> [MessageRecord] {
        return getAllMessages(includeArchived: includeArchived).filter { $0.role == role }
    }
    
    /// Get user messages only.
    public var userMessages: [MessageRecord] {
        return getMessages(role: .user)
    }
    
    /// Get assistant messages only.
    public var assistantMessages: [MessageRecord] {
        return getMessages(role: .assistant)
    }
    
    /// Get messages with reasoning blocks.
    public var messagesWithReasoning: [MessageRecord] {
        return getAllMessages().filter { $0.reasoningText != nil && !$0.reasoningText!.isEmpty }
    }
    
    /// Get messages with tool calls.
    public var messagesWithToolCalls: [MessageRecord] {
        return getAllMessages().filter { $0.toolCalls != nil && !$0.toolCalls!.isEmpty }
    }
    
    /// Get messages with media attachments.
    public var messagesWithMedia: [MessageRecord] {
        return getAllMessages().filter { $0.mediaAttachments != nil && !$0.mediaAttachments!.isEmpty }
    }
    
    /// Get pinned messages across all conversations.
    public func refreshPinnedMessages() {
        pinnedMessages = getAllMessages().filter { $0.isPinned }
    }
    
    /// Get bookmarked messages across all conversations.
    public func refreshBookmarkedMessages() {
        bookmarkedMessages = getAllMessages().filter { $0.isBookmarked }
    }
    
    /// Refresh all cached collections.
    public func refreshCaches() async {
        isLoading = true
        defer { isLoading = false }
        
        recentMessages = Array(getAllMessages().prefix(100))
        refreshPinnedMessages()
        refreshBookmarkedMessages()
    }
    
    // MARK: - Search
    
    /// Search messages by text content.
    public func searchMessages(query: String, includeArchived: Bool = false) -> [MessageRecord] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }
        
        let allMessages = getAllMessages(includeArchived: includeArchived)
        let lowercasedQuery = query.lowercased()
        
        return allMessages.filter { message in
            message.text.lowercased().contains(lowercasedQuery) ||
            message.reasoningText?.lowercased().contains(lowercasedQuery) == true
        }
    }
    
    /// Search messages by model used.
    public func getMessages(modelId: String) -> [MessageRecord] {
        return getAllMessages().filter { $0.modelUsed == modelId }
    }
    
    /// Search messages by date range.
    public func getMessages(from startDate: Date, to endDate: Date) -> [MessageRecord] {
        return getAllMessages().filter { message in
            message.timestamp >= startDate && message.timestamp <= endDate
        }
    }
    
    // MARK: - Analytics
    
    /// Get token usage statistics.
    public struct TokenStatistics: Sendable {
        public let totalTokensIn: Int
        public let totalTokensOut: Int
        public let averageTokensPerMessage: Double
        public let byModel: [String: ModelTokenStats]
        
        public struct ModelTokenStats: Sendable {
            public var tokensIn: Int
            public var tokensOut: Int
            public var messageCount: Int
            
            public init(tokensIn: Int = 0, tokensOut: Int = 0, messageCount: Int = 0) {
                self.tokensIn = tokensIn
                self.tokensOut = tokensOut
                self.messageCount = messageCount
            }
        }
    }
    
    public func getTokenStatistics(includeArchived: Bool = false) -> TokenStatistics {
        let messages = getAllMessages(includeArchived: includeArchived).filter { !$0.isUser }
        
        let totalIn = messages.compactMap { $0.tokensIn }.reduce(0, +)
        let totalOut = messages.compactMap { $0.tokensOut }.reduce(0, +)
        let avgPerMessage = messages.isEmpty ? 0 : Double(totalIn + totalOut) / Double(messages.count)
        
        var byModel: [String: TokenStatistics.ModelTokenStats] = [:]
        for message in messages {
            guard let model = message.modelUsed else { continue }
            var stats = byModel[model] ?? TokenStatistics.ModelTokenStats(tokensIn: 0, tokensOut: 0, messageCount: 0)
            stats.tokensIn += message.tokensIn ?? 0
            stats.tokensOut += message.tokensOut ?? 0
            stats.messageCount += 1
            byModel[model] = stats
        }
        
        return TokenStatistics(
            totalTokensIn: totalIn,
            totalTokensOut: totalOut,
            averageTokensPerMessage: avgPerMessage,
            byModel: byModel
        )
    }
    
    /// Get latency statistics.
    public struct LatencyStatistics: Sendable {
        public let averageLatencyMs: Double
        public let medianLatencyMs: Double
        public let p95LatencyMs: Double
        public let byModel: [String: ModelLatencyStats]
        
        public struct ModelLatencyStats: Sendable {
            public let averageMs: Double
            public let medianMs: Double
            public let sampleCount: Int
            
            public init(averageMs: Double, medianMs: Double, sampleCount: Int) {
                self.averageMs = averageMs
                self.medianMs = medianMs
                self.sampleCount = sampleCount
            }
        }
    }
    
    public func getLatencyStatistics(includeArchived: Bool = false) -> LatencyStatistics {
        let messages = getAllMessages(includeArchived: includeArchived).filter { !$0.isUser && $0.latencyMs != nil }
        let latencies = messages.compactMap { $0.latencyMs }.sorted()
        
        guard !latencies.isEmpty else {
            return LatencyStatistics(averageLatencyMs: 0, medianLatencyMs: 0, p95LatencyMs: 0, byModel: [:])
        }
        
        let average = latencies.reduce(0, +) / Double(latencies.count)
        let median = latencies[latencies.count / 2]
        let p95Index = Int(Double(latencies.count) * 0.95)
        let p95 = latencies[min(p95Index, latencies.count - 1)]
        
        var byModel: [String: LatencyStatistics.ModelLatencyStats] = [:]
        var modelLatencies: [String: [Double]] = [:]
        
        for message in messages {
            guard let model = message.modelUsed, let latency = message.latencyMs else { continue }
            modelLatencies[model, default: []].append(latency)
        }
        
        for (model, lats) in modelLatencies {
            let sorted = lats.sorted()
            let avg = sorted.reduce(0, +) / Double(sorted.count)
            let med = sorted[sorted.count / 2]
            byModel[model] = LatencyStatistics.ModelLatencyStats(averageMs: avg, medianMs: med, sampleCount: sorted.count)
        }
        
        return LatencyStatistics(
            averageLatencyMs: average,
            medianLatencyMs: median,
            p95LatencyMs: p95,
            byModel: byModel
        )
    }
    
    /// Get reasoning statistics.
    public struct ReasoningStatistics: Sendable {
        public let messagesWithReasoning: Int
        public let totalReasoningTokens: Int
        public let averageReasoningTokens: Double
        public let averageReasoningDurationMs: Double
        public let byModel: [String: ModelReasoningStats]
        
        public struct ModelReasoningStats: Sendable {
            public var count: Int
            public var totalTokens: Int
            public var avgDurationMs: Double
            
            public init(count: Int = 0, totalTokens: Int = 0, avgDurationMs: Double = 0) {
                self.count = count
                self.totalTokens = totalTokens
                self.avgDurationMs = avgDurationMs
            }
        }
    }
    
    public func getReasoningStatistics(includeArchived: Bool = false) -> ReasoningStatistics {
        let messages = messagesWithReasoning
        
        let totalTokens = messages.compactMap { $0.reasoningTokens }.reduce(0, +)
        let avgTokens = messages.isEmpty ? 0 : Double(totalTokens) / Double(messages.count)
        let avgDuration = messages.compactMap { $0.reasoningDurationMs }.reduce(0, +) / Double(max(messages.count, 1))
        
        var byModel: [String: ReasoningStatistics.ModelReasoningStats] = [:]
        for message in messages {
            guard let model = message.modelUsed else { continue }
            var stats = byModel[model] ?? ReasoningStatistics.ModelReasoningStats(count: 0, totalTokens: 0, avgDurationMs: 0)
            stats.count += 1
            stats.totalTokens += message.reasoningTokens ?? 0
            if let duration = message.reasoningDurationMs {
                stats.avgDurationMs = (stats.avgDurationMs * Double(stats.count - 1) + duration) / Double(stats.count)
            }
            byModel[model] = stats
        }
        
        return ReasoningStatistics(
            messagesWithReasoning: messages.count,
            totalReasoningTokens: totalTokens,
            averageReasoningTokens: avgTokens,
            averageReasoningDurationMs: avgDuration,
            byModel: byModel
        )
    }
    
    // MARK: - Message Lifecycle
    
    /// Create a streaming message placeholder.
    @discardableResult
    public func createStreamingMessage(
        in conversation: ConversationRecord,
        modelUsed: String? = nil
    ) -> MessageRecord {
        return conversationStore.addMessage(
            to: conversation,
            text: "",
            isUser: false,
            role: .assistant,
            modelUsed: modelUsed
        )
    }
    
    /// Update streaming message with delta.
    public func appendToStreamingMessage(_ message: MessageRecord, delta: String) {
        let newText = message.text + delta
        conversationStore.updateMessage(message, text: newText, isStreaming: true)
    }
    
    /// Complete a streaming message.
    public func completeStreamingMessage(
        _ message: MessageRecord,
        tokensIn: Int? = nil,
        tokensOut: Int? = nil,
        latencyMs: Double? = nil,
        finishReason: String? = nil
    ) {
        conversationStore.updateMessage(
            message,
            isStreaming: false,
            isComplete: true,
            tokensOut: tokensOut,
            latencyMs: latencyMs,
            finishReason: finishReason
        )
        
        // Update conversation token counts
        if let conversation = message.conversation {
            if let tokensIn = tokensIn {
                conversation.totalTokensIn += tokensIn
            }
            if let tokensOut = tokensOut {
                conversation.totalTokensOut += tokensOut
            }
        }
    }
    
    /// Add reasoning block to a message.
    public func addReasoning(
        to message: MessageRecord,
        text: String,
        tokens: Int? = nil,
        durationMs: Double? = nil
    ) {
        let existingText = message.reasoningText ?? ""
        let newText = existingText.isEmpty ? text : existingText + "\n\n" + text
        
        var newTokens = message.reasoningTokens ?? 0
        if let tokens = tokens { newTokens += tokens }
        
        var newDuration = message.reasoningDurationMs ?? 0
        if let duration = durationMs { newDuration += duration }
        
        conversationStore.updateMessage(
            message,
            reasoningText: newText,
            reasoningTokens: newTokens,
            reasoningDurationMs: newDuration
        )
    }
    
    /// Add tool call to a message.
    public func addToolCall(
        to message: MessageRecord,
        name: String,
        arguments: String,
        callId: String? = nil
    ) {
        let toolCall = ToolCallRecord(name: name, arguments: arguments, callId: callId)
        toolCall.message = message
        
        var calls = message.toolCalls ?? []
        calls.append(toolCall)
        
        conversationStore.updateMessage(message, toolCalls: calls)
    }
    
    /// Add tool result to a message.
    public func addToolResult(
        to message: MessageRecord,
        callId: String,
        output: String? = nil,
        error: String? = nil,
        success: Bool
    ) {
        let toolResult = ToolResultRecord(callId: callId, output: output, error: error, success: success)
        toolResult.message = message
        
        var results = message.toolResults ?? []
        results.append(toolResult)
        
        conversationStore.updateMessage(message, toolResults: results)
    }
    
    /// Add media attachment to a message.
    public func addMediaAttachment(
        to message: MessageRecord,
        type: MediaType,
        url: String,
        thumbnailUrl: String? = nil,
        mimeType: String? = nil,
        fileSize: Int64? = nil,
        width: Int? = nil,
        height: Int? = nil,
        duration: Double? = nil
    ) {
        let attachment = MediaAttachmentRecord(
            type: type,
            url: url,
            thumbnailUrl: thumbnailUrl,
            mimeType: mimeType,
            fileSize: fileSize,
            width: width,
            height: height,
            duration: duration
        )
        attachment.message = message
        
        var attachments = message.mediaAttachments ?? []
        attachments.append(attachment)
        message.mediaAttachments = attachments
        message.syncStatus = .pending
        
        conversationStore.saveContext()
    }
    
    // MARK: - Export Helpers
    
    /// Export messages to a format suitable for external use.
    public func exportMessages(_ messages: [MessageRecord]) -> [MessageExport] {
        return messages.map { MessageExport(message: $0) }
    }
    
    /// Get messages for a specific model with full metadata.
    public func getMessagesForModel(_ modelId: String, limit: Int? = nil) -> [MessageRecord] {
        var messages = getAllMessages().filter { $0.modelUsed == modelId }
        if let limit = limit {
            messages = Array(messages.prefix(limit))
        }
        return messages
    }
    
    // MARK: - Cleanup
    
    /// Delete messages older than a specified date.
    @discardableResult
    public func deleteMessagesOlderThan(_ date: Date, dryRun: Bool = true) -> Int {
        let messagesToDelete = getAllMessages().filter { $0.timestamp < date }
        
        if !dryRun {
            for message in messagesToDelete {
                conversationStore.deleteMessage(message)
            }
        }
        
        return messagesToDelete.count
    }
    
    /// Delete all messages in a conversation (keep conversation).
    public func clearConversationMessages(_ conversation: ConversationRecord) {
        for message in conversation.messages {
            conversationStore.deleteMessage(message)
        }
    }
}