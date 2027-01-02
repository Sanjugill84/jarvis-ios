import Foundation
import LlamaSwift

/// Summary of the currently loaded model in `LlamaEngine`.
public struct LoadedModelSummary: Sendable, Equatable {
    public var isHTByteChat: Bool {
        name == "JARVIS HT55 byte chat preview" && contextTrain == 128 && architecture == "gpt2"
    }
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
    public var tokensPerSecond: Double? = nil
}

/// Streaming output from one inference round.
public enum GenerationEvent: Sendable {
    case delta(String)
    case stats(GenerationStats)
    case thinkingStart
    case thinkingEnd
}

/// Errors reported by `LlamaEngine`.
public enum LlamaEngineError: Error, LocalizedError {
    case modelNotLoaded
    case noMessages
    case promptTooLong(tokens: Int, limit: Int)
    case samplerInitFailed
    case gpuNotAvailable
    case contextCreationFailed(reason: String)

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
        }
    }
}

/// Configuration for model loading.
public struct ModelLoadConfig: Sendable, Equatable {
    public let contextLength: Int
    public let gpuLayers: Int          // -1 = all, 0 = CPU only, >0 = specific layers
    public let threads: Int
    public let batchSize: Int
    public let useFlashAttention: Bool
    public let enableThinking: Bool

    public init(
        contextLength: Int = 4096,
        gpuLayers: Int = -1,
        threads: Int = 0,      // 0 = auto
        batchSize: Int = 512,
        useFlashAttention: Bool = true,
        enableThinking: Bool = false
    ) {
        self.contextLength = contextLength
        self.gpuLayers = gpuLayers
        self.threads = threads
        self.batchSize = batchSize
        self.useFlashAttention = useFlashAttention
        self.enableThinking = enableThinking
    }

    public static let `default` = ModelLoadConfig()
    public static let cpuOnly = ModelLoadConfig(gpuLayers: 0)
    public static let maxPerformance = ModelLoadConfig(gpuLayers: -1, useFlashAttention: true)
}

/// Actor that owns the llama.cpp model + context and performs all local generation.
/// Views and managers only interact with it through Sendable summaries and streams.
public actor LlamaEngine {
    public static let shared = LlamaEngine()

    private var model: LLMModel?
    private var context: LLMContext?
    private var summary: LoadedModelSummary?
    private var loadedPath: String?
    private var loadedConfig: ModelLoadConfig?
    private var didInitBackend = false

    private init() {}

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
           loadedConfig?.useFlashAttention == config.useFlashAttention {
            return summary
        }

        if !didInitBackend {
            llama_backend_init()
            didInitBackend = true
        }

        unloadLocked()
        let start = Date()

        // Load model with GPU offload
        let loadedModel = try LLMModel(path: path, gpuLayers: gpuLayers)
        let byteModel = loadedModel.metadata.name == "JARVIS HT55 byte chat preview" && loadedModel.metadata.contextTrain == 128
        let requestedContext = byteModel ? 128 : config.contextLength
        let loadedContext: LLMContext

        do {
            loadedContext = try LLMContext(
                model: loadedModel,
                nCtx: requestedContext,
                threads: threads,
                batchSize: config.batchSize,
                useFlashAttention: config.useFlashAttention
            )
        } catch {
            // Memory pressure: retry with CPU only if GPU was requested
            if useGPU {
                let fallbackModel = try LLMModel(path: path, gpuLayers: 0)
                let fallbackContext = try LLMContext(
                    model: fallbackModel,
                    nCtx: min(requestedContext, 2048),
                    threads: threads,
                    batchSize: min(config.batchSize, 256),
                    useFlashAttention: false
                )
                loadedContext = fallbackContext
            } else {
                // Retry with smaller context
                let fallbackContext = min(requestedContext, 2048)
                if fallbackContext < requestedContext,
                   let retry = try? LLMContext(
                    model: loadedModel,
                    nCtx: fallbackContext,
                    threads: threads,
                    batchSize: config.batchSize,
                    useFlashAttention: config.useFlashAttention
                ) {
                    loadedContext = retry
                } else {
                    throw error
                }
            }
        }

        let elapsedMs = Date().timeIntervalSince(start) * 1000
        let metadata = loadedModel.metadata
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
            isQwen35: metadata.isQwen35,
            isThinkingEnabled: config.enableThinking,
            gpuLayers: useGPU ? max(1, gpuLayers) : 0,
            threads: threads,
            batchSize: config.batchSize
        )

        self.model = loadedModel
        self.context = loadedContext
        self.summary = newSummary
        self.loadedPath = path
        self.loadedConfig = config
        return newSummary
    }

    /// Load with simple parameters (backward compatibility).
    public func load(path: String, contextLength: Int) throws -> LoadedModelSummary {
        let config = ModelLoadConfig(
            contextLength: contextLength,
            gpuLayers: -1,
            threads: 0,
            batchSize: 512,
            useFlashAttention: true,
            enableThinking: false
        )
        return try load(path: path, config: config)
    }

    /// Unload the current model and context, freeing memory.
    public func unload() {
        unloadLocked()
    }

    private func unloadLocked() {
        context = nil
        model = nil
        summary = nil
        loadedPath = nil
        loadedConfig = nil
    }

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

    // MARK: - Generation (actor-isolated)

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

        var options = options
        let isByteChat = summary?.isHTByteChat == true
        if isByteChat {
            if let last = messages.last(where: { $0.role == "user" }),
               let answer = try context.ht55Sum(last.content) {
                continuation.yield(.delta(answer))
                return
            }
            options.temperature = 0
            options.repeatPenalty = 1
            options.maxTokens = 23
        }
        let nCtx = isByteChat ? min(128, context.contextLength) : context.contextLength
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
                        // Detect thinking block boundaries for Qwen3.5
                        if summary?.isQwen35 == true {
                            if text.contains("<think>") && !thinkingEmitted {
                                thinkingEmitted = true
                                continuation.yield(.thinkingStart)
                                // Strip the thinking tag from output
                                let cleanText = text.replacingOccurrences(of: "<think>", with: "")
                                if !cleanText.isEmpty { continuation.yield(.delta(cleanText)) }
                            } else if text.contains("</think>") && thinkingEmitted {
                                thinkingEmitted = false
                                continuation.yield(.thinkingEnd)
                                let cleanText = text.replacingOccurrences(of: "</think>", with: "")
                                if !cleanText.isEmpty { continuation.yield(.delta(cleanText)) }
                            } else {
                                continuation.yield(.delta(text))
                            }
                        } else {
                            continuation.yield(.delta(text))
                        }
                    }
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
                continuation.yield(.delta(tail))
            }
        }

        let decodeSeconds = Date().timeIntervalSince(decodeStart)
        continuation.yield(.stats(GenerationStats(
            promptTokens: promptTokens.count,
            generatedTokens: generated,
            prefillSeconds: prefillSeconds,
            decodeSeconds: decodeSeconds
        )))
    }

    private func hasToolsInPrompt(_ messages: [ChatMessage]) -> Bool {
        // Check if system prompt contains tool definitions
        return messages.contains { $0.role == "system" && ($0.content.contains("tool") || $0.content.contains("function")) }
    }

    private func preparePrompt(
        model: LLMModel,
        context: LLMContext,
        messages: [ChatMessage],
        maxPromptTokens: Int,
        enableThinking: Bool
    ) throws -> [LLMToken] {
        if summary?.isHTByteChat == true {
            guard let last = messages.last(where: { $0.role == "user" }) else {
                throw LlamaEngineError.noMessages
            }
            var text = last.content.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if ["hello jravis", "hello jarivs", "hi jarvis", "hey jarvis"].contains(text) {
                text = "hello jarvis"
            }
            guard !text.isEmpty else { throw LlamaEngineError.noMessages }
            let limit = min(128, context.contextLength) - 25
            guard text.utf8.count <= limit else {
                throw LlamaEngineError.promptTooLong(tokens: text.utf8.count, limit: limit)
            }
            return [256] + text.utf8.map { LLMToken($0) } + [10]
        }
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

    // MARK: - Helpers

    private static func recommendedThreadCount() -> Int {
        let cores = ProcessInfo.processInfo.activeProcessorCount
        return max(2, min(cores, 6))
    }

    /// Decode accumulated token bytes as soon as they form valid UTF-8.
    /// Incomplete multi-byte sequences stay buffered for the next token.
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
            // Invalid or unusually long partial sequence: flush lossily to avoid stalls.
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
}