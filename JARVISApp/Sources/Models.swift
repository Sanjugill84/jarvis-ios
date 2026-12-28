import Foundation

/// A chat message in a conversation.
final class Message: Codable, Identifiable, @unchecked Sendable {
    // @unchecked Sendable: Message is only ever accessed through MemoryManager,
    // which is @MainActor, so all reads/writes are serialized on the Main Actor.
}
    var id: UUID
    var text: String
    var isUser: Bool
    var timestamp: Date
    var modelUsed: String?
    var tokensIn: Int?
    var tokensOut: Int?
    var latencyMs: Double?

    init(text: String, isUser: Bool, modelUsed: String? = nil,
         tokensIn: Int? = nil, tokensOut: Int? = nil, latencyMs: Double? = nil) {
        self.id = UUID()
        self.text = text
        self.isUser = isUser
        self.timestamp = Date()
        self.modelUsed = modelUsed
        self.tokensIn = tokensIn
        self.tokensOut = tokensOut
        self.latencyMs = latencyMs
    }
}

/// A conversation containing messages.
final class Conversation: Codable, Identifiable, @unchecked Sendable {
    // @unchecked Sendable: Conversation is only ever accessed through MemoryManager,
    // which is @MainActor, so all reads/writes are serialized on the Main Actor.
}
    var id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date
    var messages: [Message] = []
    var systemPrompt: String?
    var connectionMode: String?
    var modelId: String?

    init(title: String, systemPrompt: String? = nil,
         connectionMode: String? = nil, modelId: String? = nil) {
        self.id = UUID()
        self.title = title
        self.createdAt = Date()
        self.updatedAt = Date()
        self.systemPrompt = systemPrompt
        self.connectionMode = connectionMode
        self.modelId = modelId
    }
}

/// Information about an available AI model.
struct ModelInfo: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let format: ModelFormat
    let sizeMB: Double
    var isLocal: Bool
    var isLoaded: Bool
    var localURL: URL?
    var downloadURL: String?
    var contextLength: Int
    var supportsVision: Bool
    var supportsTools: Bool

    enum ModelFormat: String, Codable, CaseIterable {
        case gguf = "gguf"
        case mlx = "mlx"
        case safetensors = "safetensors"
        case remote = "remote"
    }
}

/// Inference result from a model.
struct InferenceResult {
    let text: String
    let isStreaming: Bool
    let isComplete: Bool
    let tokensIn: Int?
    let tokensOut: Int?
    let latencyMs: Double?
    let error: String?
}

/// MCP tool definition.
struct MCPTool: Identifiable, Codable {
    let id: String
    let name: String
    let description: String
    let inputSchema: [String: AnyCodable]
}

/// MCP tool call result.
struct MCPToolResult: Codable {
    let toolName: String
    let success: Bool
    let output: String?
    let error: String?
}

// MARK: - Type erasure for Codable dictionaries

public struct AnyCodable: Codable, @unchecked Sendable {
    // @unchecked Sendable: AnyCodable wraps arbitrary JSON-decodable values
    // (String, Int, Bool, [String: AnyCodable], [AnyCodable]) which are inherently
    // Sendable; the type erasure over `Any` prevents automatic conformance.
}
    let value: Any

    public init(_ value: Any) {
        self.value = value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let str = try? container.decode(String.self, forKey: .value) {
            self.value = str
        } else if let int = try? container.decode(Int.self, forKey: .value) {
            self.value = int
        } else if let bool = try? container.decode(Bool.self, forKey: .value) {
            self.value = bool
        } else {
            self.value = ""
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        if let str = value as? String {
            try container.encode(str, forKey: .value)
        } else if let int = value as? Int {
            try container.encode(int, forKey: .value)
        } else if let bool = value as? Bool {
            try container.encode(bool, forKey: .value)
        }
    }

    private enum CodingKeys: String, CodingKey {
        case value
    }
}
