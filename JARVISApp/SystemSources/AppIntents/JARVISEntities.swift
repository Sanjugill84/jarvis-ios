//
//  JARVISEntities.swift
//  JARVISApp
//
//  App Intents entities for Model, Conversation, and Message.
//  Enables Siri, Shortcuts, and Spotlight to work with JARVIS data types.
//

import Foundation
import AppIntents

// MARK: - Model Entity

/// Represents an AI model available in JARVIS.
@available(iOS 16.0, *)
struct JARVISModelEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "JARVIS Model"
    static let defaultQuery = JARVISModelQuery()

    let id: String
    let name: String
    let format: String
    let sizeMB: Double
    let isLocal: Bool
    let isLoaded: Bool
    let contextLength: Int
    let supportsVision: Bool
    let supportsTools: Bool

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(name)",
            subtitle: "\(format.uppercased()) · \(String(format: "%.1f", sizeMB)) MB",
            image: .init(systemName: isLocal ? "cpu" : "cloud")
        )
    }

    static var exampleModel: JARVISModelEntity {
        JARVISModelEntity(
            id: "qwen2.5-1.5b",
            name: "Qwen 2.5 1.5B",
            format: "gguf",
            sizeMB: 950,
            isLocal: true,
            isLoaded: true,
            contextLength: 4096,
            supportsVision: false,
            supportsTools: true
        )
    }
}

/// Query for available models.
@available(iOS 16.0, *)
struct JARVISModelQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [JARVISModelEntity] {
        let models = await MainActor.run { ModelManager.shared.availableModels }
        return identifiers.compactMap { id in
            models.first(where: { $0.id == id }).map { model in
                JARVISModelEntity(
                    id: model.id,
                    name: model.name,
                    format: model.format.rawValue,
                    sizeMB: model.sizeMB,
                    isLocal: model.isLocal,
                    isLoaded: model.isLoaded,
                    contextLength: model.contextLength,
                    supportsVision: model.supportsVision,
                    supportsTools: model.supportsTools
                )
            }
        }
    }

    func suggestedEntities() async throws -> [JARVISModelEntity] {
        let models = await MainActor.run { ModelManager.shared.availableModels }
        return models.prefix(10).map { model in
            JARVISModelEntity(
                id: model.id,
                name: model.name,
                format: model.format.rawValue,
                sizeMB: model.sizeMB,
                isLocal: model.isLocal,
                isLoaded: model.isLoaded,
                contextLength: model.contextLength,
                supportsVision: model.supportsVision,
                supportsTools: model.supportsTools
            )
        }
    }

    func defaultResult() async -> JARVISModelEntity? {
        let model = await MainActor.run { ModelManager.shared.selectedModel }
        guard let model else { return nil }
        return JARVISModelEntity(
            id: model.id,
            name: model.name,
            format: model.format.rawValue,
            sizeMB: model.sizeMB,
            isLocal: model.isLocal,
            isLoaded: model.isLoaded,
            contextLength: model.contextLength,
            supportsVision: model.supportsVision,
            supportsTools: model.supportsTools
        )
    }
}

// MARK: - Conversation Entity

/// Represents a conversation in JARVIS.
@available(iOS 16.0, *)
struct JARVISConversationEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "JARVIS Conversation"
    static let defaultQuery = JARVISConversationQuery()

    let id: String
    let title: String
    let createdAt: Date
    let updatedAt: Date
    let messageCount: Int
    let modelId: String?
    let systemPrompt: String?

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(title)",
            subtitle: "\(messageCount) messages · \(RelativeDateTimeFormatter().localizedString(for: updatedAt, relativeTo: Date()))",
            image: .init(systemName: "bubble.left.and.bubble.right")
        )
    }

    static var exampleConversation: JARVISConversationEntity {
        JARVISConversationEntity(
            id: UUID().uuidString,
            title: "Swift Development",
            createdAt: Date().addingTimeInterval(-3600),
            updatedAt: Date(),
            messageCount: 12,
            modelId: "qwen2.5-1.5b",
            systemPrompt: "You are a helpful coding assistant."
        )
    }
}

/// Query for conversations.
@available(iOS 16.0, *)
struct JARVISConversationQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [JARVISConversationEntity] {
        let conversations = await MainActor.run { AppState.shared.conversations }
        return identifiers.compactMap { id in
            conversations.first(where: { $0.id.uuidString == id }).map { conv in
                JARVISConversationEntity(
                    id: conv.id.uuidString,
                    title: conv.title,
                    createdAt: conv.createdAt,
                    updatedAt: conv.updatedAt,
                    messageCount: conv.messages.count,
                    modelId: conv.modelId,
                    systemPrompt: conv.systemPrompt
                )
            }
        }
    }

    func suggestedEntities() async throws -> [JARVISConversationEntity] {
        let conversations = await MainActor.run { AppState.shared.conversations }
        return conversations.prefix(10).map { conv in
            JARVISConversationEntity(
                id: conv.id.uuidString,
                title: conv.title,
                createdAt: conv.createdAt,
                updatedAt: conv.updatedAt,
                messageCount: conv.messages.count,
                modelId: conv.modelId,
                systemPrompt: conv.systemPrompt
            )
        }
    }

    func defaultResult() async -> JARVISConversationEntity? {
        let conv = await MainActor.run { AppState.shared.activeConversation }
        guard let conv else { return nil }
        return JARVISConversationEntity(
            id: conv.id.uuidString,
            title: conv.title,
            createdAt: conv.createdAt,
            updatedAt: conv.updatedAt,
            messageCount: conv.messages.count,
            modelId: conv.modelId,
            systemPrompt: conv.systemPrompt
        )
    }
}

// MARK: - Message Entity

/// Represents a message in a JARVIS conversation.
@available(iOS 16.0, *)
struct JARVISMessageEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "JARVIS Message"
    static let defaultQuery = JARVISMessageQuery()

    let id: String
    let conversationId: String
    let text: String
    let isUser: Bool
    let timestamp: Date
    let modelUsed: String?
    let tokensIn: Int?
    let tokensOut: Int?
    let latencyMs: Double?

    var displayRepresentation: DisplayRepresentation {
        let preview = String(text.prefix(100))
        return DisplayRepresentation(
            title: "\(isUser ? "You" : "JARVIS"): \(preview)\(text.count > 100 ? "…" : "")",
            subtitle: "\(RelativeDateTimeFormatter().localizedString(for: timestamp, relativeTo: Date()))",
            image: .init(systemName: isUser ? "person.circle" : "cpu")
        )
    }

    static var exampleMessage: JARVISMessageEntity {
        JARVISMessageEntity(
            id: UUID().uuidString,
            conversationId: UUID().uuidString,
            text: "Hello! How can I help you today?",
            isUser: false,
            timestamp: Date(),
            modelUsed: "qwen2.5-1.5b",
            tokensIn: 10,
            tokensOut: 25,
            latencyMs: 45.2
        )
    }
}

/// Query for messages.
@available(iOS 16.0, *)
struct JARVISMessageQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [JARVISMessageEntity] {
        let conversations = await MainActor.run { AppState.shared.conversations }
        var allMessages: [JARVISMessageEntity] = []
        for conv in conversations {
            for msg in conv.messages {
                allMessages.append(JARVISMessageEntity(
                    id: msg.id.uuidString,
                    conversationId: conv.id.uuidString,
                    text: msg.text,
                    isUser: msg.isUser,
                    timestamp: msg.timestamp,
                    modelUsed: msg.modelUsed,
                    tokensIn: msg.tokensIn,
                    tokensOut: msg.tokensOut,
                    latencyMs: msg.latencyMs
                ))
            }
        }
        return identifiers.compactMap { id in
            allMessages.first(where: { $0.id == id })
        }
    }

    func suggestedEntities() async throws -> [JARVISMessageEntity] {
        let conversations = await MainActor.run { AppState.shared.conversations }
        var allMessages: [JARVISMessageEntity] = []
        for conv in conversations.prefix(5) {
            for msg in conv.messages.suffix(3) {
                allMessages.append(JARVISMessageEntity(
                    id: msg.id.uuidString,
                    conversationId: conv.id.uuidString,
                    text: msg.text,
                    isUser: msg.isUser,
                    timestamp: msg.timestamp,
                    modelUsed: msg.modelUsed,
                    tokensIn: msg.tokensIn,
                    tokensOut: msg.tokensOut,
                    latencyMs: msg.latencyMs
                ))
            }
        }
        return allMessages.prefix(10).map { $0 }
    }
}

// MARK: - Benchmark Result Entity

/// Represents a benchmark result for a model.
@available(iOS 16.0, *)
struct JARVISBenchmarkEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "JARVIS Benchmark"
    static let defaultQuery = JARVISBenchmarkQuery()

    let id: String
    let modelId: String
    let modelName: String
    let tokensPerSecond: Double
    let promptTokens: Int
    let generatedTokens: Int
    let latencyMs: Double
    let memoryUsedMB: Double
    let timestamp: Date

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(
            title: "\(modelName) Benchmark",
            subtitle: "\(String(format: "%.1f", tokensPerSecond)) tok/s · \(Int(latencyMs))ms latency",
            image: .init(systemName: "speedometer")
        )
    }
}

/// Query for benchmark results.
@available(iOS 16.0, *)
struct JARVISBenchmarkQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [JARVISBenchmarkEntity] {
        // In a real app, fetch from persistent storage
        return []
    }

    func suggestedEntities() async throws -> [JARVISBenchmarkEntity] {
        // Return recent benchmarks from storage
        return []
    }
}
