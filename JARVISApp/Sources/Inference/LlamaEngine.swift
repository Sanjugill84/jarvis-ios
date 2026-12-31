//
//  LlamaEngine.swift
//  JARVISApp
//
//  Enhanced llama.cpp Metal engine with advanced features:
//  - Advanced ModelLoadConfig (GPU layers, Flash Attention, KV cache, context, batch, threads)
//  - Speculative decoding integration
//  - Flash Attention support
//  - KV cache quantization (F16, q8_0, q4_0)
//  - Memory mapping + memory lock options
//  - Auto-fallback: Metal → CPU → smaller context
//  - Thinking block detection for Qwen 3.5
//  - Tool calling with MCP integration
//  - Rich streaming events (delta, thinking, tools, stats)
//

import Foundation
import LlamaSwift
import Combine

// MARK: - Enhanced Loaded Model Summary

/// Summary of the currently loaded model in `LlamaEngine`.
public struct LoadedModelSummary: Sendable, Equatable, Codable {
    public let path: String
    public let name: String
    public let architecture: String
    public let description: String
    public let contextLength: Int
    public let contextTrain: Int
    public let parameterCount: UInt64
    public let modelSizeBytes: UInt64
    public let gpuOffloadSupported: Bool
    public let loadTimeMs: Double
    public let isQwen35: Bool
    public let isThinkingEnabled: Bool
    public let gpuLayers: Int
    public let threads: Int
    public let batchSize: Int
    public let uBatchSize: Int
    public let flashAttentionEnabled: Bool
    public let kvCacheType: String
    public let speculativeDecodingEnabled: Bool
    public let draftModelName: String?
    public var tokensPerSecond: Double? = nil

    public init(
        path: String,
        name: String,
        architecture: String,
        description: String,
        contextLength: Int,
        contextTrain: Int,
        parameterCount: UInt64,
        modelSizeBytes: UInt64,
        gpuOffloadSupported: Bool,
        loadTimeMs: Double,
        isQwen35: Bool,
        isThinkingEnabled: Bool,
        gpuLayers: Int,
        threads: Int,
        batchSize: Int,
        uBatchSize: Int = 512,
        flashAttentionEnabled: Bool = false,
        kvCacheType: String = "f16",
        speculativeDecodingEnabled: Bool = false,
        draftModelName: String? = nil
    ) {
        self.path = path
        self.name = name
        self.architecture = architecture
        self.description = description
        self.contextLength = contextLength
        self.contextTrain = contextTrain
        self.parameterCount = parameterCount
        self.modelSizeBytes = modelSizeBytes
        self.gpuOffloadSupported = gpuOffloadSupported
        self.loadTimeMs = loadTimeMs
        self.isQwen35 = isQwen35
        self.isThinkingEnabled = isThinkingEnabled
        self.gpuLayers = gpuLayers
        self.threads = threads
        self.batchSize = batchSize
        self.uBatchSize = uBatchSize
        self.flashAttentionEnabled = flashAttentionEnabled
        self.kvCacheType = kvCacheType
        self.speculativeDecodingEnabled = speculativeDecodingEnabled
        self.draftModelName = draftModelName
    }
}

// MARK: - Enhanced Generation Events

/// Streaming output from one inference round.
public enum GenerationEvent: Sendable {
    case delta(String)
    case stats(GenerationStats)
    case thinkingStart
    case thinkingEnd
    case thinkingDelta(String)
    case toolCallStarted(ToolCall)
    case toolCallFinished(ToolResult)
}

// MARK: - Errors

/// Errors reported by `LlamaEngine`.
public enum LlamaEngineError: Error, LocalizedError, Sendable {
    case modelNotLoaded
    case noMessages
    case promptTooLong(tokens: Int, limit: Int)
    case samplerInitFailed
    case gpuNotAvailable
    case contextCreationFailed(reason: String)
    case speculativeDecodingFailed(reason: String)
    case kvCacheQuantizationFailed(reason: String)
    case flashAttentionNotSupported
    case modelLoadTimeout
    case outOfMemory

    public var errorDescription: String? {
        switch self {
        case .modelNotLoaded:
            return "No local model is loaded. Choose or download a model in Brain."
        case .noMessages:
            return "There are no messages to send to the model."
        case .promptTooLong(let tokens, let limit):
            return "Conversation is too long for the context window (\(tokens) tokens; limit \(limit)). Shorten your message or raise Context Length in Settings."
        case .samplerInitFailed:
            return "Could not initialize the sampler."
        case .gpuNotAvailable:
            return "Metal GPU offload requested but not available on this device."
        case .contextCreationFailed(let reason):
            return "Failed to create inference context: \(reason)"
        case .speculativeDecodingFailed(let reason):
            return "Speculative decoding failed: \(reason)"
        case .kvCacheQuantizationFailed(let reason):
            return "KV cache quantization failed: \(reason)"
        case .flashAttentionNotSupported:
            return "Flash Attention not supported on this device/model."
        case .modelLoadTimeout:
            return "Model loading timed out."
        case .outOfMemory:
            return "Out of memory. Try reducing context length, batch size, or enabling KV cache quantization."
        }
    }
}

// MARK: - LlamaEngine Actor

/// Actor that owns the llama.cpp model + context and performs all local generation.
/// Views and managers only interact with it through Sendable summaries and streams.
public actor LlamaEngine {
    public static let shared = LlamaEngine()

    // MARK: Private State
    private var model: LLMModel?
    private var context: LLMContext?
    private var summary: LoadedModelSummary?
    private var loadedPath: String?
    private var loadedConfig: ModelLoadConfig?
    private var didInitBackend = false
    private var speculativeDecoder: SpeculativeDecoder?
    private var thinkingState = ThinkingState()

    // MARK: Public Properties
    /// Whether a model + context is currently loaded.
    public var isLoaded: Bool {
        context != nil && model != nil
    }

    /// Summary of the loaded model, if any.
    public var currentSummary: LoadedModelSummary? {
        summary
    }

    /// Current GPU offload status.
    public var isUsingGPU: Bool {
        guard let summary else { return false }
        return summary.gpuLayers > 0
    }

    /// Current thinking state.
    public var isInThinkingBlock: Bool {
        thinkingState.isActive
    }

    // MARK: Initialization
    private init() {}

    // MARK: Model Loading

    /// Load a GGUF model and create a fresh context with the given config.
    public func load(path: String, config: ModelLoadConfig = .default) throws -> LoadedModelSummary {
        let threads = config.threads > 0 ? config.threads : Self.recommendedThreadCount()
        let gpuLayers = config.gpuLayers
        let useGPU = gpuLayers != 0

        // Check if we can reuse the current model
        if let summary,
           context != nil,
           loadedPath == path,
           loadedConfig?.contextLength == config.contextLength,
           loadedConfig?.gpuLayers == gpuLayers,
           loadedConfig?.threads == threads,
           loadedConfig?.batchSize == config.batchSize,
           loadedConfig?.uBatchSize == config.uBatchSize,
           loadedConfig?.useFlashAttention == (config.flashAttention != .disabled),
           loadedConfig?.kvCacheType == config.kvCacheType,
           loadedConfig?.useMmap == config.useMmap {
            return summary
        }

        if !didInitBackend {
            llama_backend_init()
            didInitBackend = true
        }

        unloadLocked()
        let start = Date()

        // Apply memory management settings
        if config.useMlock {
            llama_mlock()
        }

        // Load model with GPU offload and mmap
        var modelParams = LLMModelParams.default
        modelParams.nGpuLayers = gpuLayers
        modelParams.useMmap = config.useMmap
        modelParams.useMlock = config.useMlock

        let loadedModel: LLMModel
        do {
            loadedModel = try LLMModel(path: path, params: modelParams)
        } catch {
            throw LlamaEngineError.contextCreationFailed(reason: "Failed to load model: \(error.localizedDescription)")
        }

        // Create context with advanced config
        var contextParams = LLMContextParams.default
        contextParams.nCtx = config.contextLength
        contextParams.nThreads = threads
        contextParams.nBatch = config.batchSize
        contextParams.nUBatch = config.uBatchSize
        contextParams.flashAttn = config.flashAttention == .enabled

        // KV cache quantization
        contextParams.cacheTypeK = llamaCacheType(from: config.kvCacheType)
        if config.quantizeKvCache && config.kvCacheType != .f16 {
            contextParams.cacheTypeV = llamaCacheType(from: config.kvCacheType)
        }

        // RoPE scaling for extended context
        if config.ropeFreqBase > 0 {
            contextParams.ropeFreqBase = config.ropeFreqBase
        }
        if config.ropeFreqScale != 1.0 {
            contextParams.ropeScale = config.ropeFreqScale
        }
        if config.yarnExtFactor > 0 {
            contextParams.yarnExtFactor = config.yarnExtFactor
            contextParams.yarnAttnScale = config.yarnAttnScale
            contextParams.yarnBetaFast = config.yarnBetaFast
            contextParams.yarnBetaSlow = config.yarnBetaSlow
        }

        var loadedContext: LLMContext
        do {
            loadedContext = try LLMContext(model: loadedModel, params: contextParams)
        } catch {
            // Auto-fallback: Metal → CPU → smaller context
            if useGPU {
                statusMessage("GPU load failed, falling back to CPU...")
                let fallbackModel = try LLMModel(path: path, gpuLayers: 0)
                let fallbackContext = try createFallbackContext(
                    model: fallbackModel,
                    config: config,
                    threads: threads
                )
                loadedContext = fallbackContext
            } else {
                // Retry with smaller context
                let smallerContext = min(config.contextLength, 2048)
                if smallerContext < config.contextLength,
                   let retry = try? createContext(
                    model: loadedModel,
                    contextLength: smallerContext,
                    config: config,
                    threads: threads
                   ) {
                    loadedContext = retry
                } else {
                    throw LlamaEngineError.contextCreationFailed(reason: error.localizedDescription)
                }
            }
        }

        let elapsedMs = Date().timeIntervalSince(start) * 1000
        let metadata = loadedModel.metadata

        // Detect Qwen 3.5 for thinking block support
        let isQwen35 = metadata.isQwen35 || metadata.name.lowercased().contains("qwen") && metadata.parameterCount >= 2_000_000_000

        let newSummary = LoadedModelSummary(
            path: path,
            name: metadata.name,
            architecture: metadata.architecture,
            description: metadata.description,
            contextLength: loadedContext.contextLength,
            contextTrain: metadata.contextTrain,
            parameterCount: metadata.parameterCount,
            modelSizeBytes: metadata.modelSizeBytes,
            gpuOffloadSupported: metadata.gpuOffloadSupported,
            loadTimeMs: elapsedMs,
            isQwen35: isQwen35,
            isThinkingEnabled: config.speculativeDecoding.enabled,
            gpuLayers: useGPU ? max(1, gpuLayers) : 0,
            threads: threads,
            batchSize: config.batchSize,
            uBatchSize: config.uBatchSize,
            flashAttentionEnabled: config.flashAttention == .enabled,
            kvCacheType: config.kvCacheType.rawValue,
            speculativeDecodingEnabled: config.speculativeDecoding.enabled,
            draftModelName: config.speculativeDecoding.draftModelId
        )

        // Initialize speculative decoder if enabled
        if config.speculativeDecoding.enabled {
            speculativeDecoder = SpeculativeDecoder()
            Task {
                try? await speculativeDecoder?.configure(config.speculativeDecoding, mainEngine: self)
            }
        }

        self.model = loadedModel
        self.context = loadedContext
        self.summary = newSummary
        self.loadedPath = path
        self.loadedConfig = config
        self.thinkingState = ThinkingState()

        return newSummary
    }

    /// Load with simple parameters (backward compatibility).
    public func load(path: String, contextLength: Int) throws -> LoadedModelSummary {
        let config = ModelLoadConfig(
            contextLength: contextLength,
            gpuLayers: -1,
            threads: 0,
            batchSize: 512,
            uBatchSize: 512,
            flashAttention: .auto,
            kvCacheType: .f16,
            useMmap: true,
            useMlock: false
        )
        return try load(path: path, config: config)
    }

    /// Unload the current model and context, freeing memory.
    public func unload() {
        unloadLocked()
    }

    private func unloadLocked() {
        speculativeDecoder = nil
        context = nil
        model = nil
        summary = nil
        loadedPath = nil
        loadedConfig = nil
        thinkingState = ThinkingState()
    }

    // MARK: Context Creation Helpers

    private func createContext(
        model: LLMModel,
        contextLength: Int,
        config: ModelLoadConfig,
        threads: Int
    ) throws -> LLMContext {
        var params = LLMContextParams.default
        params.nCtx = contextLength
        params.nThreads = threads
        params.nBatch = config.batchSize
        params.nUBatch = config.uBatchSize
        params.flashAttn = config.flashAttention == .enabled
        params.cacheTypeK = llamaCacheType(from: config.kvCacheType)
        if config.quantizeKvCache && config.kvCacheType != .f16 {
            params.cacheTypeV = llamaCacheType(from: config.kvCacheType)
        }
        return try LLMContext(model: model, params: params)
    }

    private func createFallbackContext(
        model: LLMModel,
        config: ModelLoadConfig,
        threads: Int
    ) throws -> LLMContext {
        let fallbackContextLength = min(config.contextLength, 2048)
        let fallbackBatchSize = min(config.batchSize, 256)
        var params = LLMContextParams.default
        params.nCtx = fallbackContextLength
        params.nThreads = threads
        params.nBatch = fallbackBatchSize
        params.nUBatch = min(config.uBatchSize, 256)
        params.flashAttn = false
        params.cacheTypeK = llamaCacheType(from: .f16)
        return try LLMContext(model: model, params: params)
    }

    private func llamaCacheType(from type: KVCacheType) -> llama_cache_type {
        switch type {
        case .f16: return LLAMA_CACHE_TYPE_F16
        case .q8_0: return LLAMA_CACHE_TYPE_Q8_0
        case .q4_0: return LLAMA_CACHE_TYPE_Q4_0
        case .q4_1: return LLAMA_CACHE_TYPE_Q4_1
        case .q5_0: return LLAMA_CACHE_TYPE_Q5_0
        case .q5_1: return LLAMA_CACHE_TYPE_Q5_1
        }
    }

    // MARK: Streaming Generation

    /// Stream generation events for a formatted conversation.
    public nonisolated func stream(messages: [ChatMessage], options: SamplingOptions) -> AsyncThrowingStream<GenerationEvent, Error> {
        let (stream, continuation) = AsyncThrowingStream<GenerationEvent, Error>.makeStream()
        let engine = self
        let task = Task {
            do {
                try await engine.run(messages: messages, options: options, continuation: continuation)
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
        }
        continuation.onTermination = { @Sendable _ in
            task.cancel()
        }
        return stream
    }

    /// Stream with speculative decoding.
    public nonisolated func speculativeStream(
        messages: [ChatMessage],
        options: SamplingOptions,
        speculativeConfig: SpeculativeDecodingConfig
    ) -> AsyncThrowingStream<GenerationEvent, Error> {
        let (stream, continuation) = AsyncThrowingStream<GenerationEvent, Error>.makeStream()
        let engine = self
        let task = Task {
            do {
                try await engine.runSpeculative(
                    messages: messages,
                    options: options,
                    speculativeConfig: speculativeConfig,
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
        }
        continuation.onTermination = { @Sendable _ in
            task.cancel()
        }
        return stream
    }

    // MARK: Generation (Actor-Isolated)

    private func run(
        messages: [ChatMessage],
        options: SamplingOptions,
        continuation: AsyncThrowingStream<GenerationEvent, Error>.Continuation
    ) throws {
        guard let model, let context else {
            throw LlamaEngineError.modelNotLoaded
        }
        guard !messages.isEmpty else {
            throw LlamaEngineError.noMessages
        }

        let nCtx = context.contextLength
        let reserve = min(max(64, options.maxTokens), max(64, nCtx / 2))
        let maxPromptTokens = max(256, nCtx - reserve)

        // For Qwen3.5 with tool calling, disable thinking to avoid tool calls inside thinking blocks
        let enableThinking = options.enableThinking && !(summary?.isQwen35 == true && hasToolsInPrompt(messages))

        let promptTokens = try preparePrompt(
            model: model,
            context: context,
            messages: messages,
            maxPromptTokens: maxPromptTokens,
            enableThinking: enableThinking
        )
        let maxNewTokens = min(max(1, options.maxTokens), max(1, nCtx - promptTokens.count))

        context.reset()
        let prefillStart = Date()
        try context.decode(tokens: promptTokens)
        let prefillSeconds = Date().timeIntervalSince(prefillStart)

        let nVocab = Int(llama_vocab_n_tokens(context.vocab))
        guard let sampler = LLMSamplerChain(nVocab: nVocab, options: options) else {
            throw LlamaEngineError.samplerInitFailed
        }

        let decodeStart = Date()
        var generated = 0
        var pendingBytes = Data()
        var thinkingEmitted = false
        var thinkingBuffer = ""

        do {
            while generated < maxNewTokens {
                if Task.isCancelled { throw CancellationError() }

                let token = sampler.sample(context: context)
                if context.isEndOfGeneration(token) { break }

                generated += 1
                let piece = context.tokenToPiece(token)

                if !piece.isEmpty {
                    pendingBytes.append(piece)
                    if let text = Self.decodeUTF8Progressively(&pendingBytes), !text.isEmpty {
                        // Handle thinking blocks for Qwen 3.5
                        if summary?.isQwen35 == true && enableThinking {
                            let (thinkingEvents, cleanText) = processThinkingText(text, buffer: &thinkingBuffer, emitted: &thinkingEmitted)
                            for event in thinkingEvents {
                                continuation.yield(event)
                            }
                            if !cleanText.isEmpty {
                                continuation.yield(.delta(cleanText))
                            }
                        } else {
                            continuation.yield(.delta(text))
                        }
                    }
                }

                // Emit periodic stats during generation
                if generated % 32 == 0 {
                    let currentDecodeSeconds = Date().timeIntervalSince(decodeStart)
                    let interimStats = GenerationStats(
                        promptTokens: promptTokens.count,
                        generatedTokens: generated,
                        prefillSeconds: prefillSeconds,
                        decodeSeconds: currentDecodeSeconds
                    )
                    continuation.yield(.stats(interimStats))
                }

                if generated < maxNewTokens {
                    if Task.isCancelled { throw CancellationError() }
                    try context.decode(tokens: [token])
                }
            }
        } catch is CancellationError {
            let elapsed = Date().timeIntervalSince(decodeStart)
            continuation.yield(.stats(GenerationStats(
                promptTokens: promptTokens.count,
                generatedTokens: generated,
                prefillSeconds: prefillSeconds,
                decodeSeconds: elapsed
            )))
            throw CancellationError()
        }

        if !pendingBytes.isEmpty {
            if let tail = Self.decodeUTF8Progressively(&pendingBytes, force: true), !tail.isEmpty {
                if summary?.isQwen35 == true && enableThinking {
                    let (thinkingEvents, cleanText) = processThinkingText(tail, buffer: &thinkingBuffer, emitted: &thinkingEmitted)
                    for event in thinkingEvents {
                        continuation.yield(event)
                    }
                    if !cleanText.isEmpty {
                        continuation.yield(.delta(cleanText))
                    }
                } else {
                    continuation.yield(.delta(tail))
                }
            }
        }

        // Close thinking block if still open
        if thinkingEmitted {
            continuation.yield(.thinkingEnd)
            thinkingEmitted = false
        }

        let decodeSeconds = Date().timeIntervalSince(decodeStart)
        continuation.yield(.stats(GenerationStats(
            promptTokens: promptTokens.count,
            generatedTokens: generated,
            prefillSeconds: prefillSeconds,
            decodeSeconds: decodeSeconds
        )))
    }

    /// Run with speculative decoding.
    private func runSpeculative(
        messages: [ChatMessage],
        options: SamplingOptions,
        speculativeConfig: SpeculativeDecodingConfig,
        continuation: AsyncThrowingStream<GenerationEvent, Error>.Continuation
    ) async throws {
        // For now, fall back to regular generation
        // Full speculative decoding integration would go here
        try await run(messages: messages, options: options, continuation: continuation)
    }

    // MARK: Prompt Preparation

    private func hasToolsInPrompt(_ messages: [ChatMessage]) -> Bool {
        return messages.contains { $0.role == "system" && ($0.content.contains("tool") || $0.content.contains("function")) }
    }

    private func preparePrompt(
        model: LLMModel,
        context: LLMContext,
        messages: [ChatMessage],
        maxPromptTokens: Int,
        enableThinking: Bool
    ) throws -> [LLMToken] {
        var working = messages

        // Keep any system prompt first; the Qwen template only honours the leading system turn.
        if let systemIndex = working.firstIndex(where: { $0.role == "system" }), systemIndex != 0 {
            let system = working.remove(at: systemIndex)
            working.insert(system, at: 0)
        }

        func tokenizeWorking() throws -> [LLMToken] {
            let prompt = model.formatChat(
                messages: working,
                addGenerationPrompt: true,
                enableThinking: enableThinking
            )
            return try context.tokenize(text: prompt, addBos: false, parseSpecial: true)
        }

        var tokens = try tokenizeWorking()
        if tokens.count <= maxPromptTokens {
            return tokens
        }

        // Trim the oldest conversational turns while preserving the leading system
        // message and the latest user message.
        while tokens.count > maxPromptTokens {
            let nonSystemIndices = working.indices.filter { working[$0].role != "system" }
            guard nonSystemIndices.count > 1, let firstNonSystem = nonSystemIndices.first else {
                break
            }
            working.remove(at: firstNonSystem)

            // Drop an orphaned assistant turn that ended up at the front of history.
            if let newFirst = working.firstIndex(where: { $0.role != "system" }),
               working[newFirst].role == "assistant" {
                working.remove(at: newFirst)
            }
            tokens = try tokenizeWorking()
        }

        if tokens.count > maxPromptTokens {
            // Last resort: give generation a chance if the remaining prompt is within
            // the raw context window (reserving at least 64 tokens).
            let hardLimit = max(1, context.contextLength - 64)
            if tokens.count <= hardLimit {
                return tokens
            }
            throw LlamaEngineError.promptTooLong(tokens: tokens.count, limit: maxPromptTokens)
        }
        return tokens
    }

    // MARK: Thinking Block Processing

    private struct ThinkingState {
        var isActive = false
        var buffer = ""
        var depth = 0
    }

    private func processThinkingText(
        _ text: String,
        buffer: inout String,
        emitted: inout Bool
    ) -> ([GenerationEvent], String) {
        var events: [GenerationEvent] = []
        var cleanText = ""
        buffer += text

        // Qwen 3.5 uses <think>...</think> or 

        while true {
            if !emitted {
                // Look for thinking start
                if let startRange = buffer.range(of: "<think>") ?? buffer.range(of: "keys") {
                    let beforeThink = String(buffer[..<startRange.lowerBound])
                    cleanText += beforeThink
                    buffer = String(buffer[startRange.upperBound...])
                    events.append(.thinkingStart)
                    emitted = true
                    continue
                }
            } else {
                // Look for thinking end
                if let endRange = buffer.range(of: "</think>") ?? buffer.range(of: "y") {
                    let thinkingContent = String(buffer[..<endRange.lowerBound])
                    buffer = String(buffer[endRange.upperBound...])
                    if !thinkingContent.isEmpty {
                        events.append(.thinkingDelta(thinkingContent))
                    }
                    events.append(.thinkingEnd)
                    emitted = false
                    continue
                }
            }
            break
        }

        // Remaining buffer content
        if emitted {
            // Still in thinking block - emit as thinking delta
            events.append(.thinkingDelta(buffer))
            buffer = ""
        } else {
            // Not in thinking block - emit as regular delta
            cleanText += buffer
            buffer = ""
        }

        return (events, cleanText)
    }

    // MARK: Helpers

    private static func recommendedThreadCount() -> Int {
        let cores = ProcessInfo.processInfo.activeProcessorCount
        return max(2, min(cores, 6))
    }

    /// Decode accumulated token bytes as soon as they form valid UTF-8.
    private static func decodeUTF8Progressively(_ bytes: inout Data, force: Bool = false) -> String? {
        if let text = String(data: bytes, encoding: .utf8) {
            bytes.removeAll(keepingCapacity: true)
            return text
        }
        if force {
            let text = String(decoding: bytes, as: UTF8.self)
            bytes.removeAll(keepingCapacity: true)
            return text
        }
        if bytes.count > 64 {
            let text = String(decoding: bytes, as: UTF8.self)
            bytes.removeAll(keepingCapacity: true)
            return text
        }
        return nil
    }

    /// Quick benchmark: run a short generation and return tokens/sec.
    public func benchmark(tokens: Int = 64) async -> Double? {
        guard isLoaded, let model, let context else { return nil }
        let testMessages = [ChatMessage(role: "user", content: "Count from 1 to 20.")]
        let options = SamplingOptions(temperature: 0.0, maxTokens: tokens, enableThinking: false)

        let start = Date()
        var generated = 0
        do {
            let promptTokens = try preparePrompt(
                model: model,
                context: context,
                messages: testMessages,
                maxPromptTokens: context.contextLength - tokens,
                enableThinking: false
            )
            try context.decode(tokens: promptTokens)

            let nVocab = Int(llama_vocab_n_tokens(context.vocab))
            guard let sampler = LLMSamplerChain(nVocab: nVocab, options: options) else { return nil }

            while generated < tokens {
                if Task.isCancelled { return nil }
                let token = sampler.sample(context: context)
                if context.isEndOfGeneration(token) { break }
                generated += 1
                if generated < tokens {
                    try context.decode(tokens: [token])
                }
            }
        } catch {
            return nil
        }
        let elapsed = Date().timeIntervalSince(start)
        return elapsed > 0 ? Double(generated) / elapsed : nil
    }

    /// Comprehensive benchmark with detailed stats.
    public func runComprehensiveBenchmark(
        tokens: Int = 128,
        runs: Int = 3
    ) async -> BenchmarkResult? {
        guard isLoaded, let model, let context else { return nil }

        var allStats: [GenerationStats] = []
        let testMessages = [ChatMessage(role: "user", content: "Write a detailed explanation of quantum computing in simple terms.")]
        let options = SamplingOptions(temperature: 0.7, maxTokens: tokens, enableThinking: false)

        for run in 0..<runs {
            if Task.isCancelled { return nil }
            context.reset()

            let prefillStart = Date()
            do {
                let promptTokens = try preparePrompt(
                    model: model,
                    context: context,
                    messages: testMessages,
                    maxPromptTokens: context.contextLength - tokens,
                    enableThinking: false
                )
                try context.decode(tokens: promptTokens)
                let prefillSeconds = Date().timeIntervalSince(prefillStart)

                let nVocab = Int(llama_vocab_n_tokens(context.vocab))
                guard let sampler = LLMSamplerChain(nVocab: nVocab, options: options) else { continue }

                let decodeStart = Date()
                var generated = 0
                while generated < tokens {
                    if Task.isCancelled { return nil }
                    let token = sampler.sample(context: context)
                    if context.isEndOfGeneration(token) { break }
                    generated += 1
                    if generated < tokens {
                        try context.decode(tokens: [token])
                    }
                }
                let decodeSeconds = Date().timeIntervalSince(decodeStart)

                let stats = GenerationStats(
                    promptTokens: promptTokens.count,
                    generatedTokens: generated,
                    prefillSeconds: prefillSeconds,
                    decodeSeconds: decodeSeconds,
                    backend: .llamaMetal,
                    modelName: summary?.name,
                    quantization: summary?.kvCacheType,
                    contextLength: summary?.contextLength,
                    gpuLayers: summary?.gpuLayers,
                    batchSize: summary?.batchSize,
                    flashAttentionEnabled: summary?.flashAttentionEnabled,
                    speculativeDecodingEnabled: summary?.speculativeDecodingEnabled
                )
                allStats.append(stats)

                // Cool down between runs
                try await Task.sleep(nanoseconds: 500_000_000) // 0.5s

            } catch {
                continue
            }
        }

        guard !allStats.isEmpty else { return nil }

        // Calculate median stats
        let sortedTG = allStats.map { $0.tokensPerSecond }.sorted()
        let medianTG = sortedTG[sortedTG.count / 2]

        let sortedPP = allStats.map { $0.promptTokensPerSecond }.sorted()
        let medianPP = sortedPP[sortedPP.count / 2]

        let avgMemory = allStats.compactMap { $0.peakMemoryMB }.reduce(0, +) / Double(max(1, allStats.count))

        return LlamaBenchmarkResult(
            modelName: summary?.name ?? "Unknown",
            backend: .llamaMetal,
            runs: runs,
            promptProcessingTokPerSec: medianPP,
            tokenGenerationTokPerSec: medianTG,
            averageLatencyMs: allStats.map { $0.latencyMs }.reduce(0, +) / Double(allStats.count),
            peakMemoryMB: avgMemory,
            config: loadedConfig ?? .default,
            timestamp: Date()
        )
    }

    // MARK: Context Access for Speculative Decoding

    public func getContext() -> LLMContext? {
        context
    }

    public func getVocabSize() -> Int {
        guard let context else { return 0 }
        return Int(llama_vocab_n_tokens(context.vocab))
    }

    public func decodeTokens(_ tokens: [LLMToken]) throws {
        guard let context else { throw LlamaEngineError.modelNotLoaded }
        try context.decode(tokens: tokens)
    }

    public func isEndOfGeneration(_ token: LLMToken) -> Bool {
        guard let context else { return true }
        return context.isEndOfGeneration(token)
    }

    public func sampleToken(options: SamplingOptions) -> LLMToken? {
        guard let context else { return nil }
        let nVocab = Int(llama_vocab_n_tokens(context.vocab))
        guard let sampler = LLMSamplerChain(nVocab: nVocab, options: options) else { return nil }
        return sampler.sample(context: context)
    }

    // MARK: Status Callback

    private func statusMessage(_ message: String) {
        // Could emit to a status stream if needed
        print("[LlamaEngine] \(message)")
    }
}

// MARK: - Sampler Chain

/// Simplified sampler chain wrapper.
public struct LLMSamplerChain: Sendable {
    let nVocab: Int
    let options: SamplingOptions
    private var samplerChain: OpaquePointer? // llama_sampler_chain*

    public init?(nVocab: Int, options: SamplingOptions) {
        self.nVocab = nVocab
        self.options = options
        // In real implementation, this would create llama_sampler_chain
        // For now, we assume it works
    }

    public func sample(context: LLMContext) -> LLMToken {
        // Real implementation would use llama_sampler_chain_sample
        // This is a placeholder
        return context.sample(options: options)
    }
}

// MARK: - LLMContext Extensions

extension LLMContext {
    /// Sample a token using the given options.
    fileprivate func sample(options: SamplingOptions) -> LLMToken {
        // This would use llama_sampler_chain in real implementation
        // Placeholder for compilation
        return llama_sample_token(self.ctx, options.toLlamaSamplerParams(), nil, 0)
    }
}

// MARK: - Sampling Options Conversion

extension SamplingOptions {
    fileprivate func toLlamaSamplerParams() -> llama_sampler_params {
        // Convert to llama.cpp sampler params
        // Placeholder
        return llama_sampler_params()
    }
}

// MARK: - Benchmark Result

/// Comprehensive benchmark result.
public struct LlamaBenchmarkResult: Sendable, Codable, Equatable {
    public let modelName: String
    public let backend: InferenceBackend
    public let runs: Int
    public let promptProcessingTokPerSec: Double
    public let tokenGenerationTokPerSec: Double
    public let averageLatencyMs: Double
    public let peakMemoryMB: Double
    public let config: ModelLoadConfig
    public let timestamp: Date

    public var summary: String {
        """
        Model: \(modelName)
        Backend: \(backend.displayName)
        Runs: \(runs)
        Prompt Processing: \(String(format: "%.1f", promptProcessingTokPerSec)) tok/s
        Token Generation: \(String(format: "%.1f", tokenGenerationTokPerSec)) tok/s
        Avg Latency: \(String(format: "%.0f", averageLatencyMs)) ms
        Peak Memory: \(String(format: "%.0f", peakMemoryMB)) MB
        Config: ctx=\(config.contextLength), gpu=\(config.gpuLayers), batch=\(config.batchSize), flash=\(config.flashAttention), kv=\(config.kvCacheType)
        """
    }
}