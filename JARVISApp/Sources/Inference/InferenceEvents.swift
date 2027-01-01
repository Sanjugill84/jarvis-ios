//
//  InferenceEvents.swift
//  JARVISApp
//
//  Rich streaming events for the Advanced Inference Engine.
//  Supports delta tokens, thinking blocks, tool calls, statistics, and status updates.
//

import Foundation

// MARK: - Tool Call & Result Types

/// A tool call requested by the model during inference.
public struct ToolCall: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let toolName: String
    public let arguments: [String: AnyCodable]
    public let timestamp: Date
    public let sourceURL: String?
    public let retrievalTimestamp: Date?

    public init(
        id: String = UUID().uuidString,
        toolName: String,
        arguments: [String: AnyCodable],
        timestamp: Date = Date(),
        sourceURL: String? = nil,
        retrievalTimestamp: Date? = nil
    ) {
        self.id = id
        self.toolName = toolName
        self.arguments = arguments
        self.timestamp = timestamp
        self.sourceURL = sourceURL
        self.retrievalTimestamp = retrievalTimestamp
    }
}

/// Result of a tool call execution.
public struct ToolResult: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let toolCallId: String
    public let toolName: String
    public let success: Bool
    public let output: String?
    public let error: String?
    public let sources: [WebSource]?
    public let timestamp: Date

    public init(
        id: String = UUID().uuidString,
        toolCallId: String,
        toolName: String,
        success: Bool,
        output: String?,
        error: String?,
        sources: [WebSource]? = nil,
        timestamp: Date = Date()
    ) {
        self.id = id
        self.toolCallId = toolCallId
        self.toolName = toolName
        self.success = success
        self.output = output
        self.error = error
        self.sources = sources
        self.timestamp = timestamp
    }
}

/// A web source retrieved during a tool call.
public struct WebSource: Identifiable, Codable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let url: String
    public let snippet: String?
    public let fetchedContent: String?
    public let retrievedAt: Date
    public let fetchSuccess: Bool

    public init(
        id: String = UUID().uuidString,
        title: String,
        url: String,
        snippet: String? = nil,
        fetchedContent: String? = nil,
        retrievedAt: Date = Date(),
        fetchSuccess: Bool = false
    ) {
        self.id = id
        self.title = title
        self.url = url
        self.snippet = snippet
        self.fetchedContent = fetchedContent
        self.retrievedAt = retrievedAt
        self.fetchSuccess = fetchSuccess
    }
}

// MARK: - Generation Statistics

/// Detailed statistics for a generation round.
public struct GenerationStats: Codable, Sendable, Equatable {
    public let promptTokens: Int
    public let generatedTokens: Int
    public let prefillSeconds: Double
    public let decodeSeconds: Double
    public let totalSeconds: Double
    public let tokensPerSecond: Double
    public let promptTokensPerSecond: Double
    public let peakMemoryMB: Double?
    public let kvCacheSizeMB: Double?
    public let backend: InferenceBackend?
    public let modelName: String?
    public let quantization: String?
    public let contextLength: Int?
    public let gpuLayers: Int?
    public let batchSize: Int?
    public let flashAttentionEnabled: Bool?
    public let speculativeDecodingEnabled: Bool?
    public let draftModelName: String?
    public let acceptanceRate: Double?

    public init(
        promptTokens: Int,
        generatedTokens: Int,
        prefillSeconds: Double,
        decodeSeconds: Double,
        peakMemoryMB: Double? = nil,
        kvCacheSizeMB: Double? = nil,
        backend: InferenceBackend? = nil,
        modelName: String? = nil,
        quantization: String? = nil,
        contextLength: Int? = nil,
        gpuLayers: Int? = nil,
        batchSize: Int? = nil,
        flashAttentionEnabled: Bool? = nil,
        speculativeDecodingEnabled: Bool? = nil,
        draftModelName: String? = nil,
        acceptanceRate: Double? = nil
    ) {
        self.promptTokens = promptTokens
        self.generatedTokens = generatedTokens
        self.prefillSeconds = prefillSeconds
        self.decodeSeconds = decodeSeconds
        self.totalSeconds = prefillSeconds + decodeSeconds
        self.tokensPerSecond = decodeSeconds > 0 ? Double(generatedTokens) / decodeSeconds : 0
        self.promptTokensPerSecond = prefillSeconds > 0 ? Double(promptTokens) / prefillSeconds : 0
        self.peakMemoryMB = peakMemoryMB
        self.kvCacheSizeMB = kvCacheSizeMB
        self.backend = backend
        self.modelName = modelName
        self.quantization = quantization
        self.contextLength = contextLength
        self.gpuLayers = gpuLayers
        self.batchSize = batchSize
        self.flashAttentionEnabled = flashAttentionEnabled
        self.speculativeDecodingEnabled = speculativeDecodingEnabled
        self.draftModelName = draftModelName
        self.acceptanceRate = acceptanceRate
    }

    /// Overall latency in milliseconds (time to first token + decode).
    public var latencyMs: Double {
        totalSeconds * 1000
    }

    /// Time to first token in milliseconds.
    public var ttftMs: Double {
        prefillSeconds * 1000
    }

    /// Decode latency in milliseconds per token.
    public var decodeLatencyMsPerToken: Double {
        generatedTokens > 0 ? (decodeSeconds * 1000) / Double(generatedTokens) : 0
    }
}

// MARK: - Inference Backend

/// Available inference backends with capability flags.
public enum InferenceBackend: String, CaseIterable, Sendable, Codable {
    case llamaMetal = "llama.cpp + Metal"
    case foundationModels = "Apple Foundation Models"
    case remote = "JARVIS VM / OpenAI"

    /// Whether this backend supports tool/function calling.
    public var supportsTools: Bool {
        switch self {
        case .llamaMetal, .foundationModels, .remote:
            return true
        }
    }

    /// Whether this backend supports vision/image understanding.
    public var supportsVision: Bool {
        switch self {
        case .llamaMetal, .foundationModels, .remote:
            return true
        }
    }

    /// Whether this backend supports reasoning/thinking blocks.
    public var supportsReasoning: Bool {
        switch self {
        case .llamaMetal, .foundationModels, .remote:
            return true
        }
    }

    /// Whether this backend runs fully on-device.
    public var isOnDevice: Bool {
        switch self {
        case .llamaMetal, .foundationModels:
            return true
        case .remote:
            return false
        }
    }

    /// Whether this backend requires network connectivity.
    public var requiresNetwork: Bool {
        switch self {
        case .remote:
            return true
        case .llamaMetal, .foundationModels:
            return false
        }
    }

    /// Human-readable display name.
    public var displayName: String {
        rawValue
    }

    /// Short identifier for logging/telemetry.
    public var identifier: String {
        switch self {
        case .llamaMetal: return "llama-metal"
        case .foundationModels: return "foundation-models"
        case .remote: return "remote"
        }
    }
}

// MARK: - Rich Streaming Events

/// Rich events emitted during inference streaming.
/// Provides fine-grained updates for UI rendering including thinking blocks,
/// tool calls, performance statistics, and status messages.
public enum InferenceEvent: Sendable {
    /// A token delta (partial text output).
    case delta(String)

    /// Thinking/reasoning block started (Qwen 3.5, Foundation Models).
    case thinkingStart

    /// Thinking/reasoning block ended.
    case thinkingEnd

    /// Incremental thinking content (for streaming thinking display).
    case thinkingDelta(String)

    /// A thinking block was folded/collapsed in UI.
    case thinkingFolded(String)

    /// Tool call started execution.
    case toolStarted(ToolCall)

    /// Tool call finished with result.
    case toolFinished(ToolResult)

    /// Generation performance statistics.
    case stats(GenerationStats)

    /// Status message for UI (loading, switching backends, etc.).
    case status(String)

    /// An error occurred during inference.
    case error(Error)

    /// Inference completed successfully.
    case completed

    /// Inference was cancelled by user.
    case cancelled
}

// MARK: - Event Extensions

extension InferenceEvent {
    /// Whether this event represents textual output for the chat bubble.
    public var isTextualOutput: Bool {
        switch self {
        case .delta, .thinkingDelta:
            return true
        default:
            return false
        }
    }

    /// Whether this event is a thinking-related event.
    public var isThinkingEvent: Bool {
        switch self {
        case .thinkingStart, .thinkingEnd, .thinkingDelta, .thinkingFolded:
            return true
        default:
            return false
        }
    }

    /// Whether this event is a tool-related event.
    public var isToolEvent: Bool {
        switch self {
        case .toolStarted, .toolFinished:
            return true
        default:
            return false
        }
    }

    /// Extract text content if this is a textual event.
    public var textContent: String? {
        switch self {
        case .delta(let text), .thinkingDelta(let text):
            return text
        default:
            return nil
        }
    }

    /// Get the tool call if this is a tool event.
    public var toolCall: ToolCall? {
        switch self {
        case .toolStarted(let call):
            return call
        default:
            return nil
        }
    }

    /// Get the tool result if this is a tool finished event.
    public var toolResult: ToolResult? {
        switch self {
        case .toolFinished(let result):
            return result
        default:
            return nil
        }
    }

    /// Get stats if this is a stats event.
    public var stats: GenerationStats? {
        switch self {
        case .stats(let stats):
            return stats
        default:
            return nil
        }
    }
}

// MARK: - Inference Configuration

/// Configuration for a single inference request.
public struct InferenceRequest: Sendable, Codable {
    public let messages: [ChatMessage]
    public let systemPrompt: String?
    public let samplingOptions: SamplingOptions
    public let model: ModelInfo?
    public let backend: InferenceBackend?
    public let enableToolCalling: Bool
    public let enableThinking: Bool
    public let maxRounds: Int
    public let temperature: Double?
    public let topP: Double?
    public let maxTokens: Int?

    public init(
        messages: [ChatMessage],
        systemPrompt: String? = nil,
        samplingOptions: SamplingOptions,
        model: ModelInfo? = nil,
        backend: InferenceBackend? = nil,
        enableToolCalling: Bool = true,
        enableThinking: Bool = false,
        maxRounds: Int = 3,
        temperature: Double? = nil,
        topP: Double? = nil,
        maxTokens: Int? = nil
    ) {
        self.messages = messages
        self.systemPrompt = systemPrompt
        self.samplingOptions = samplingOptions
        self.model = model
        self.backend = backend
        self.enableToolCalling = enableToolCalling
        self.enableThinking = enableThinking
        self.maxRounds = maxRounds
        self.temperature = temperature
        self.topP = topP
        self.maxTokens = maxTokens
    }
}

/// A chat message for inference.
public struct ChatMessage: Sendable, Codable, Equatable {
    public let role: String
    public let content: String
    public let name: String?
    public let toolCallId: String?
    public let toolCalls: [ToolCall]?

    public init(
        role: String,
        content: String,
        name: String? = nil,
        toolCallId: String? = nil,
        toolCalls: [ToolCall]? = nil
    ) {
        self.role = role
        self.content = content
        self.name = name
        self.toolCallId = toolCallId
        self.toolCalls = toolCalls
    }

    // Equatable conformance for ToolCall array
    public static func == (lhs: ChatMessage, rhs: ChatMessage) -> Bool {
        lhs.role == rhs.role &&
        lhs.content == rhs.content &&
        lhs.name == rhs.name &&
        lhs.toolCallId == rhs.toolCallId &&
        lhs.toolCalls?.count == rhs.toolCalls?.count &&
        (lhs.toolCalls?.elementsEqual(rhs.toolCalls ?? [], by: { $0.id == $1.id && $0.toolName == $1.toolName && $0.arguments == $1.arguments }) ?? true)
    }

    public static func system(_ content: String) -> ChatMessage {
        ChatMessage(role: "system", content: content)
    }

    public static func user(_ content: String) -> ChatMessage {
        ChatMessage(role: "user", content: content)
    }

    public static func assistant(_ content: String) -> ChatMessage {
        ChatMessage(role: "assistant", content: content)
    }

    public static func tool(_ content: String, toolCallId: String) -> ChatMessage {
        ChatMessage(role: "tool", content: content, toolCallId: toolCallId)
    }
}

/// Sampling options for token generation.
public struct SamplingOptions: Sendable, Codable, Equatable {
    public var temperature: Float
    public var topP: Float
    public var topK: Int32
    public var minP: Float
    public var repeatPenalty: Float
    public var repeatLastN: Int32
    public var maxTokens: Int
    public var seed: UInt64
    public var enableThinking: Bool
    public var mirostat: Int
    public var mirostatTau: Float
    public var mirostatEta: Float
    public var grammar: String?
    public var jsonSchema: String?

    public init(
        temperature: Float = 0.7,
        topP: Float = 0.9,
        topK: Int32 = 40,
        minP: Float = 0.05,
        repeatPenalty: Float = 1.1,
        repeatLastN: Int32 = 64,
        maxTokens: Int = 1024,
        seed: UInt64 = 0,
        enableThinking: Bool = false,
        mirostat: Int = 0,
        mirostatTau: Float = 5.0,
        mirostatEta: Float = 0.1,
        grammar: String? = nil,
        jsonSchema: String? = nil
    ) {
        self.temperature = temperature
        self.topP = topP
        self.topK = topK
        self.minP = minP
        self.repeatPenalty = repeatPenalty
        self.repeatLastN = repeatLastN
        self.maxTokens = maxTokens
        self.seed = seed
        self.enableThinking = enableThinking
        self.mirostat = mirostat
        self.mirostatTau = mirostatTau
        self.mirostatEta = mirostatEta
        self.grammar = grammar
        self.jsonSchema = jsonSchema
    }
}

// MARK: - Model Info (shared with Models.swift)

/// Information about an available AI model.
public struct ModelInfo: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let format: ModelFormat
    public let sizeMB: Double
    public let isLocal: Bool
    public let isLoaded: Bool
    public let localURL: URL?
    public let downloadURL: String?
    public let contextLength: Int
    public let supportsVision: Bool
    public let supportsTools: Bool
    public let supportsReasoning: Bool
    public let quantization: String?
    public let parameterCount: UInt64?
    public let architecture: String?
    public let description: String?
    public let hfRepo: String?
    public let sha256: String?

    public enum ModelFormat: String, Codable, CaseIterable, Sendable {
        case gguf = "gguf"
        case mlx = "mlx"
        case safetensors = "safetensors"
        case remote = "remote"
        case foundationModels = "foundation-models"
    }

    public init(
        id: String,
        name: String,
        format: ModelFormat,
        sizeMB: Double,
        isLocal: Bool,
        isLoaded: Bool = false,
        localURL: URL? = nil,
        downloadURL: String? = nil,
        contextLength: Int = 4096,
        supportsVision: Bool = false,
        supportsTools: Bool = false,
        supportsReasoning: Bool = false,
        quantization: String? = nil,
        parameterCount: UInt64? = nil,
        architecture: String? = nil,
        description: String? = nil,
        hfRepo: String? = nil,
        sha256: String? = nil
    ) {
        self.id = id
        self.name = name
        self.format = format
        self.sizeMB = sizeMB
        self.isLocal = isLocal
        self.isLoaded = isLoaded
        self.localURL = localURL
        self.downloadURL = downloadURL
        self.contextLength = contextLength
        self.supportsVision = supportsVision
        self.supportsTools = supportsTools
        self.supportsReasoning = supportsReasoning
        self.quantization = quantization
        self.parameterCount = parameterCount
        self.architecture = architecture
        self.description = description
        self.hfRepo = hfRepo
        self.sha256 = sha256
    }
}

// MARK: - Type Erasure for Codable

/// Type-erased container for arbitrary JSON-decodable values.
public struct AnyCodable: Codable, @unchecked Sendable, Equatable {
    public let value: Any

    public init(_ value: Any) {
        self.value = value
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self.value = NSNull()
        } else if let bool = try? container.decode(Bool.self) {
            self.value = bool
        } else if let int = try? container.decode(Int.self) {
            self.value = int
        } else if let double = try? container.decode(Double.self) {
            self.value = double
        } else if let str = try? container.decode(String.self) {
            self.value = str
        } else if let array = try? container.decode([AnyCodable].self) {
            self.value = array.map { $0.value }
        } else if let dictionary = try? container.decode([String: AnyCodable].self) {
            self.value = dictionary.mapValues { $0.value }
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "AnyCodable: unsupported JSON value"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        if value is NSNull {
            try container.encodeNil()
        } else if let bool = value as? Bool {
            try container.encode(bool)
        } else if let int = value as? Int {
            try container.encode(int)
        } else if let double = value as? Double {
            try container.encode(double)
        } else if let str = value as? String {
            try container.encode(str)
        } else if let codable = value as? AnyCodable {
            try container.encode(codable)
        } else if let array = value as? [AnyCodable] {
            try container.encode(array)
        } else if let array = value as? [Any] {
            try container.encode(array.map { AnyCodable($0) })
        } else if let dictionary = value as? [String: AnyCodable] {
            try container.encode(dictionary)
        } else if let dictionary = value as? [String: Any] {
            try container.encode(dictionary.mapValues { AnyCodable($0) })
        } else {
            try container.encode(String(describing: value))
        }
    }
}

public extension AnyCodable {
    static func == (lhs: AnyCodable, rhs: AnyCodable) -> Bool {
        switch (lhs.value, rhs.value) {
        case (is NSNull, is NSNull):
            return true
        case let (lhsBool as Bool, rhsBool as Bool):
            return lhsBool == rhsBool
        case let (lhsInt as Int, rhsInt as Int):
            return lhsInt == rhsInt
        case let (lhsDouble as Double, rhsDouble as Double):
            return lhsDouble == rhsDouble
        case let (lhsString as String, rhsString as String):
            return lhsString == rhsString
        case let (lhsArray as [AnyCodable], rhsArray as [AnyCodable]):
            return lhsArray == rhsArray
        case let (lhsDict as [String: AnyCodable], rhsDict as [String: AnyCodable]):
            return lhsDict == rhsDict
        default:
            return false
        }
    }
}