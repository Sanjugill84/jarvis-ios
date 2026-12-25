import Foundation
import SwiftData

/// A chat message in a conversation.
@Model
final class Message {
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
@Model
final class Conversation {
    var id: UUID
    var title: String
    var createdAt: Date
    var updatedAt: Date
    @Relationship(deleteRule: .cascade) var messages: [Message] = []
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

struct AnyCodable: Codable {
    let value: Any

    init(_ value: Any) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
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

    func encode(to encoder: Encoder) throws {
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

// MARK: - Tool Calling Architecture

/// A tool call requested by the local model during inference.
struct ToolCall: Identifiable, Codable {
    let id: String
    let toolName: String
    let arguments: [String: AnyCodable]
    let timestamp: Date
    let sourceURL: String?      // Source URL if the tool fetched a webpage
    let retrievalTimestamp: Date? // When the tool result was retrieved
}

/// Result of a tool call execution.
struct ToolResult: Identifiable, Codable {
    let id: String
    let toolCallId: String
    let toolName: String
    let success: Bool
    let output: String?
    let error: String?
    let sources: [WebSource]?    // Web sources referenced in the result
    let timestamp: Date
}

/// A web source retrieved during research.
struct WebSource: Identifiable, Codable {
    let id: String
    let title: String
    let url: String
    let snippet: String?
    let fetchedContent: String?
    let retrievedAt: Date
    let fetchSuccess: Bool
}

/// Tool call result verification status.
enum ToolVerificationStatus: String, Codable, CaseIterable {
    case pending = "pending"
    case verified = "verified"
    case failed = "failed"
    case offline = "offline"
}

/// Security policy for tool execution.
struct ToolSecurityPolicy {
    /// Maximum number of web search results per call
    static let maxSearchResults = 5
    /// Maximum number of sources for multi-source research
    static let maxResearchSources = 3
    /// Request timeout in seconds
    static let requestTimeout: TimeInterval = 15.0
    /// Maximum fetch bytes per webpage
    static let maxFetchBytes = 200_000
    /// Allowlisted domains for website fetching
    static let allowlistedDomains: Set<String> = [
        "en.wikipedia.org", "wikipedia.org",
        "developer.mozilla.org", "docs.python.org",
        "github.com", "stackoverflow.com",
        "news.ycombinator.com",
        "bbc.com", "reuters.com", "apnews.com",
        "nature.com", "science.org",
        "arxiv.org",
    ]
    /// Whether shell execution is allowed (always false for security)
    static let allowShellExecution = false
    /// Maximum tool calls per conversation turn
    static let maxToolCallsPerTurn = 3
}
