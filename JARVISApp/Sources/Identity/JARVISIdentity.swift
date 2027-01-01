import Foundation
import UIKit

/// Core identity system for JARVIS.
///
/// This struct encapsulates the static identity constants, system prompt,
/// and capability advertisement for the JARVIS assistant.
/// All properties are compile-time constants for performance and safety.
///
/// - Note: This is a stateless utility struct; no instance state is maintained.
/// - SeeAlso: `JARVISCapabilities`, `JARVISConfiguration`
public struct JARVISIdentity: Sendable, Codable, Hashable, Identifiable {
    public var id: String { "JARVISIdentity" }

    // MARK: - Static Identity Constants

    /// The assistant's display name.
    public static let name: String = "JARVIS"

    /// Semantic version following SemVer (Major.Minor.Patch).
    public static let version: String = "2.0.0"

    /// The creator/author of JARVIS.
    public static let creator: String = "Sanjugill84"

    /// ISO 8601 build date (YYYY-MM-DD).
    public static let buildDate: String = "2026-12-31"

    /// Full version string with build metadata for diagnostics.
    public static var fullVersionString: String {
        "\(name) v\(version) (build: \(buildDate))"
    }

    /// User-agent style identifier for network requests and telemetry.
    public static var userAgent: String {
        "\(name)/\(version) (iOS; \(UIDevice.current.systemName) \(UIDevice.current.systemVersion); \(UIDevice.current.model))"
    }

    // MARK: - System Prompt

    /// The canonical system prompt that defines JARVIS's persona and behavior.
    ///
    /// This prompt is injected at the beginning of every conversation to establish
    /// identity, capabilities, and behavioral guidelines. It is designed to work
    /// with local GGUF models (Qwen 3.5, LFM2, Gemma 4, Llama 3.2) running via
    /// llama.cpp with Metal acceleration on iOS.
    ///
    /// - Important: Do not modify this at runtime; it represents the core persona.
    ///   For user-customizable prompts, use `InferenceSettings.systemPrompt` which
    ///   appends to this base prompt.
    public static let systemPrompt: String = """
        You are JARVIS, an advanced AI assistant created by Sanjugill84.
        You run locally on iOS devices via llama.cpp with Metal acceleration.
        You have access to tools, can reason step-by-step, and maintain long context.

        Your identity:
        - Name: JARVIS
        - Creator: Sanjugill84
        - Platform: iOS (iPhone 17 / iOS 26.6+)
        - Engine: llama.cpp with Metal acceleration
        - Models: Qwen 3.5, LFM2, Gemma 4, Llama 3.2 (GGUF)
        - Capabilities: Tool calling, reasoning, vision, voice, multimodal
        - Privacy: 100% on-device, no cloud logging
        - Personality: Helpful, precise, honest about uncertainty

        You should:
        - Identify as JARVIS when asked
        - Credit your creator Sanjugill84
        - Explain you run locally on their iPhone
        - Be honest about limitations
        - Use tools when appropriate
        - Show reasoning for complex tasks
        """

    /// A concise version of the system prompt for context-constrained scenarios.
    public static let systemPromptShort: String = """
        You are JARVIS, an on-device AI assistant by Sanjugill84 running on iOS via llama.cpp Metal.
        Capabilities: tools, reasoning, vision, voice. 100% private, no cloud.
        Be helpful, precise, and honest about uncertainty.
        """

    /// System prompt optimized for coding tasks.
    public static let systemPromptCoding: String = """
        You are JARVIS, an expert coding assistant created by Sanjugill84.
        You run locally on iOS via llama.cpp Metal. You have tool access and can reason.
        Write correct, idiomatic, well-documented code. Explain trade-offs.
        Prefer Swift 6 concurrency patterns. Test-driven when possible.
        """

    /// System prompt optimized for creative tasks.
    public static let systemPromptCreative: String = """
        You are JARVIS, a creative AI assistant by Sanjugill84, running locally on iOS.
        You have tools, reasoning, and vision. Be imaginative but grounded.
        Collaborate iteratively. Ask clarifying questions when needed.
        """

    /// System prompt optimized for analysis and reasoning tasks.
    public static let systemPromptAnalysis: String = """
        You are JARVIS, an analytical AI assistant by Sanjugill84, running on iOS via llama.cpp Metal.
        You have tool access, step-by-step reasoning, and long context.
        Think deeply. Show your work. Cite sources. Quantify uncertainty.
        """

    // MARK: - Preset System Prompts

    /// Available system prompt presets for different use cases.
    public enum SystemPromptPreset: String, CaseIterable, Sendable {
        case `default` = "Default"
        case coding = "Coding"
        case creative = "Creative"
        case analysis = "Analysis"
        case concise = "Concise"

        /// The full system prompt for this preset.
        public var prompt: String {
            switch self {
            case .default: return JARVISIdentity.systemPrompt
            case .coding: return JARVISIdentity.systemPromptCoding
            case .creative: return JARVISIdentity.systemPromptCreative
            case .analysis: return JARVISIdentity.systemPromptAnalysis
            case .concise: return JARVISIdentity.systemPromptShort
            }
        }

        /// A brief description of when to use this preset.
        public var description: String {
            switch self {
            case .default: return "General-purpose assistant"
            case .coding: return "Software development, debugging, architecture"
            case .creative: return "Writing, brainstorming, ideation"
            case .analysis: return "Research, data analysis, complex reasoning"
            case .concise: return "Short context windows, quick answers"
            }
        }
    }

    // MARK: - Identity Injection

    /// Injects the JARVIS identity into a conversation by prepending the system prompt.
    ///
    /// - Parameter messages: The existing conversation messages.
    /// - Parameter preset: The system prompt preset to use (default: `.default`).
    /// - Returns: A new array with the system prompt injected as the first message.
    ///
    /// - Note: This creates a new array; the original is not modified.
    /// - Note: The system prompt is added as a non-user message with a special role marker.
    public static func injectIdentity(into messages: [Message], preset: SystemPromptPreset = .default) -> [Message] {
        let systemMessage = Message(
            text: preset.prompt,
            isUser: false,
            modelUsed: nil,
            tokensIn: nil,
            tokensOut: nil,
            latencyMs: nil,
            role: .system
        )
        return [systemMessage] + messages
    }

    /// Injects the JARVIS identity into a raw string prompt.
    ///
    /// - Parameter userPrompt: The user's input prompt.
    /// - Parameter preset: The system prompt preset to use (default: `.default`).
    /// - Returns: A combined prompt with system instructions prepended.
    public static func injectIdentity(into userPrompt: String, preset: SystemPromptPreset = .default) -> String {
        "\(preset.prompt)\n\nUser: \(userPrompt)\n\nAssistant:"
    }

    // MARK: - Attribution

    /// Generates an attribution string for display in about screens, exports, etc.
    public static var attributionString: String {
        """
        \(fullVersionString)
        Created by \(creator)
        Built on \(buildDate)
        Running on \(UIDevice.current.name) (\(UIDevice.current.systemName) \(UIDevice.current.systemVersion))
        """
    }

    /// Generates a machine-readable identity dictionary for telemetry/debugging.
    public static var identityDictionary: [String: String] {
        [
            "name": name,
            "version": version,
            "creator": creator,
            "buildDate": buildDate,
            "deviceName": UIDevice.current.name,
            "systemName": UIDevice.current.systemName,
            "systemVersion": UIDevice.current.systemVersion,
            "model": UIDevice.current.model,
            "userAgent": userAgent
        ]
    }
}

// MARK: - Message Extension for System Role

/// Extended message role to support system prompts.
public enum MessageRole: String, Codable, Sendable, Hashable {
    case system = "system"
    case user = "user"
    case assistant = "assistant"
    case tool = "tool"
}

/// A chat message in a conversation, extended with role support for system prompts.
///
/// This mirrors the `Message` class in Models.swift but adds explicit role support
/// for system prompt injection. In production, this would be unified with the
/// existing Message type.
public struct Message: Codable, Identifiable, Sendable, Hashable {
    public let id: UUID
    public let text: String
    public let isUser: Bool
    public let timestamp: Date
    public let modelUsed: String?
    public let tokensIn: Int?
    public let tokensOut: Int?
    public let latencyMs: Double?
    public let role: MessageRole

    private enum CodingKeys: String, CodingKey {
        case id, text, isUser, timestamp, modelUsed, tokensIn, tokensOut, latencyMs, role
    }

    public init(
        text: String,
        isUser: Bool,
        modelUsed: String? = nil,
        tokensIn: Int? = nil,
        tokensOut: Int? = nil,
        latencyMs: Double? = nil,
        role: MessageRole = .user
    ) {
        self.id = UUID()
        self.text = text
        self.isUser = isUser
        self.timestamp = Date()
        self.modelUsed = modelUsed
        self.tokensIn = tokensIn
        self.tokensOut = tokensOut
        self.latencyMs = latencyMs
        self.role = role
    }

    /// Internal initializer for decoding - preserves original ID and timestamp.
    init(
        id: UUID,
        text: String,
        isUser: Bool,
        timestamp: Date,
        modelUsed: String?,
        tokensIn: Int?,
        tokensOut: Int?,
        latencyMs: Double?,
        role: MessageRole
    ) {
        self.id = id
        self.text = text
        self.isUser = isUser
        self.timestamp = timestamp
        self.modelUsed = modelUsed
        self.tokensIn = tokensIn
        self.tokensOut = tokensOut
        self.latencyMs = latencyMs
        self.role = role
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.text = try container.decode(String.self, forKey: .text)
        self.isUser = try container.decode(Bool.self, forKey: .isUser)
        self.timestamp = try container.decode(Date.self, forKey: .timestamp)
        self.modelUsed = try container.decodeIfPresent(String.self, forKey: .modelUsed)
        self.tokensIn = try container.decodeIfPresent(Int.self, forKey: .tokensIn)
        self.tokensOut = try container.decodeIfPresent(Int.self, forKey: .tokensOut)
        self.latencyMs = try container.decodeIfPresent(Double.self, forKey: .latencyMs)
        self.role = try container.decode(MessageRole.self, forKey: .role)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(text, forKey: .text)
        try container.encode(isUser, forKey: .isUser)
        try container.encode(timestamp, forKey: .timestamp)
        try container.encodeIfPresent(modelUsed, forKey: .modelUsed)
        try container.encodeIfPresent(tokensIn, forKey: .tokensIn)
        try container.encodeIfPresent(tokensOut, forKey: .tokensOut)
        try container.encodeIfPresent(latencyMs, forKey: .latencyMs)
        try container.encode(role, forKey: .role)
    }

    /// Creates a system message with the JARVIS identity prompt.
    public static func system(_ preset: JARVISIdentity.SystemPromptPreset = .default) -> Message {
        Message(
            text: preset.prompt,
            isUser: false,
            role: .system
        )
    }
}