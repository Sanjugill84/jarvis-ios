import Foundation
import LlamaSwift

/// Summary of the currently loaded model in `LlamaEngine`.
public struct LoadedModelSummary: Sendable, Equatable {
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
}

/// Streaming output from one inference round.
public enum GenerationEvent: Sendable {
    case delta(String)
    case stats(GenerationStats)
}

/// Errors reported by `LlamaEngine`.
public enum LlamaEngineError: Error, LocalizedError {
    case modelNotLoaded
    case noMessages
    case promptTooLong(tokens: Int, limit: Int)
    case samplerInitFailed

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
        }
    }
}

/// Actor that owns the llama.cpp model + context and performs all local generation.
/// Views and managers only interact with it through Sendable summaries and streams.
public actor LlamaEngine {
    public static let shared = LlamaEngine()

    private var model: LLMModel?
    private var context: LLMContext?
    private var summary: LoadedModelSummary?
    private var loadedPath: String?
    private var loadedContextRequest: Int?
    private var loadedThreads: Int?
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

    /// Load a GGUF model and create a fresh context. Reuses the current model if the
    /// path, requested context length, and thread count are unchanged.
    public func load(path: String, contextLength: Int) throws -> LoadedModelSummary {
        let threads = Self.recommendedThreadCount()
        if let summary,
           context != nil,
           loadedPath == path,
           loadedContextRequest == contextLength,
           loadedThreads == threads {
            return summary
        }

        if !didInitBackend {
            llama_backend_init()
            didInitBackend = true
        }

        unloadLocked()
        let start = Date()

        let loadedModel = try LLMModel(path: path)
        let loadedContext: LLMContext
        do {
            loadedContext = try LLMContext(model: loadedModel, nCtx: contextLength, threads: threads)
        } catch {
            // Memory pressure: retry once with a smaller context before failing.
            let fallbackContext = min(contextLength, 2048)
            if fallbackContext < contextLength,
               let retry = try? LLMContext(model: loadedModel, nCtx: fallbackContext, threads: threads) {
                loadedContext = retry
            } else {
                throw error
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
            isQwen35: metadata.isQwen35
        )

        self.model = loadedModel
        self.context = loadedContext
        self.summary = newSummary
        self.loadedPath = path
        self.loadedContextRequest = contextLength
        self.loadedThreads = threads
        return newSummary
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
        loadedContextRequest = nil
        loadedThreads = nil
    }

    /// Stream generation events for a formatted conversation.
    /// The returned stream owns a cancellable task; cancelling the consumer
    /// (or dropping the stream) cancels decoding at the next token boundary.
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

        let nCtx = context.contextLength
        let reserve = min(max(64, options.maxTokens), max(64, nCtx / 2))
        let maxPromptTokens = max(256, nCtx - reserve)

        let promptTokens = try preparePrompt(
            model: model,
            context: context,
            messages: messages,
            maxPromptTokens: maxPromptTokens,
            enableThinking: options.enableThinking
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
                        continuation.yield(.delta(text))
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
}
