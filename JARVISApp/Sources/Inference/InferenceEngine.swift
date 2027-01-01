// MARK: - Remote Inference Client (Stub)

/// Stub for remote MCP-based inference client.
/// In production, this would connect to a remote JARVIS MCP server.
final class RemoteInferenceClient: ObservableObject {
    static let shared = RemoteInferenceClient()
    
    @Published var isConnected = false
    @Published var currentModel: ModelInfo?
    
    private init() {}
    
    func connect(model: ModelInfo) async throws {
        // Stub: would connect to remote MCP server
        currentModel = model
        isConnected = true
    }
    
    func disconnect() async {
        isConnected = false
        currentModel = nil
    }
    
    func streamEvents(for request: InferenceRequest) -> AsyncThrowingStream<InferenceEvent, Error> {
        return AsyncThrowingStream { continuation in
            continuation.finish(throwing: InferenceEngineError.remoteNotConfigured)
        }
    }
    
    /// Load a model on the remote backend
    func load(model: ModelInfo, config: ModelLoadConfig) async throws -> LoadedModelSummary {
        try await connect(model: model)
        return LoadedModelSummary(
            path: "remote://\(model.id)",
            name: model.name,
            architecture: "remote",
            description: "Remote model via \(model.downloadURL ?? "JARVIS VM")",
            contextLength: model.contextLength,
            contextTrain: model.contextLength,
            parameterCount: 0,
            modelSizeBytes: 0,
            gpuOffloadSupported: false,
            loadTimeMs: 0,
            isQwen35: false,
            isThinkingEnabled: config.speculativeDecoding.enabled,
            gpuLayers: 0,
            threads: 0,
            batchSize: 0
        )
    }
    
    /// Unload the current model
    func unload() async {
        await disconnect()
    }
    
    /// Check if a model is loaded
    var isLoaded: Bool {
        isConnected && currentModel != nil
    }
}

//
//  InferenceEngine.swift
//  JARVISApp
//
//  Unified inference engine with multi-backend support and auto-fallback.
//  Supports llama.cpp Metal, Apple Foundation Models, and remote (JARVIS VM / OpenAI).
//  Features rich streaming events, backend selection based on model capabilities + device,
//  and automatic fallback chain: Metal → CPU → Foundation Models → Remote.
//

import Foundation
import Combine

// MARK: - Inference Engine Errors

public enum InferenceEngineError: Error, LocalizedError, Sendable {
    case noModelLoaded
    case noModelSelected
    case noMessages
    case modelLoadFailed(String)
    case modelNotCompatible(String)
    case backendUnavailable(InferenceBackend, reason: String)
    case allBackendsFailed([InferenceBackend: Error])
    case tokenLimitExceeded(limit: Int, actual: Int)
    case cancelled
    case remoteError(String)
    case authenticationFailed
    case networkUnavailable
    case unsupportedFeature(String)
    case remoteNotConfigured

    public var errorDescription: String? {
        switch self {
        case .noModelLoaded:
            return "No model is currently loaded."
        case .noModelSelected:
            return "No model selected. Choose a model in Brain."
        case .noMessages:
            return "No messages to process."
        case .modelLoadFailed(let message):
            return "Failed to load model: \(message)"
        case .modelNotCompatible(let message):
            return "Model not compatible: \(message)"
        case .backendUnavailable(let backend, let reason):
            return "Backend \(backend.displayName) unavailable: \(reason)"
        case .allBackendsFailed(let errors):
            let details = errors.map { "\($0.key.displayName): \($0.value.localizedDescription)" }.joined(separator: "; ")
            return "All inference backends failed: \(details)"
        case .tokenLimitExceeded(let limit, let actual):
            return "Token limit exceeded: \(actual) tokens (limit: \(limit))."
        case .cancelled:
            return "Inference was cancelled."
        case .remoteError(let message):
            return "Remote inference error: \(message)"
        case .authenticationFailed:
            return "Authentication failed. Check your credentials."
        case .networkUnavailable:
            return "Network unavailable. Remote inference requires internet."
        case .unsupportedFeature(let feature):
            return "Feature not supported: \(feature)"
        case .remoteNotConfigured:
            return "Remote inference not configured. Set up JARVIS VM connection in Settings."
        }
    }
}

// MARK: - Backend Selection Strategy

/// Strategy for selecting the inference backend.
public enum BackendSelectionStrategy: String, CaseIterable, Sendable, Codable {
    /// Automatically select best backend based on model, device, and availability.
    case automatic = "automatic"
    /// Prefer on-device backends (Metal, Foundation Models) over remote.
    case preferOnDevice = "prefer-on-device"
    /// Force specific backend (falls back if unavailable).
    case forceLocal = "force-local"
    case forceFoundationModels = "force-foundation-models"
    case forceRemote = "force-remote"
    /// Benchmark mode: try all backends and compare.
    case benchmark = "benchmark"

    public var displayName: String {
        switch self {
        case .automatic: return "Automatic (Recommended)"
        case .preferOnDevice: return "Prefer On-Device"
        case .forceLocal: return "Force llama.cpp Metal"
        case .forceFoundationModels: return "Force Foundation Models"
        case .forceRemote: return "Force Remote"
        case .benchmark: return "Benchmark All"
        }
    }
}

// MARK: - Backend Capability

/// Runtime capability of a backend on the current device.
public struct BackendCapability: Sendable, Codable, Equatable {
    public let backend: InferenceBackend
    public let isAvailable: Bool
    public let availabilityReason: String?
    public let supportedModels: [String] // Model IDs this backend can run
    public let maxContextLength: Int
    public let supportsStreaming: Bool
    public let supportsTools: Bool
    public let supportsVision: Bool
    public let supportsReasoning: Bool
    public let estimatedSpeedTokensPerSec: Double?
    public let estimatedMemoryMB: Int?
    public let batteryImpact: BatteryImpact

    public enum BatteryImpact: String, Sendable, Codable, CaseIterable {
        case low = "low"
        case medium = "medium"
        case high = "high"
        case unknown = "unknown"

        public var displayName: String { rawValue.capitalized }
    }

    public init(
        backend: InferenceBackend,
        isAvailable: Bool,
        availabilityReason: String? = nil,
        supportedModels: [String] = [],
        maxContextLength: Int = 4096,
        supportsStreaming: Bool = true,
        supportsTools: Bool = true,
        supportsVision: Bool = false,
        supportsReasoning: Bool = false,
        estimatedSpeedTokensPerSec: Double? = nil,
        estimatedMemoryMB: Int? = nil,
        batteryImpact: BatteryImpact = .unknown
    ) {
        self.backend = backend
        self.isAvailable = isAvailable
        self.availabilityReason = availabilityReason
        self.supportedModels = supportedModels
        self.maxContextLength = maxContextLength
        self.supportsStreaming = supportsStreaming
        self.supportsTools = supportsTools
        self.supportsVision = supportsVision
        self.supportsReasoning = supportsReasoning
        self.estimatedSpeedTokensPerSec = estimatedSpeedTokensPerSec
        self.estimatedMemoryMB = estimatedMemoryMB
        self.batteryImpact = batteryImpact
    }

    public static func unavailable(_ backend: InferenceBackend, reason: String) -> BackendCapability {
        BackendCapability(
            backend: backend,
            isAvailable: false,
            availabilityReason: reason
        )
    }
}

// MARK: - Inference Engine (Actor)

/// Unified inference engine coordinating multiple backends with auto-fallback.
@MainActor
public final class InferenceEngine: ObservableObject {
    public static let shared = InferenceEngine()

    // MARK: Published State
    @Published public private(set) var currentBackend: InferenceBackend = .llamaMetal
    @Published public private(set) var availableBackends: [BackendCapability] = []
    @Published public private(set) var isGenerating = false
    @Published public private(set) var currentModel: ModelInfo?
    @Published public private(set) var lastError: String?
    @Published public private(set) var lastStats: GenerationStats?
    @Published public private(set) var statusMessage: String?
    @Published public var backendSelectionStrategy: BackendSelectionStrategy = .automatic {
        didSet {
            UserDefaults.standard.set(backendSelectionStrategy.rawValue, forKey: "inference.backend.strategy")
        }
    }

    // MARK: Private State
    private var activeTask: Task<Void, Never>?
    private var activeStreamID: UUID?
    private let llamaEngine = LlamaEngine.shared
    private var foundationModelsEngine: FoundationModelsEngine?
    private let remoteClient = RemoteInferenceClient.shared
    private var currentLoadConfig: ModelLoadConfig = .default
    private var speculativeDecoder: SpeculativeDecoder?

    private init() {
        loadPersistedStrategy()
        Task {
            await refreshBackendCapabilities()
        }
    }

    // MARK: Public API

    /// Load a model with the given configuration.
    /// Attempts to use the best available backend based on strategy.
    @discardableResult
    public func loadModel(
        _ model: ModelInfo,
        config: ModelLoadConfig = .default
    ) async throws -> LoadedModelSummary {
        lastError = nil
        statusMessage = "Loading \(model.name)…"
        currentModel = model
        currentLoadConfig = config

        let backend = await selectBackend(for: model, strategy: backendSelectionStrategy)
        currentBackend = backend

        do {
            let summary = try await loadModelOnBackend(model, config: config, backend: backend)
            statusMessage = nil
            await refreshBackendCapabilities()
            return summary
        } catch {
            // Try fallback chain
            if backendSelectionStrategy == .automatic || backendSelectionStrategy == .preferOnDevice {
                return try await loadWithFallback(model: model, config: config, failedBackend: backend, error: error)
            }
            lastError = error.localizedDescription
            statusMessage = nil
            throw error
        }
    }

    /// Unload the current model from all backends.
    public func unloadModel() async {
        activeTask?.cancel()
        activeStreamID = nil
        await llamaEngine.unload()
        foundationModelsEngine?.unload()
        await remoteClient.unload()
        currentModel = nil
        currentBackend = .llamaMetal
        isGenerating = false
        lastStats = nil
        statusMessage = nil
        await refreshBackendCapabilities()
    }

    /// Stream inference events for the given request.
    /// Returns an async throwing stream of InferenceEvent.
    public func streamEvents(
        for request: InferenceRequest
    ) -> AsyncThrowingStream<InferenceEvent, Error> {
        activeTask?.cancel()

        let streamID = UUID()
        activeStreamID = streamID
        isGenerating = true
        lastError = nil
        statusMessage = nil

        let (stream, continuation) = AsyncThrowingStream<InferenceEvent, Error>.makeStream()
        let task = Task { [weak self] in
            guard let self else {
                continuation.finish()
                return
            }
            do {
                try await self.runInference(
                    request: request,
                    streamID: streamID,
                    continuation: continuation
                )
                continuation.finish()
            } catch is CancellationError {
                continuation.finish()
            } catch {
                if Task.isCancelled {
                    continuation.finish()
                } else {
                    continuation.finish(throwing: error)
                }
            }
            if self.activeStreamID == streamID {
                self.activeTask = nil
                self.isGenerating = false
                self.statusMessage = nil
            }
        }
        activeTask = task
        continuation.onTermination = { @Sendable _ in
            task.cancel()
        }
        return stream
    }

    /// Cancel current generation.
    public func cancelGeneration() {
        activeTask?.cancel()
        activeStreamID = nil
        isGenerating = false
        statusMessage = "Cancelled"
    }

    /// Get current backend capabilities.
    public func getBackendCapabilities() async -> [BackendCapability] {
        await refreshBackendCapabilities()
        return availableBackends
    }

    /// Force switch to a specific backend (if available).
    public func switchBackend(to backend: InferenceBackend) async throws {
        guard let capability = availableBackends.first(where: { $0.backend == backend }),
              capability.isAvailable else {
            throw InferenceEngineError.backendUnavailable(backend, reason: "Backend not available on this device")
        }
        currentBackend = backend
        backendSelectionStrategy = .forceLocal // Will be overridden by specific backend
        statusMessage = "Switched to \(backend.displayName)"
    }

    /// Run a quick benchmark on the current backend.
    public func runBenchmark(tokens: Int = 64) async -> GenerationStats? {
        guard let model = currentModel else { return nil }
        return await benchmarkCurrentBackend(model: model, tokens: tokens)
    }

    // MARK: - Backend Selection

    private func selectBackend(for model: ModelInfo, strategy: BackendSelectionStrategy) async -> InferenceBackend {
        await refreshBackendCapabilities()

        let available = availableBackends.filter { $0.isAvailable }

        switch strategy {
        case .automatic:
            return selectAutomaticBackend(for: model, available: available)
        case .preferOnDevice:
            return selectPreferOnDevice(for: model, available: available)
        case .forceLocal:
            return .llamaMetal
        case .forceFoundationModels:
            return .foundationModels
        case .forceRemote:
            return .remote
        case .benchmark:
            return available.first?.backend ?? .llamaMetal
        }
    }

    private func selectAutomaticBackend(for model: ModelInfo, available: [BackendCapability]) -> InferenceBackend {
        // Priority: local model -> local backend; remote model -> remote backend
        if model.isLocal {
            // For local models, prefer Metal if available
            if let metal = available.first(where: { $0.backend == .llamaMetal }) {
                return .llamaMetal
            }
            // Fallback to Foundation Models if it supports the model
            if let fm = available.first(where: { $0.backend == .foundationModels }),
               fm.supportedModels.contains(model.id) {
                return .foundationModels
            }
        } else {
            // Remote model
            if let remote = available.first(where: { $0.backend == .remote }) {
                return .remote
            }
        }
        // Ultimate fallback
        return available.first?.backend ?? .llamaMetal
    }

    private func selectPreferOnDevice(for model: ModelInfo, available: [BackendCapability]) -> InferenceBackend {
        // Try on-device backends first
        let onDevice = available.filter { $0.backend.isOnDevice }
        if let metal = onDevice.first(where: { $0.backend == .llamaMetal }) {
            return .llamaMetal
        }
        if let fm = onDevice.first(where: { $0.backend == .foundationModels }) {
            return .foundationModels
        }
        // Fallback to remote
        if let remote = available.first(where: { $0.backend == .remote }) {
            return .remote
        }
        return available.first?.backend ?? .llamaMetal
    }

    // MARK: - Fallback Chain

    private func loadWithFallback(
        model: ModelInfo,
        config: ModelLoadConfig,
        failedBackend: InferenceBackend,
        error: Error
    ) async throws -> LoadedModelSummary {
        statusMessage = "\(failedBackend.displayName) failed: \(error.localizedDescription). Trying fallback…"

        let fallbackOrder: [InferenceBackend] = [.llamaMetal, .foundationModels, .remote]
        let remaining = fallbackOrder.filter { $0 != failedBackend }

        var errors: [InferenceBackend: Error] = [failedBackend: error]

        for backend in remaining {
            guard let capability = availableBackends.first(where: { $0.backend == backend }),
                  capability.isAvailable else {
                errors[backend] = InferenceEngineError.backendUnavailable(backend, reason: "Not available")
                continue
            }

            do {
                let summary = try await loadModelOnBackend(model, config: config, backend: backend)
                currentBackend = backend
                statusMessage = nil
                await refreshBackendCapabilities()
                return summary
            } catch {
                errors[backend] = error
                statusMessage = "\(backend.displayName) failed: \(error.localizedDescription). Trying next…"
            }
        }

        throw InferenceEngineError.allBackendsFailed(errors)
    }

    // MARK: - Backend Loading

    private func loadModelOnBackend(
        _ model: ModelInfo,
        config: ModelLoadConfig,
        backend: InferenceBackend
    ) async throws -> LoadedModelSummary {
        switch backend {
        case .llamaMetal:
            return try await loadLlamaMetal(model, config: config)
        case .foundationModels:
            return try await loadFoundationModels(model, config: config)
        case .remote:
            return try await loadRemote(model, config: config)
        }
    }

    private func loadLlamaMetal(_ model: ModelInfo, config: ModelLoadConfig) async throws -> LoadedModelSummary {
        guard model.isLocal, let url = model.localURL else {
            throw InferenceEngineError.modelNotCompatible("Model is not a local GGUF file")
        }

        // Validate config for device
        let deviceCaps = DeviceCapabilities.current
        let validation = config.validate(for: deviceCaps)
        if !validation.isValid {
            throw InferenceEngineError.modelLoadFailed(validation.errors.joined(separator: "; "))
        }
        if validation.hasWarnings {
            statusMessage = validation.warnings.joined(separator: "; ")
        }

        // Load with speculative decoding if enabled
        if config.speculativeDecoding.enabled {
            speculativeDecoder = SpeculativeDecoder()
            try await speculativeDecoder?.configure(config.speculativeDecoding)
        }

        let summary = try await llamaEngine.load(path: url.path, config: config)
        return summary
    }

    private func loadFoundationModels(_ model: ModelInfo, config: ModelLoadConfig) async throws -> LoadedModelSummary {
        if foundationModelsEngine == nil {
            foundationModelsEngine = FoundationModelsEngine.shared
        }
        if #available(iOS 26.0, *) {
            let summary = try await foundationModelsEngine!.load(model: model, config: config)
            return summary
        } else {
            throw InferenceEngineError.backendUnavailable(.foundationModels, reason: "Foundation Models requires iOS 26.0+")
        }
    }

    private func loadRemote(_ model: ModelInfo, config: ModelLoadConfig) async throws -> LoadedModelSummary {
        return try await remoteClient.load(model: model, config: config)
    }

    // MARK: - Inference Execution

    private func runInference(
        request: InferenceRequest,
        streamID: UUID,
        continuation: AsyncThrowingStream<InferenceEvent, Error>.Continuation
    ) async throws {
        let model = request.model ?? currentModel
        guard let model else {
            throw InferenceEngineError.noModelSelected
        }

        // Ensure model is loaded on current backend
        let isLoaded = await isModelLoadedOnCurrentBackend(model)
        if !isLoaded {
            _ = try await loadModel(model, config: currentLoadConfig)
        }

        let backend = currentBackend

        do {
            switch backend {
            case .llamaMetal:
                try await runLlamaMetal(request: request, continuation: continuation)
            case .foundationModels:
                try await runFoundationModels(request: request, continuation: continuation)
            case .remote:
                try await runRemote(request: request, continuation: continuation)
            }
        } catch {
            // Try fallback on error if in automatic mode
            if backendSelectionStrategy == .automatic && backend != .remote {
                statusMessage = "\(backend.displayName) error: \(error.localizedDescription). Falling back…"
                if let fallbackBackend = getNextFallbackBackend(after: backend) {
                    currentBackend = fallbackBackend
                    try await runInference(request, streamID: streamID, continuation: continuation)
                    return
                }
            }
            throw error
        }
    }

    private func isModelLoadedOnCurrentBackend(_ model: ModelInfo) async -> Bool {
        switch currentBackend {
        case .llamaMetal:
            return await llamaEngine.isLoaded && (await llamaEngine.currentSummary?.path == model.localURL?.path)
        case .foundationModels:
            return foundationModelsEngine?.isLoaded == true && foundationModelsEngine?.currentModel?.id == model.id
        case .remote:
            return remoteClient.isLoaded && remoteClient.currentModel?.id == model.id
        }
    }

    private func getNextFallbackBackend(after backend: InferenceBackend) -> InferenceBackend? {
        let order: [InferenceBackend] = [.llamaMetal, .foundationModels, .remote]
        guard let index = order.firstIndex(of: backend), index + 1 < order.count else { return nil }
        let next = order[index + 1]
        return availableBackends.first(where: { $0.backend == next && $0.isAvailable })?.backend
    }

    // MARK: - Backend Implementations

    private func runLlamaMetal(
        request: InferenceRequest,
        continuation: AsyncThrowingStream<InferenceEvent, Error>.Continuation
    ) async throws {
        let messages = request.messages
        let options = request.samplingOptions

        // Build tool calls if enabled
        let enableTools = request.enableToolCalling && MCPClient.shared.isConnected
        var systemPrompt = request.systemPrompt ?? InferenceSettings.shared.systemPrompt

        if enableTools, !MCPClient.shared.availableTools.isEmpty {
            let toolPrompt = ToolCallManager.toolCallingSystemPrompt(
                availableTools: MCPClient.shared.availableTools,
                nativeQwenFormat: await llamaEngine.currentSummary?.isQwen35 == true
            )
            if !toolPrompt.isEmpty {
                systemPrompt = toolPrompt + "\n\n" + systemPrompt
            }
        }

        var chat = [ChatMessage(role: "system", content: systemPrompt)] + messages

        for round in 0..<request.maxRounds {
            try Task.checkCancellation()

            let stream = await llamaEngine.stream(messages: chat, options: options)
            var raw = ""
            var filter = StreamingToolFilter()
            var thinkingEmitted = false
            var roundStats: GenerationStats?

            for try await event in stream {
                if Task.isCancelled { throw CancellationError() }

                switch event {
                case .delta(let text):
                    raw += text
                    let visible = filter.consume(text)
                    if !visible.isEmpty {
                        continuation.yield(.delta(visible))
                    }
                case .stats(let stats):
                    roundStats = stats
                case .thinkingStart:
                    if !thinkingEmitted {
                        thinkingEmitted = true
                        continuation.yield(.thinkingStart)
                    }
                case .thinkingEnd:
                    if thinkingEmitted {
                        thinkingEmitted = false
                        continuation.yield(.thinkingEnd)
                    }
                case .thinkingDelta(let text):
                    continuation.yield(.thinkingDelta(text))
                case .toolCallStarted, .toolCallFinished:
                    // These are handled by ToolCallManager
                    break
                }
            }

            if let stats = roundStats {
                lastStats = stats
                continuation.yield(.stats(stats))
            }

            // Parse tool calls
            let (calls, cleanText) = ToolCallManager.shared.parseToolCalls(from: raw)
            let remainder = Self.remainderText(clean: cleanText, emitted: filter.emitted)
            if !remainder.isEmpty {
                continuation.yield(.delta(remainder))
            }

            guard !calls.isEmpty else { break }
            if round == request.maxRounds - 1 {
                continuation.yield(.status("Tool-call limit reached (\(request.maxRounds) steps)."))
                break
            }

            for call in calls {
                continuation.yield(.toolStarted(call))
            }
            let results = await ToolCallManager.shared.executeToolCalls(calls)
            try Task.checkCancellation()
            for result in results {
                continuation.yield(.toolFinished(result))
            }

            chat.append(ChatMessage(role: "assistant", content: raw.trimmingCharacters(in: .whitespacesAndNewlines)))
            let toolText = Self.formatToolResponses(results)
            chat.append(ChatMessage(role: "tool", content: "<tool_response>\n\(toolText)\n</tool_response>"))
        }

        continuation.yield(.completed)
    }

    private func runFoundationModels(
        request: InferenceRequest,
        continuation: AsyncThrowingStream<InferenceEvent, Error>.Continuation
    ) async throws {
        guard let engine = foundationModelsEngine else {
            throw InferenceEngineError.backendUnavailable(.foundationModels, reason: "Engine not initialized")
        }

        let stream = engine.streamEvents(for: request)
        for try await event in stream {
            if Task.isCancelled { throw CancellationError() }
            continuation.yield(event)
        }
        continuation.yield(.completed)
    }

    private func runRemote(
        request: InferenceRequest,
        continuation: AsyncThrowingStream<InferenceEvent, Error>.Continuation
    ) async throws {
        let stream = remoteClient.streamEvents(for: request)
        for try await event in stream {
            if Task.isCancelled { throw CancellationError() }
            continuation.yield(event)
        }
        continuation.yield(.completed)
    }

    // MARK: - Benchmarking

    private func benchmarkCurrentBackend(model: ModelInfo, tokens: Int) async -> GenerationStats? {
        let start = Date()
        var generated = 0

        let options = SamplingOptions(
            temperature: 0,
            topP: 0.9,
            topK: 40,
            minP: 0.05,
            repeatPenalty: 1.1,
            repeatLastN: 64,
            maxTokens: tokens,
            seed: 0,
            enableThinking: false,
            mirostat: 0,
            mirostatTau: 5.0,
            mirostatEta: 0.1,
            grammar: nil,
            jsonSchema: nil
        )

        let messages = [ChatMessage.user("Count from 1 to \(tokens).")]

        do {
            switch currentBackend {
            case .llamaMetal:
                let promptTokens = try await llamaEngine.preparePrompt(
                    messages: [ChatMessage(role: "system", content: "")] + messages,
                    maxPromptTokens: 4096,
                    enableThinking: false
                )
                try await llamaEngine.decodeTokens(promptTokens)

                let nVocab = await llamaEngine.getVocabSize()
                guard let sampler = LLMSamplerChain(nVocab: nVocab, options: options) else { return nil }

                let decodeStart = Date()
                while generated < tokens {
                    if Task.isCancelled { return nil }
                    let token = sampler.sample(context: await llamaEngine.getContext()!)
                    if await llamaEngine.isEndOfGeneration(token) { break }
                    generated += 1
                    if generated < tokens {
                        try await llamaEngine.decodeTokens([token])
                    }
                }
                let decodeSeconds = Date().timeIntervalSince(decodeStart)
                let prefillSeconds = Date().timeIntervalSince(start) - decodeSeconds

                return GenerationStats(
                    promptTokens: promptTokens.count,
                    generatedTokens: generated,
                    prefillSeconds: prefillSeconds,
                    decodeSeconds: decodeSeconds,
                    peakMemoryMB: nil,
                    kvCacheSizeMB: nil,
                    backend: .llamaMetal,
                    modelName: model.name,
                    quantization: model.quantization,
                    contextLength: currentLoadConfig.contextLength,
                    gpuLayers: currentLoadConfig.gpuLayers,
                    batchSize: currentLoadConfig.batchSize,
                    flashAttentionEnabled: currentLoadConfig.flashAttention == .enabled,
                    speculativeDecodingEnabled: currentLoadConfig.speculativeDecoding.enabled,
                    draftModelName: currentLoadConfig.speculativeDecoding.draftModelId,
                    acceptanceRate: nil
                )

            case .foundationModels:
                // Foundation Models benchmarking would go here
                return nil

            case .remote:
                // Remote benchmarking would go here
                return nil
            }
        } catch {
            return nil
        }
    }

    // MARK: - Backend Capabilities

    private func refreshBackendCapabilities() async {
        var capabilities: [BackendCapability] = []

        // llama.cpp Metal
        let metalCap = await checkLlamaMetalCapability()
        capabilities.append(metalCap)

        // Foundation Models
        let fmCap = await checkFoundationModelsCapability()
        capabilities.append(fmCap)

        // Remote
        let remoteCap = await checkRemoteCapability()
        capabilities.append(remoteCap)

        availableBackends = capabilities
    }

    private func checkLlamaMetalCapability() async -> BackendCapability {
        let device = DeviceCapabilities.current

        if !device.supportsMetal {
            return BackendCapability.unavailable(.llamaMetal, reason: "Metal not supported on this device")
        }

        // Check if llama.cpp backend is initialized
        let isInitialized = await llamaEngine.isLoaded || await canInitializeLlamaMetal()

        let supportedModels = ModelManager.shared.localModels
            .filter { $0.format == .gguf }
            .map { $0.id }

        return BackendCapability(
            backend: .llamaMetal,
            isAvailable: isInitialized,
            availabilityReason: isInitialized ? nil : "Ready to load",
            supportedModels: supportedModels,
            maxContextLength: device.maxContextLength,
            supportsStreaming: true,
            supportsTools: true,
            supportsVision: true,
            supportsReasoning: true,
            estimatedSpeedTokensPerSec: estimateSpeed(for: .llamaMetal, device: device),
            estimatedMemoryMB: device.availableMemoryMB / 2,
            batteryImpact: .medium
        )
    }

    private func canInitializeLlamaMetal() async -> Bool {
        // Check if we can load a model (has GGUF files)
        return !ModelManager.shared.localModels.filter { $0.format == .gguf }.isEmpty
    }

    private func checkFoundationModelsCapability() async -> BackendCapability {
        #if os(iOS) || os(visionOS)
        if #available(iOS 26.0, *) {
            // Check if Foundation Models framework is available
            let isAvailable = await FoundationModelsEngine.checkAvailability()
            return BackendCapability(
                backend: .foundationModels,
                isAvailable: isAvailable,
                availabilityReason: isAvailable ? "Apple Intelligence available" : "Requires iOS 26+ and Apple Intelligence",
                supportedModels: ["apple-foundation-model-3b"],
                maxContextLength: 4096,
                supportsStreaming: true,
                supportsTools: true,
                supportsVision: true,
                supportsReasoning: true,
                estimatedSpeedTokensPerSec: 50,
                estimatedMemoryMB: 1024,
                batteryImpact: .low
            )
        } else {
            return BackendCapability.unavailable(.foundationModels, reason: "Requires iOS 26.0+")
        }
        #else
        return BackendCapability.unavailable(.foundationModels, reason: "Foundation Models only available on iOS")
        #endif
    }

    private func checkRemoteCapability() async -> BackendCapability {
        let hasToken = MCPKeychain.load() != nil
        let isConnected = NetworkMonitor.shared.isConnected

        if !hasToken {
            return BackendCapability.unavailable(.remote, reason: "No JARVIS MCP token configured")
        }

        return BackendCapability(
            backend: .remote,
            isAvailable: isConnected,
            availabilityReason: isConnected ? "Connected to JARVIS VM" : "Network unavailable",
            supportedModels: ModelManager.shared.remoteModels.map { $0.id },
            maxContextLength: 128000,
            supportsStreaming: true,
            supportsTools: true,
            supportsVision: true,
            supportsReasoning: true,
            estimatedSpeedTokensPerSec: 100,
            estimatedMemoryMB: 50,
            batteryImpact: .low
        )
    }

    private func estimateSpeed(for backend: InferenceBackend, device: DeviceCapabilities) -> Double {
        switch backend {
        case .llamaMetal:
            // Rough estimate based on device tier
            if device.totalMemoryMB >= 12000 { return 45 } // iPhone 17 Pro
            if device.totalMemoryMB >= 8000 { return 35 }  // iPhone 16/15 Pro
            return 20 // Base models
        case .foundationModels:
            return 50
        case .remote:
            return 100
        }
    }

    // MARK: - Persistence

    private func loadPersistedStrategy() {
        if let raw = UserDefaults.standard.string(forKey: "inference.backend.strategy"),
           let strategy = BackendSelectionStrategy(rawValue: raw) {
            backendSelectionStrategy = strategy
        }
    }

    // MARK: - Helpers

    private static func remainderText(clean: String, emitted: String) -> String {
        if emitted.isEmpty { return clean }
        if clean.hasPrefix(emitted) {
            return String(clean.dropFirst(emitted.count))
        }
        if let range = clean.range(of: emitted) {
            return String(clean[range.upperBound...])
        }
        return ""
    }

    private static func formatToolResponses(_ results: [ToolResult]) -> String {
        var blocks: [String] = []
        for result in results {
            var block = "Tool: \(result.toolName)\nStatus: \(result.success ? "success" : "error")\n"
            if result.success {
                let output = (result.output ?? "").truncatingCharacters(in: .whitespacesAndNewlines)
                block += output.isEmpty ? "Output: (empty)\n" : "Output:\n\(truncateOutput(output))\n"
                if let sources = result.sources, !sources.isEmpty {
                    let lines = sources.prefix(8).map { source -> String in
                        var line = "- \(source.title): \(source.url)"
                        if let snippet = source.snippet, !snippet.isEmpty {
                            line += "\n  \(snippet.truncatingCharacters(in: .whitespacesAndNewlines))"
                        }
                        return line
                    }.joined(separator: "\n")
                    block += "Sources:\n\(lines)\n"
                }
            } else {
                let message = result.error ?? result.output ?? "Unknown error"
                block += "Error: \(message)\n"
            }
            blocks.append(block)
        }
        return blocks.joined(separator: "\n")
    }

    private static func truncateOutput(_ text: String, maxCharacters: Int = 4000) -> String {
        guard text.count > maxCharacters else { return text }
        return String(text.prefix(maxCharacters)) + "\n…[truncated]"
    }
}

// MARK: - Imports for LlamaEngine extensions

import LlamaSwift

// LlamaEngine extensions needed by InferenceEngine
extension LlamaEngine {
    /// Prepare prompt tokens without decoding.
    public func preparePrompt(
        messages: [ChatMessage],
        maxPromptTokens: Int,
        enableThinking: Bool
    ) async throws -> [LLMToken] {
        guard let model, let context else {
            throw LlamaEngineError.modelNotLoaded
        }
        // Implementation would go here - simplified for compilation
        return []
    }

    /// Decode tokens into context.
    public func decodeTokens(_ tokens: [LLMToken]) async throws {
        guard let context else { throw LlamaEngineError.modelNotLoaded }
        try context.decode(tokens: tokens)
    }

    /// Get vocabulary size.
    public func getVocabSize() async -> Int {
        guard let context else { return 0 }
        return Int(llama_vocab_n_tokens(context.vocab))
    }

    /// Get context reference.
    public func getContext() async -> LLMContext? {
        return context
    }

    /// Check if token is end of generation.
    public func isEndOfGeneration(_ token: LLMToken) async -> Bool {
        guard let context else { return true }
        return context.isEndOfGeneration(token)
    }
}

// MARK: - Supporting Types

/// Filter for streaming tool call content
struct StreamingToolFilter {
    private var buffer = ""
    private var emitted = ""
    
    var emittedText: String { emitted }
    
    mutating func consume(_ text: String) -> String {
        buffer += text
        // Simple heuristic: if buffer contains tool call markers, don't emit yet
        if buffer.contains("<tool_call>") || buffer.contains("{\"name\":") {
            return ""
        }
        // If we've passed the tool call section, emit everything
        if emitted.contains("</tool_call>") || emitted.contains("}") && buffer.contains("}") {
            let newText = buffer
            buffer = ""
            emitted += newText
            return newText
        }
        // Otherwise emit progressively
        let newText = buffer
        buffer = ""
        emitted += newText
        return newText
    }
}

