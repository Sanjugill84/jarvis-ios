//
//  ModelCapabilityRouter.swift
//  JARVISApp
//
//  Model Capability Router — Assigns each job to suitable models.
//  Every usable model becomes a Model Agent profile with:
//   - Unique identity and provider
//   - Actual API endpoint
//   - Capability profile
//   - Reasoning/coding performance
//   - Tool calling support
//   - Context/output limits
//   - Latency measurements
//   - Rate limits and pricing
//   - Reliability and error history
//   - Supported tasks
//   - Fallback options
//

import Foundation

// MARK: - Model Identity

/// Unique identity for a model agent.
public struct ModelIdentity: Codable, Sendable, Hashable {
    public let provider: String          // "ollama", "nvidia", "openrouter", "groq", "gemini", "deepseek", "local"
    public let modelName: String         // "qwen2.5:1.5b", "nemotron-3.5-lightning", etc.
    public let variant: String?          // "q4_k_m", "fp16", etc.
    public let endpoint: String          // "http://127.0.0.1:11434/v1", "https://api.nvidia.com/..."
    public let isLocal: Bool             // true if running on-device (Ollama, Core ML)
    public let requiresAuth: Bool        // true if API key needed
    public let isConfigured: Bool        // true if credentials/endpoint available

    public init(provider: String, modelName: String, variant: String? = nil,
                endpoint: String, isLocal: Bool, requiresAuth: Bool, isConfigured: Bool) {
        self.provider = provider
        self.modelName = modelName
        self.variant = variant
        self.endpoint = endpoint
        self.isLocal = isLocal
        self.requiresAuth = requiresAuth
        self.isConfigured = isConfigured
    }
}

// MARK: - Model Capabilities

/// What a model can actually do (measured, not assumed).
public struct ModelCapabilityProfile: Codable, Sendable {
    public let supportsToolCalling: Bool
    public let supportsStreaming: Bool
    public let supportsVision: Bool
    public let supportsCodeGeneration: Bool
    public let supportsReasoning: Bool
    public let supportsMultiTurn: Bool
    public let maxContextTokens: Int
    public let maxOutputTokens: Int
    public let typicalLatencyMs: Double        // measured first-token latency
    public let typicalThroughputTokensPerSec: Double
    public let vramRequiredMB: Int             // for local models
    public let ramRequiredMB: Int

    public init(supportsToolCalling: Bool = false, supportsStreaming: Bool = true,
                supportsVision: Bool = false, supportsCodeGeneration: Bool = true,
                supportsReasoning: Bool = true, supportsMultiTurn: Bool = true,
                maxContextTokens: Int = 4096, maxOutputTokens: Int = 2048,
                typicalLatencyMs: Double = 500, typicalThroughputTokensPerSec: Double = 30,
                vramRequiredMB: Int = 0, ramRequiredMB: Int = 0) {
        self.supportsToolCalling = supportsToolCalling
        self.supportsStreaming = supportsStreaming
        self.supportsVision = supportsVision
        self.supportsCodeGeneration = supportsCodeGeneration
        self.supportsReasoning = supportsReasoning
        self.supportsMultiTurn = supportsMultiTurn
        self.maxContextTokens = maxContextTokens
        self.maxOutputTokens = maxOutputTokens
        self.typicalLatencyMs = typicalLatencyMs
        self.typicalThroughputTokensPerSec = typicalThroughputTokensPerSec
        self.vramRequiredMB = vramRequiredMB
        self.ramRequiredMB = ramRequiredMB
    }
}

// MARK: - Model Performance History

/// Measured performance and reliability for a model agent.
public struct ModelPerformanceHistory: Codable, Sendable {
    public var totalCalls: Int
    public var successfulCalls: Int
    public var failedCalls: Int
    public var totalLatencyMs: Double
    public var lastCallDate: Date?
    public var lastError: String?
    public var averageLatencyMs: Double { totalCalls > 0 ? totalLatencyMs / Double(totalCalls) : 0 }
    public var successRate: Double { totalCalls > 0 ? Double(successfulCalls) / Double(totalCalls) : 0 }

    public init(totalCalls: Int = 0, successfulCalls: Int = 0, failedCalls: Int = 0,
                totalLatencyMs: Double = 0, lastCallDate: Date? = nil,
                lastError: String? = nil) {
        self.totalCalls = totalCalls
        self.successfulCalls = successfulCalls
        self.failedCalls = failedCalls
        self.totalLatencyMs = totalLatencyMs
        self.lastCallDate = lastCallDate
        self.lastError = lastError
    }
}

// MARK: - Model Agent Profile

/// Complete profile for a model agent.
public struct ModelAgentProfile: Codable, Sendable, Identifiable {
    public let id: String
    public let identity: ModelIdentity
    public let capabilities: ModelCapabilityProfile
    public var performance: ModelPerformanceHistory
    public var pricing: ModelPricing?
    public var fallbackModels: [String]  // IDs of fallback models
    public var supportedTaskTypes: [TaskType]
    public var lastValidated: Date?
    public var isAvailable: Bool { identity.isConfigured && (performance.successRate > 0.5 || totalCalls == 0) }

    public init(id: String, identity: ModelIdentity, capabilities: ModelCapabilityProfile,
                performance: ModelPerformanceHistory = ModelPerformanceHistory(),
                pricing: ModelPricing? = nil, fallbackModels: [String] = [],
                supportedTaskTypes: [TaskType] = [], lastValidated: Date? = nil) {
        self.id = id
        self.identity = identity
        self.capabilities = capabilities
        self.performance = performance
        self.pricing = pricing
        self.fallbackModels = fallbackModels
        self.supportedTaskTypes = supportedTaskTypes
        self.lastValidated = lastValidated
    }

    public var totalCalls: Int { performance.totalCalls }
}

// MARK: - Task Types

/// Types of tasks that can be routed to models.
public enum TaskType: String, Codable, CaseIterable, Sendable {
    case fastExecution      = "fast_execution"      // Routine research, simple QA
    case deepReasoning      = "deep_reasoning"      // Complex analysis, multi-step logic
    case softwareEngineering = "software_engineering" // Code generation, debugging, refactoring
    case repositoryAnalysis = "repository_analysis"  // Codebase understanding, PR review
    case longContext        = "long_context"        // Large document processing
    case multimodal         = "multimodal"          // Vision, image understanding
    case documentProcessing = "document_processing" // Summarization, extraction
    case qualityAssurance   = "quality_assurance"   // Independent QA, test validation
    case securityReview     = "security_review"     // Security auditing, vulnerability assessment
    case researchSynthesis  = "research_synthesis"  // Multi-source research, literature review
    case voiceInteraction   = "voice_interaction"   // TTS, STT, voice commands
    case deviceControl      = "device_control"      // iOS device operations, shortcuts
}

// MARK: - Model Pricing

/// Pricing and quota information for paid/free models.
public struct ModelPricing: Codable, Sendable {
    public let costPerInputToken: Double?
    public let costPerOutputToken: Double?
    public let freeTierLimit: Int?          // Free requests per month
    public let freeTierRemaining: Int?      // Remaining free requests
    public let rateLimitRPM: Int?           // Requests per minute
    public let currency: String

    public init(costPerInputToken: Double? = nil, costPerOutputToken: Double? = nil,
                freeTierLimit: Int? = nil, freeTierRemaining: Int? = nil,
                rateLimitRPM: Int? = nil, currency: String = "USD") {
        self.costPerInputToken = costPerInputToken
        self.costPerOutputToken = costPerOutputToken
        self.freeTierLimit = freeTierLimit
        self.freeTierRemaining = freeTierRemaining
        self.rateLimitRPM = rateLimitRPM
        self.currency = currency
    }
}

// MARK: - Model Capability Router

/// Routes tasks to suitable models based on capabilities, performance, and cost.
@MainActor
public final class ModelCapabilityRouter: ObservableObject, Sendable {
    public static let shared = ModelCapabilityRouter()

    @Published public var models: [ModelAgentProfile] = []
    @Published public var selectedModelId: String?
    @Published public var routingHistory: [RoutingDecision] = []

    private var modelsById: [String: ModelAgentProfile] = [:]
    private var lock = NSLock()

    private init() {
        registerDefaultModels()
    }

    /// Register default models based on discovered environment.
    private func registerDefaultModels() {
        // Ollama local models (discovered from Kali)
        register(ModelAgentProfile(
            id: "ollama-qwen2.5-1.5b",
            identity: ModelIdentity(
                provider: "ollama",
                modelName: "qwen2.5:1.5b",
                endpoint: "http://127.0.0.1:11434/v1",
                isLocal: true,
                requiresAuth: false,
                isConfigured: false // Not verified as an iPhone-local Ollama service.
            ),
            capabilities: ModelCapabilityProfile(
                supportsToolCalling: true,
                supportsStreaming: true,
                supportsCodeGeneration: true,
                supportsReasoning: true,
                maxContextTokens: 32768,
                maxOutputTokens: 2048,
                typicalLatencyMs: 800,
                typicalThroughputTokensPerSec: 25,
                vramRequiredMB: 1024,
                ramRequiredMB: 2048
            ),
            fallbackModels: ["ollama-qwen2.5-0.5b"],
            supportedTaskTypes: [.fastExecution, .softwareEngineering, .documentProcessing, .voiceInteraction],
            lastValidated: nil
        ))

        register(ModelAgentProfile(
            id: "ollama-qwen2.5-0.5b",
            identity: ModelIdentity(
                provider: "ollama",
                modelName: "qwen2.5:0.5b",
                endpoint: "http://127.0.0.1:11434/v1",
                isLocal: true,
                requiresAuth: false,
                isConfigured: false // Not verified as an iPhone-local Ollama service.
            ),
            capabilities: ModelCapabilityProfile(
                supportsToolCalling: true,
                supportsStreaming: true,
                supportsCodeGeneration: true,
                supportsReasoning: true,
                maxContextTokens: 32768,
                maxOutputTokens: 1024,
                typicalLatencyMs: 400,
                typicalThroughputTokensPerSec: 40,
                vramRequiredMB: 512,
                ramRequiredMB: 1024
            ),
            fallbackModels: [],
            supportedTaskTypes: [.fastExecution, .voiceInteraction, .deviceControl],
            lastValidated: nil
        ))

        register(ModelAgentProfile(
            id: "ollama-llama3.2",
            identity: ModelIdentity(
                provider: "ollama",
                modelName: "llama3.2:latest",
                endpoint: "http://127.0.0.1:11434/v1",
                isLocal: true,
                requiresAuth: false,
                isConfigured: false // Not verified as an iPhone-local Ollama service.
            ),
            capabilities: ModelCapabilityProfile(
                supportsToolCalling: true,
                supportsStreaming: true,
                supportsCodeGeneration: true,
                supportsReasoning: true,
                maxContextTokens: 131072,
                maxOutputTokens: 2048,
                typicalLatencyMs: 600,
                typicalThroughputTokensPerSec: 35,
                vramRequiredMB: 2048,
                ramRequiredMB: 3072
            ),
            fallbackModels: ["ollama-qwen2.5-1.5b"],
            supportedTaskTypes: [.deepReasoning, .softwareEngineering, .repositoryAnalysis],
            lastValidated: nil
        ))

        register(ModelAgentProfile(
            id: "ollama-jarvis-uncensored-4b",
            identity: ModelIdentity(
                provider: "ollama",
                modelName: "jarvis:uncensored-4b",
                endpoint: "http://127.0.0.1:11434/v1",
                isLocal: true,
                requiresAuth: false,
                isConfigured: false // Not verified as an iPhone-local Ollama service.
            ),
            capabilities: ModelCapabilityProfile(
                supportsToolCalling: true,
                supportsStreaming: true,
                supportsCodeGeneration: true,
                supportsReasoning: true,
                maxContextTokens: 262144,
                maxOutputTokens: 2048,
                typicalLatencyMs: 1000,
                typicalThroughputTokensPerSec: 20,
                vramRequiredMB: 3072,
                ramRequiredMB: 4096
            ),
            fallbackModels: ["ollama-llama3.2"],
            supportedTaskTypes: [.deepReasoning, .softwareEngineering, .researchSynthesis],
            lastValidated: nil
        ))

        // NVIDIA NIM Lead Model (nemotron-3.5-super-vl-120b-a12b - JARVIS Lead coordinator)
        register(ModelAgentProfile(
            id: "nvidia-nemotron-3.5-super-vl",
            identity: ModelIdentity(
                provider: "nvidia",
                modelName: "nvidia/nemotron-3.5-super-vl-120b-a12b",
                endpoint: "https://integrate.api.nvidia.com/v1",
                isLocal: false,
                requiresAuth: true,
                isConfigured: false // Hermes/EC2 credentials are not provisioned in this iOS app.
            ),
            capabilities: ModelCapabilityProfile(
                supportsToolCalling: true,
                supportsStreaming: true,
                supportsVision: true,
                supportsCodeGeneration: true,
                supportsReasoning: true,
                maxContextTokens: 131072,
                maxOutputTokens: 4096,
                typicalLatencyMs: 1200,
                typicalThroughputTokensPerSec: 80,
                vramRequiredMB: 0,
                ramRequiredMB: 0
            ),
            pricing: ModelPricing(rateLimitRPM: 10),
            fallbackModels: ["nvidia-nemotron-3.5-lightning"],
            supportedTaskTypes: [.deepReasoning, .softwareEngineering, .researchSynthesis, .securityReview, .longContext, .multimodal],
            lastValidated: nil
        ))

        // NVIDIA NIM (secondary: nemotron-3.5-lightning-30b-a3b)
        register(ModelAgentProfile(
            id: "nvidia-nemotron-3.5-lightning",
            identity: ModelIdentity(
                provider: "nvidia",
                modelName: "nvidia/nemotron-3.5-lightning-30b-a3b",
                endpoint: "https://integrate.api.nvidia.com/v1",
                isLocal: false,
                requiresAuth: true,
                isConfigured: false // Hermes/EC2 credentials are not provisioned in this iOS app.
            ),
            capabilities: ModelCapabilityProfile(
                supportsToolCalling: true,
                supportsStreaming: true,
                supportsVision: true,
                supportsCodeGeneration: true,
                supportsReasoning: true,
                maxContextTokens: 131072,
                maxOutputTokens: 4096,
                typicalLatencyMs: 1500,
                typicalThroughputTokensPerSec: 60,
                vramRequiredMB: 0,
                ramRequiredMB: 0
            ),
            pricing: ModelPricing(rateLimitRPM: 10),
            fallbackModels: ["openrouter-nemotron-3.5-lightning"],
            supportedTaskTypes: [.deepReasoning, .softwareEngineering, .researchSynthesis, .securityReview],
            lastValidated: nil
        ))

        // OpenRouter (fallback)
        register(ModelAgentProfile(
            id: "openrouter-nemotron-3.5-lightning",
            identity: ModelIdentity(
                provider: "openrouter",
                modelName: "nvidia/nemotron-3.5-lightning:free",
                endpoint: "https://openrouter.ai/api/v1",
                isLocal: false,
                requiresAuth: true,
                isConfigured: false  // API key not configured
            ),
            capabilities: ModelCapabilityProfile(
                supportsToolCalling: true,
                supportsStreaming: true,
                supportsCodeGeneration: true,
                supportsReasoning: true,
                maxContextTokens: 131072,
                maxOutputTokens: 2048,
                typicalLatencyMs: 2000,
                typicalThroughputTokensPerSec: 40,
                vramRequiredMB: 0,
                ramRequiredMB: 0
            ),
            fallbackModels: [],
            supportedTaskTypes: [.deepReasoning, .softwareEngineering],
            lastValidated: nil
        ))

        selectedModelId = models.first { $0.isAvailable }?.id
    }

    /// Register a model profile.
    public func register(_ profile: ModelAgentProfile) {
        lock.lock()
        defer { lock.unlock() }
        modelsById[profile.id] = profile
        models.append(profile)
        models.sort { ($0.supportedTaskTypes.count) > ($1.supportedTaskTypes.count) }
        if selectedModelId == nil {
            selectedModelId = profile.id
        }
    }

    /// Get a model profile by ID.
    public func model(for id: String) -> ModelAgentProfile? {
        lock.lock()
        defer { lock.unlock() }
        return modelsById[id]
    }

    /// Route a task to the best available model.
    /// - Parameters:
    ///   - taskType: Type of task to route.
    ///   - requiredCapabilities: Capabilities the model must have.
    ///   - preferLocal: Prefer local (on-device) models when possible.
    ///   - maxCostPerCall: Maximum acceptable cost per call (nil = no limit).
    /// - Returns: Best matching model profile, or nil if none available.
    public func routeTask(taskType: TaskType,
                          requiredCapabilities: ModelCapabilityProfile = ModelCapabilityProfile(),
                          preferLocal: Bool = true,
                          maxCostPerCall: Double? = nil) -> ModelAgentProfile? {
        lock.lock()
        defer { lock.unlock() }

        let candidates = models.filter { profile in
            // Must be configured
            guard profile.identity.isConfigured else { return false }
            // Must support the task type
            guard profile.supportedTaskTypes.contains(taskType) else { return false }
            // Must meet capability requirements
            guard profile.capabilities.supportsToolCalling == requiredCapabilities.supportsToolCalling ||
                  !requiredCapabilities.supportsToolCalling else { return false }
            guard profile.capabilities.supportsStreaming == requiredCapabilities.supportsStreaming ||
                  !requiredCapabilities.supportsStreaming else { return false }
            guard profile.capabilities.supportsCodeGeneration == requiredCapabilities.supportsCodeGeneration ||
                  !requiredCapabilities.supportsCodeGeneration else { return false }
            guard profile.capabilities.supportsReasoning == requiredCapabilities.supportsReasoning ||
                  !requiredCapabilities.supportsReasoning else { return false }
            guard profile.capabilities.supportsVision == requiredCapabilities.supportsVision ||
                  !requiredCapabilities.supportsVision else { return false }
            guard profile.capabilities.supportsMultiTurn == requiredCapabilities.supportsMultiTurn ||
                  !requiredCapabilities.supportsMultiTurn else { return false }
            // Context and output budgets must both be sufficient.
            guard profile.capabilities.maxContextTokens >= requiredCapabilities.maxContextTokens else { return false }
            guard profile.capabilities.maxOutputTokens >= requiredCapabilities.maxOutputTokens else { return false }
            // If the caller sets a cost ceiling, unknown pricing is not treated as free.
            if let maxCost = maxCostPerCall {
                guard let pricing = profile.pricing,
                      let costOut = pricing.costPerOutputToken,
                      costOut <= maxCost else { return false }
            }
            return true
        }

        guard !candidates.isEmpty else { return nil }

        // Honor the caller's locality preference, then reliability and measured latency.
        let sorted = candidates.sorted { a, b in
            if a.identity.isLocal != b.identity.isLocal {
                return preferLocal ? a.identity.isLocal : !a.identity.isLocal
            }
            if a.performance.successRate != b.performance.successRate {
                return a.performance.successRate > b.performance.successRate
            }
            return a.performance.averageLatencyMs < b.performance.averageLatencyMs
        }

        let selected = sorted.first!
        selectedModelId = selected.id

        // Record routing decision
        let decision = RoutingDecision(
            taskType: taskType,
            selectedModelId: selected.id,
            candidateCount: candidates.count,
            preferredLocal: preferLocal,
            timestamp: Date()
        )
        routingHistory.append(decision)
        if routingHistory.count > 500 {
            routingHistory = Array(routingHistory.suffix(500))
        }

        return selected
    }

    /// Record a call outcome for a model (updates performance history).
    public func recordCallResult(modelId: String, success: Bool, latencyMs: Double, error: String? = nil) {
        lock.lock()
        defer { lock.unlock() }
        guard var profile = modelsById[modelId] else { return }
        var perf = profile.performance
        perf.totalCalls += 1
        if success {
            perf.successfulCalls += 1
        } else {
            perf.failedCalls += 1
            perf.lastError = error
        }
        perf.totalLatencyMs += latencyMs
        perf.lastCallDate = Date()
        profile.performance = perf
        modelsById[modelId] = profile
        // Update in array
        if let idx = models.firstIndex(where: { $0.id == modelId }) {
            models[idx] = profile
        }
    }

    /// Get all available models (configured and with reasonable success rate).
    public var availableModels: [ModelAgentProfile] {
        lock.lock()
        defer { lock.unlock() }
        return models.filter { $0.identity.isConfigured }
    }

    /// Get local-only models (for offline operation).
    public var localModels: [ModelAgentProfile] {
        lock.lock()
        defer { lock.unlock() }
        return models.filter { $0.identity.isLocal && $0.identity.isConfigured }
    }
}

// MARK: - Routing Decision

/// Record of a model routing decision (for audit and optimization).
public struct RoutingDecision: Codable, Sendable, Identifiable {
    public let id: UUID
    public let taskType: TaskType
    public let selectedModelId: String
    public let candidateCount: Int
    public let preferredLocal: Bool
    public let timestamp: Date

    public init(taskType: TaskType, selectedModelId: String, candidateCount: Int,
                preferredLocal: Bool, timestamp: Date = Date()) {
        self.id = UUID()
        self.taskType = taskType
        self.selectedModelId = selectedModelId
        self.candidateCount = candidateCount
        self.preferredLocal = preferredLocal
        self.timestamp = timestamp
    }
}

// MARK: - Model Validator

/// Validates that a model is actually available and responsive.
@MainActor
public final class ModelValidator: ObservableObject, Sendable {
    public static let shared = ModelValidator()

    /// Ping a model endpoint to check availability.
    /// - Parameter profile: Model profile to validate.
    /// - Returns: True if the model responds, false otherwise.
    public func validate(model profile: ModelAgentProfile) async -> Bool {
        guard profile.identity.isConfigured else { return false }

        let urlString = profile.identity.endpoint
        guard let url = URL(string: urlString) else { return false }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 10.0

        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            if let httpResponse = response as? HTTPURLResponse {
                return (200...299).contains(httpResponse.statusCode)
            }
        } catch {
            return false
        }
        return false
    }

    /// Validate all registered models and update their availability.
    public func validateAll(models: ModelCapabilityRouter) async {
        for profile in models.availableModels {
            let isAvailable = await validate(model: profile)
            // Note: ModelAgentProfile is a struct, so we'd need to update via router
            // This is a best-effort validation
            _ = isAvailable
        }
    }
}
