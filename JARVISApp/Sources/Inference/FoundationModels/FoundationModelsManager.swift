import Foundation

/// FoundationModels manager for iOS 26+ on-device LLM
/// Uses Apple's FoundationModels framework for on-device inference
@MainActor
final class FoundationModelsManager: ObservableObject {
    static let shared = FoundationModelsManager()

    @Published var isAvailable = false
    @Published var isInitialized = false
    @Published var currentSession: FoundationModelSession?
    @Published var availableModels: [FoundationModelInfo] = []
    @Published var selectedModel: FoundationModelInfo?
    @Published var isGenerating = false
    @Published var lastError: String?

    private init() {}

    /// Initialize FoundationModels framework
    func initialize() async {
        guard !isInitialized else { return }

        if #available(iOS 26.0, *) {
            await checkAvailability()
            await loadAvailableModels()
            isInitialized = true
        } else {
            isAvailable = false
            lastError = "FoundationModels requires iOS 26.0 or later"
        }
    }

    @available(iOS 26.0, *)
    private func checkAvailability() async {
        // Check if FoundationModels is available on this device
        // This would use the actual FoundationModels framework APIs
        do {
            // Simulated check - in reality would use:
            // let availability = try await SystemLanguageModel.availability
            isAvailable = true // Placeholder
        } catch {
            isAvailable = false
            lastError = error.localizedDescription
        }
    }

    @available(iOS 26.0, *)
    private func loadAvailableModels() async {
        // Load available on-device models
        // This would use actual FoundationModels APIs
        availableModels = [
            FoundationModelInfo(
                id: "apple.foundationmodels.small",
                name: "Apple On-Device Small",
                description: "Optimized for speed and efficiency",
                parameterCount: 3_000_000_000,
                contextLength: 8192,
                capabilities: [.chat, .summarization, .toolUse],
                isDownloaded: true
            ),
            FoundationModelInfo(
                id: "apple.foundationmodels.medium",
                name: "Apple On-Device Medium",
                description: "Balanced quality and performance",
                parameterCount: 7_000_000_000,
                contextLength: 16384,
                capabilities: [.chat, .summarization, .toolUse, .reasoning],
                isDownloaded: true
            ),
            FoundationModelInfo(
                id: "apple.foundationmodels.large",
                name: "Apple On-Device Large",
                description: "Highest quality on-device model",
                parameterCount: 15_000_000_000,
                contextLength: 32768,
                capabilities: [.chat, .summarization, .toolUse, .reasoning, .coding],
                isDownloaded: false // Requires download
            )
        ]
        
        selectedModel = availableModels.first { $0.isDownloaded }
    }

    /// Create a new chat session
    func createSession(model: FoundationModelInfo? = nil, systemPrompt: String? = nil) async -> FoundationModelSession? {
        guard isAvailable, #available(iOS 26.0, *) else { return nil }

        let sessionModel = model ?? selectedModel ?? availableModels.first
        guard let sessionModel = sessionModel else { return nil }

        do {
            // In reality, would use:
            // let session = try await SystemLanguageModelSession(model: sessionModel.id, systemPrompt: systemPrompt)
            let session = FoundationModelSession(
                id: UUID().uuidString,
                model: sessionModel,
                systemPrompt: systemPrompt
            )
            currentSession = session
            return session
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }

    /// Generate response from the model
    func generateResponse(
        prompt: String,
        session: FoundationModelSession? = nil,
        options: GenerationOptions = GenerationOptions()
    ) async throws -> String {
        guard isAvailable, #available(iOS 26.0, *) else {
            throw FoundationModelsError.notAvailable
        }

        isGenerating = true
        defer { isGenerating = false }

        let activeSession = session ?? currentSession
        guard let activeSession = activeSession else {
            throw FoundationModelsError.noActiveSession
        }

        do {
            // In reality, would use:
            // let response = try await activeSession.generate(prompt: prompt, options: options)
            // Simulated response
            let response = "This is a simulated response from FoundationModels for: \(prompt)"
            
            // Update session history
            activeSession.addExchange(user: prompt, assistant: response)
            
            return response
        } catch {
            lastError = error.localizedDescription
            throw error
        }
    }

    /// Stream response from the model
    func streamResponse(
        prompt: String,
        session: FoundationModelSession? = nil,
        options: GenerationOptions = GenerationOptions(),
        onChunk: @escaping (String) -> Void
    ) async throws {
        guard isAvailable, #available(iOS 26.0, *) else {
            throw FoundationModelsError.notAvailable
        }

        isGenerating = true
        defer { isGenerating = false }

        let activeSession = session ?? currentSession
        guard let activeSession = activeSession else {
            throw FoundationModelsError.noActiveSession
        }

        do {
            // In reality, would use:
            // for try await chunk in activeSession.stream(prompt: prompt, options: options) { onChunk(chunk) }
            // Simulated streaming
            let words = "This is a simulated streaming response from FoundationModels for your prompt.".split(separator: " ")
            var accumulated = ""
            for word in words {
                accumulated += word + " "
                onChunk(accumulated)
                try await Task.sleep(nanoseconds: 50_000_000) // 50ms per word
            }
            
            activeSession.addExchange(user: prompt, assistant: accumulated)
        } catch {
            lastError = error.localizedDescription
            throw error
        }
    }

    /// Download a model
    func downloadModel(_ model: FoundationModelInfo) async throws {
        guard isAvailable, #available(iOS 26.0, *) else {
            throw FoundationModelsError.notAvailable
        }

        // In reality, would use:
        // try await SystemLanguageModel.download(model.id)
        
        // Update local state
        if let index = availableModels.firstIndex(where: { $0.id == model.id }) {
            availableModels[index].isDownloaded = true
            if selectedModel?.id == model.id {
                selectedModel = availableModels[index]
            }
        }
    }

    /// Delete a downloaded model
    func deleteModel(_ model: FoundationModelInfo) async throws {
        guard isAvailable, #available(iOS 26.0, *) else {
            throw FoundationModelsError.notAvailable
        }

        // In reality, would use:
        // try await SystemLanguageModel.delete(model.id)
        
        // Update local state
        if let index = availableModels.firstIndex(where: { $0.id == model.id }) {
            availableModels[index].isDownloaded = false
        }
    }

    /// Get model info for a specific model
    func getModelInfo(_ modelId: String) -> FoundationModelInfo? {
        availableModels.first { $0.id == modelId }
    }
}

// MARK: - Supporting Types

struct FoundationModelInfo: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let description: String
    let parameterCount: Int
    let contextLength: Int
    let capabilities: [ModelCapability]
    var isDownloaded: Bool

    var formattedParameterCount: String {
        if parameterCount >= 1_000_000_000 {
            return String(format: "%.1fB", Double(parameterCount) / 1_000_000_000)
        }
        return "\(parameterCount)"
    }
}

enum ModelCapability: String, Codable, CaseIterable {
    case chat = "Chat"
    case summarization = "Summarization"
    case toolUse = "Tool Use"
    case reasoning = "Reasoning"
    case coding = "Coding"
    case translation = "Translation"
}

struct FoundationModelSession: Identifiable {
    let id: String
    let model: FoundationModelInfo
    let systemPrompt: String?
    var exchanges: [ChatExchange] = []
    let createdAt = Date()

    mutating func addExchange(user: String, assistant: String) {
        exchanges.append(ChatExchange(user: user, assistant: assistant, timestamp: Date()))
    }
}

struct ChatExchange: Identifiable, Codable {
    let id = UUID()
    let user: String
    let assistant: String
    let timestamp: Date
}

struct GenerationOptions: Codable {
    var temperature: Double = 0.7
    var maxTokens: Int = 2048
    var topP: Double = 0.9
    var stopSequences: [String] = []
    var tools: [ToolDefinition] = []

    struct ToolDefinition: Codable {
        let name: String
        let description: String
        let parameters: [String: AnyCodable]
    }
}

struct AnyCodable: Codable {
    let value: Any

    init(_ value: Any) {
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let bool = try? container.decode(Bool.self) {
            value = bool
        } else if let int = try? container.decode(Int.self) {
            value = int
        } else if let double = try? container.decode(Double.self) {
            value = double
        } else if let string = try? container.decode(String.self) {
            value = string
        } else if let array = try? container.decode([AnyCodable].self) {
            value = array.map { $0.value }
        } else if let dict = try? container.decode([String: AnyCodable].self) {
            value = dict.mapValues { $0.value }
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Cannot decode value")
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch value {
        case let bool as Bool: try container.encode(bool)
        case let int as Int: try container.encode(int)
        case let double as Double: try container.encode(double)
        case let string as String: try container.encode(string)
        case let array as [Any]: try container.encode(array.map(AnyCodable.init))
        case let dict as [String: Any]: try container.encode(dict.mapValues(AnyCodable.init))
        default: throw EncodingError.invalidValue(value, EncodingError.Context(codingPath: encoder.codingPath, debugDescription: "Cannot encode value"))
        }
    }
}

enum FoundationModelsError: LocalizedError {
    case notAvailable
    case noActiveSession
    case modelNotDownloaded
    case generationFailed(String)

    var errorDescription: String? {
        switch self {
        case .notAvailable:
            return "FoundationModels is not available on this device"
        case .noActiveSession:
            return "No active session. Create a session first."
        case .modelNotDownloaded:
            return "Model is not downloaded"
        case .generationFailed(let message):
            return "Generation failed: \(message)"
        }
    }
}

// MARK: - Preview

#Preview {
    FoundationModelsManager.shared
}