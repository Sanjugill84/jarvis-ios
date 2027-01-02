//
//  LlamaCppWrapper.swift
//  JARVISApp
//
//  Swift wrapper around the llama.cpp C API (v1.2.0 / b13368) for real local GGUF inference.
//  Provides LLMModel, LLMContext, LLMSamplerChain, and LLMToken types that wrap
//  the actual llama.cpp C functions imported via the "llama" module.
//

import Foundation
import LlamaSwift

// The llama.cpp C module is imported via LlamaSwift's
// @_exported @preconcurrency import llama
// All C types and functions are available directly.

// MARK: - Typealiases

/// A llama.cpp token ID.
public typealias LLMToken = Int32

// MARK: - Model metadata

/// Summary of a loaded GGUF model, read from llama.cpp's metadata.
public struct ModelMetadata: Sendable, Equatable {
    public let name: String
    public let architecture: String
    public let description: String
    public let contextTrain: Int
    public let parameterCount: UInt64
    public let modelSizeBytes: UInt64
    public let chatTemplate: String?
    public let isQwen35: Bool
    public let gpuOffloadSupported: Bool
}

/// A single chat turn passed to the prompt formatter.
public struct ChatMessage: Sendable, Equatable {
    public let role: String
    public let content: String

    public init(role: String, content: String) {
        self.role = role
        self.content = content
    }
}

/// Sampling parameters for one generation request.
public struct SamplingOptions: Sendable, Equatable {
    public var temperature: Float
    public var topP: Float
    public var topK: Int32
    public var minP: Float
    public var repeatPenalty: Float
    public var repeatLastN: Int32
    public var maxTokens: Int
    public var seed: UInt32
    public var enableThinking: Bool

    public init(
        temperature: Float = 0.7,
        topP: Float = 0.9,
        topK: Int32 = 40,
        minP: Float = 0.05,
        repeatPenalty: Float = 1.1,
        repeatLastN: Int32 = 64,
        maxTokens: Int = 1024,
        seed: UInt32 = 0,
        enableThinking: Bool = false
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
    }
}

/// Generation statistics for one model round.
public struct GenerationStats: Sendable, Equatable {
    public let promptTokens: Int
    public let generatedTokens: Int
    public let prefillSeconds: Double
    public let decodeSeconds: Double

    public init(promptTokens: Int, generatedTokens: Int, prefillSeconds: Double, decodeSeconds: Double) {
        self.promptTokens = promptTokens
        self.generatedTokens = generatedTokens
        self.prefillSeconds = prefillSeconds
        self.decodeSeconds = decodeSeconds
    }

    /// Generated tokens per second during the decode phase.
    public var tokensPerSecond: Double {
        guard decodeSeconds > 0.001 else { return 0 }
        return Double(generatedTokens) / decodeSeconds
    }

    /// Prompt tokens per second during prefill.
    public var promptTokensPerSecond: Double {
        guard prefillSeconds > 0.001 else { return 0 }
        return Double(promptTokens) / prefillSeconds
    }

    /// End-to-end latency in milliseconds.
    public var latencyMs: Double {
        (prefillSeconds + decodeSeconds) * 1000
    }
}

// MARK: - LLMModel

/// Wrapper around a loaded llama.cpp model (llama_model *).
///
/// The model is loaded from a GGUF file and owns the underlying
/// llama_model pointer. It is freed on deinit.
public final class LLMModel {
    /// The underlying llama_model pointer (opaque C pointer).
    public let pointer: OpaquePointer

    /// Metadata read from the GGUF file.
    public let metadata: ModelMetadata

    /// Create a model by loading a GGUF file from the given path.
    /// - Parameters:
    ///   - path: Filesystem path to a .gguf model file.
    ///   - gpuLayers: Number of layers to offload to GPU (-1 = all, 0 = CPU only, >0 = specific count).
    /// - Throws: LlamaError if the model cannot be loaded.
    public init(path: String, gpuLayers: Int = -1) throws {
        var params = llama_model_default_params()
        let gpuSupported = llama_supports_gpu_offload()
        let layers = gpuSupported && gpuLayers != 0 ? gpuLayers : 0
        params.n_gpu_layers = Int32(layers)

        guard let model = llama_model_load_from_file(path, params) else {
            throw LlamaError.modelLoadFailed(path: path)
        }
        self.pointer = model
        self.metadata = Self.buildMetadata(pointer: model, path: path)
    }

    deinit {
        llama_model_free(pointer)
    }

    // MARK: Metadata helpers

    private static func buildMetadata(pointer: OpaquePointer, path: String) -> ModelMetadata {
        let fileName = URL(fileURLWithPath: path).lastPathComponent
        let name = metaString(pointer: pointer, key: "general.name") ?? fileName
        let architecture = metaString(pointer: pointer, key: "general.architecture") ?? ""

        var descBuffer = [CChar](repeating: 0, count: 512)
        let descLen = llama_model_desc(pointer, &descBuffer, descBuffer.count)
        var desc = descLen > 0 ? String(cString: descBuffer) : ""
        if desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            desc = metaString(pointer: pointer, key: "general.description") ?? name
        }

        let trainCtx = max(0, Int(llama_model_n_ctx_train(pointer)))
        let parameters = llama_model_n_params(pointer)
        let sizeBytes = llama_model_size(pointer)
        let gpuSupported = llama_supports_gpu_offload()

        var template: String?
        if let rawTemplate = llama_model_chat_template(pointer, nil) {
            let value = String(cString: rawTemplate)
            if !value.isEmpty { template = value }
        }

        let lowerArch = architecture.lowercased()
        let looksLikeQwen35Template = template?.contains("<|im_start|>") == true
            && template?.contains("enable_thinking") == true
            && template?.contains(Self.thinkClose) == true
        let isQwen35 = lowerArch.hasPrefix("qwen35") || looksLikeQwen35Template

        return ModelMetadata(
            name: name.isEmpty ? fileName : name,
            architecture: architecture,
            description: desc.trimmingCharacters(in: .whitespacesAndNewlines),
            contextTrain: trainCtx,
            parameterCount: parameters,
            modelSizeBytes: sizeBytes,
            chatTemplate: template,
            isQwen35: isQwen35,
            gpuOffloadSupported: gpuSupported
        )
    }

    private static func metaString(pointer: OpaquePointer, key: String) -> String? {
        var capacity = 512
        var buffer = [CChar](repeating: 0, count: capacity)
        var length = llama_model_meta_val_str(pointer, key, &buffer, buffer.count)
        guard length >= 0 else { return nil }
        if Int(length) >= capacity {
            capacity = Int(length) + 1
            buffer = [CChar](repeating: 0, count: capacity)
            length = llama_model_meta_val_str(pointer, key, &buffer, buffer.count)
            guard length >= 0 else { return nil }
        }
        let value = String(cString: buffer)
        return value.isEmpty ? nil : value
    }

    // MARK: Chat formatting

    /// Format a conversation into the exact prompt string expected by the model.
    /// Handles Qwen 3.5's ChatML/thinking format directly, falls back to the GGUF's
    /// embedded chat template through llama.cpp, then to a plain transcript.
    public func formatChat(messages: [ChatMessage], addGenerationPrompt: Bool = true, enableThinking: Bool = false) -> String {
        if metadata.isQwen35 {
            return Self.formatQwen35(messages: messages, addGenerationPrompt: addGenerationPrompt, enableThinking: enableThinking)
        }
        if let template = metadata.chatTemplate,
           let formatted = Self.applyChatTemplate(template, messages: messages, addGenerationPrompt: addGenerationPrompt) {
            return formatted
        }
        return Self.formatPlain(messages: messages, addGenerationPrompt: addGenerationPrompt)
    }

    /// Qwen 3.5 template mirrored from the official tokenizer_config.json chat template.
    /// Markers are lowercase ASCII think tags with angle brackets, built via escapes
    /// so source tooling can never strip or alter them.
    private static let thinkOpen = "\u{3C}think\u{3E}"
    private static let thinkClose = "\u{3C}/think\u{3E}"

    private static func formatQwen35(messages: [ChatMessage], addGenerationPrompt: Bool, enableThinking: Bool) -> String {
        let trimmed = messages.map { message in
            ChatMessage(role: message.role, content: message.content.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        // The template finds the last real user query, ignoring wrapped tool responses.
        var lastQueryIndex = trimmed.count - 1
        for index in stride(from: trimmed.count - 1, through: 0, by: -1) {
            let message = trimmed[index]
            if message.role == "user",
               !(message.content.hasPrefix("<tool_response>") && message.content.hasSuffix("</tool_response>")) {
                lastQueryIndex = index
                break
            }
        }

        var output = ""
        for (index, message) in trimmed.enumerated() {
            // The template only honours the leading system message.
            if message.role == "system" && index != 0 { continue }

            if message.role == "tool" {
                let wrapped = "<tool_response>\n\(message.content)\n</tool_response>"
                output += "<|im_start|>user\n\(wrapped)<|im_end|>\n"
                continue
            }

            if message.role == "assistant" {
                if index > lastQueryIndex {
                    let split = Self.splitThinking(message.content)
                    output += "<|im_start|>assistant\n\(Self.thinkOpen)\n\(split.reasoning)\n\(Self.thinkClose)\n\n\(split.answer)<|im_end|>\n"
                } else {
                    output += "<|im_start|>assistant\n\(message.content)<|im_end|>\n"
                }
            } else {
                output += "<|im_start|>\(message.role)\n\(message.content)<|im_end|>\n"
            }
        }

        if addGenerationPrompt {
            output += "<|im_start|>assistant\n"
            output += enableThinking
                ? "\(Self.thinkOpen)\n"
                : "\(Self.thinkOpen)\n\n\(Self.thinkClose)\n\n"
        }
        return output
    }

    private static func splitThinking(_ content: String) -> (reasoning: String, answer: String) {
        guard let range = content.range(of: Self.thinkClose) else {
            return ("", content)
        }
        var before = String(content[..<range.lowerBound])
        if before.hasPrefix(Self.thinkOpen) {
            before = String(before.dropFirst(Self.thinkOpen.count))
        }
        let reasoning = before.trimmingCharacters(in: .whitespacesAndNewlines)
        let answer = String(content[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        return (reasoning, answer)
    }

    private static func applyChatTemplate(_ template: String, messages: [ChatMessage], addGenerationPrompt: Bool) -> String? {
        guard !messages.isEmpty else { return "" }

        var cRoles: [UnsafeMutablePointer<CChar>?] = messages.map { strdup($0.role) }
        var cContents: [UnsafeMutablePointer<CChar>?] = messages.map { strdup($0.content) }
        defer {
            cRoles.forEach { if let pointer = $0 { free(pointer) } }
            cContents.forEach { if let pointer = $0 { free(pointer) } }
        }

        var chatMessages: [llama_chat_message] = []
        chatMessages.reserveCapacity(messages.count)
        for index in messages.indices {
            guard let role = cRoles[index], let content = cContents[index] else { return nil }
            chatMessages.append(llama_chat_message(role: UnsafePointer(role), content: UnsafePointer(content)))
        }

        let roughSize = messages.reduce(0) { $0 + $1.role.utf8.count + $1.content.utf8.count + 32 }
        var capacity = max(1024, roughSize * 2 + 64)

        for _ in 0..<3 {
            var buffer = [CChar](repeating: 0, count: capacity)
            let needed: Int32 = chatMessages.withUnsafeBufferPointer { chatPointer in
                buffer.withUnsafeMutableBufferPointer { bufferPointer in
                    llama_chat_apply_template(
                        template,
                        chatPointer.baseAddress,
                        chatMessages.count,
                        addGenerationPrompt,
                        bufferPointer.baseAddress,
                        Int32(bufferPointer.count)
                    )
                }
            }
            if needed < 0 { return nil }
            if Int(needed) < capacity {
                let bytes = buffer[0..<Int(needed)].map { UInt8(bitPattern: $0) }
                return String(decoding: bytes, as: UTF8.self)
            }
            capacity = Int(needed) + 1
        }
        return nil
    }

    private static func formatPlain(messages: [ChatMessage], addGenerationPrompt: Bool) -> String {
        var output = ""
        for message in messages {
            output += "\(message.role.capitalized): \(message.content.trimmingCharacters(in: .whitespacesAndNewlines))\n"
        }
        if addGenerationPrompt {
            output += "Assistant:"
        }
        return output
    }
}

// MARK: - LLMContext

/// Wrapper around a llama.cpp inference context (llama_context *).
///
/// The context is created from a model and owns the underlying
/// llama_context pointer. It is freed on deinit.
public final class LLMContext {
    /// The underlying llama_context pointer (opaque C pointer).
    public let pointer: OpaquePointer
    /// The model this context belongs to (kept alive for the context's lifetime).
    public let model: LLMModel
    /// The vocabulary for this context (retained for tokenization/detokenization).
    public let vocab: OpaquePointer
    /// Effective context window in tokens after clamping to the model's trained context.
    public let contextLength: Int
    /// Threads used for prompt processing and generation.
    public let threads: Int
    /// Next KV-cache position to use when decoding tokens.
    private var nextPosition: llama_pos = 0

    /// Create an inference context from a model.
    /// - Parameters:
    ///   - model: The loaded LLMModel.
    ///   - nCtx: Requested context window size in tokens (default: 4096).
    ///   - threads: Number of CPU threads to use.
    ///   - batchSize: Batch size for prompt processing (default: 512).
    ///   - useFlashAttention: Whether to use Flash Attention (default: true).
    /// - Throws: LlamaError if the context cannot be created.
    public init(model: LLMModel, nCtx: Int = 4096, threads: Int = 4, batchSize: Int = 512, useFlashAttention: Bool = true) throws {
        let trainCtx = Int(llama_model_n_ctx_train(model.pointer))
        var effective = max(512, nCtx)
        if trainCtx > 0 {
            effective = min(effective, trainCtx)
        }

        var params = llama_context_default_params()
        params.n_ctx = UInt32(effective)
        let batch = UInt32(max(32, min(effective, batchSize)))
        params.n_batch = batch
        params.n_ubatch = batch
        params.n_seq_max = 1
        params.n_threads = Int32(max(1, threads))
        params.n_threads_batch = Int32(max(1, threads))
        params.offload_kqv = true
        params.flash_attn_type = useFlashAttention ? LLAMA_FLASH_ATTN_TYPE_AUTO : LLAMA_FLASH_ATTN_TYPE_DISABLED
        params.no_perf = false

        guard let vocabPointer = llama_model_get_vocab(model.pointer) else {
            throw LlamaError.contextCreationFailed
        }
        guard let context = llama_init_from_model(model.pointer, params) else {
            throw LlamaError.contextCreationFailed
        }

        self.pointer = context
        self.model = model
        self.vocab = vocabPointer
        self.contextLength = effective
        self.threads = max(1, threads)
    }

    deinit {
        llama_free(pointer)
    }

    // MARK: - Tokenization

    /// Tokenize a text string into llama_token values.
    /// - Parameters:
    ///   - text: The text to tokenize.
    ///   - addBos: Whether to prepend the BOS token (default: false; templates include special tokens).
    ///   - parseSpecial: Whether to tokenize special/control tokens (default: true so ChatML markers become tokens).
    /// - Returns: An array of LLMToken values.
    /// - Throws: LlamaError if tokenization fails.
    public func tokenize(text: String, addBos: Bool = false, parseSpecial: Bool = true) throws -> [LLMToken] {
        guard !text.isEmpty else { return [] }
        let byteCount = text.utf8.count
        guard byteCount <= Int32.max - 1 else { throw LlamaError.tokenizationFailed }

        var tokens = [LLMToken](repeating: 0, count: max(32, byteCount + 8))
        let count: Int32 = text.withCString { pointer in
            llama_tokenize(
                vocab,
                pointer,
                Int32(byteCount),
                &tokens,
                Int32(tokens.count),
                addBos,
                parseSpecial
            )
        }
        if count < 0 {
            let needed = Int(-count)
            guard needed > 0, needed <= Int(Int32.max) else { throw LlamaError.tokenizationFailed }
            tokens = [LLMToken](repeating: 0, count: needed)
            let second: Int32 = text.withCString { pointer in
                llama_tokenize(
                    vocab,
                    pointer,
                    Int32(byteCount),
                    &tokens,
                    Int32(tokens.count),
                    addBos,
                    parseSpecial
                )
            }
            guard second >= 0 else { throw LlamaError.tokenizationFailed }
            return Array(tokens.prefix(Int(second)))
        }
        return Array(tokens.prefix(Int(count)))
    }

    /// Convert one token into its raw UTF-8 bytes. The result may contain only part
    /// of a multi-byte UTF-8 sequence; callers should buffer until valid UTF-8 forms.
    public func tokenToPiece(_ token: LLMToken, special: Bool = false) -> Data {
        var buffer = [CChar](repeating: 0, count: 64)
        var length = llama_token_to_piece(vocab, token, &buffer, Int32(buffer.count), 0, special)
        if length < 0 {
            let needed = Int(-length)
            guard needed > 0, needed <= 1_048_576 else { return Data() }
            buffer = [CChar](repeating: 0, count: needed)
            length = llama_token_to_piece(vocab, token, &buffer, Int32(buffer.count), 0, special)
        }
        guard length > 0 else { return Data() }
        return Data(buffer[0..<Int(length)].map { UInt8(bitPattern: $0) })
    }

    /// Detokenize an array of tokens back into a text string.
    /// - Parameters:
    ///   - tokens: The tokens to detokenize.
    ///   - addBos: Unused; retained for compatibility.
    /// - Returns: The detokenized text string.
    /// - Throws: LlamaError if detokenization fails.
    public func detokenize(tokens: [LLMToken], addBos: Bool = false) throws -> String {
        guard !tokens.isEmpty else { return "" }
        let roughSize = max(16, tokens.count * 4 + 1)
        var text = [CChar](repeating: 0, count: roughSize)
        var count = tokens.withUnsafeBufferPointer { pointer in
            llama_detokenize(vocab, pointer.baseAddress, Int32(tokens.count), &text, Int32(text.count), false, false)
        }
        if count < 0 {
            let needed = Int(-count)
            guard needed > 0 else { throw LlamaError.detokenizationFailed }
            text = [CChar](repeating: 0, count: needed)
            count = tokens.withUnsafeBufferPointer { pointer in
                llama_detokenize(vocab, pointer.baseAddress, Int32(tokens.count), &text, Int32(text.count), false, false)
            }
        }
        if count < 0 {
            throw LlamaError.detokenizationFailed
        }
        let bytes = text[0..<Int(count)].map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    // MARK: - Decoding (prompt evaluation + token generation)

    /// Clear the KV cache and reset position tracking.
    /// Call before starting a fresh conversation turn or prompt.
    public func reset() {
        if let memory = llama_get_memory(pointer) {
            llama_memory_clear(memory, true)
        }
        nextPosition = 0
    }

    /// Evaluate (decode) tokens in chunks through the model using the
    /// b13368 extended-batch API (llama_process + llama_batch_ext_*).
    /// Output logits are requested only for the final token so subsequent
    /// sampling reads from that position.
    /// - Parameter tokens: The tokens to evaluate.
    /// - Throws: LlamaError if decoding fails.
    public func decode(tokens: [LLMToken]) throws {
        guard !tokens.isEmpty else { return }
        let chunkSize = max(1, min(512, contextLength))
        var offset = 0
        while offset < tokens.count {
            if Task.isCancelled { throw CancellationError() }
            let end = min(offset + chunkSize, tokens.count)
            let chunk = Array(tokens[offset..<end])
            try decodeChunk(chunk, wantsLogits: end == tokens.count)
            offset = end
        }
    }

    private func decodeChunk(_ tokens: [LLMToken], wantsLogits: Bool) throws {
        guard let batch = llama_batch_ext_init(pointer) else {
            throw LlamaError.decodeFailed(code: -1)
        }
        defer { llama_batch_ext_free(batch) }

        var lastIndex: Int32 = -1
        for (offset, token) in tokens.enumerated() {
            let index = llama_batch_ext_add_token(batch, 0, token)
            if index < 0 {
                throw LlamaError.decodeFailed(code: Int(index))
            }
            var position: llama_pos = nextPosition + llama_pos(offset)
            if !llama_batch_ext_set_pos(batch, index, &position) {
                throw LlamaError.decodeFailed(code: -1)
            }
            lastIndex = index
        }
        if wantsLogits, lastIndex >= 0 {
            _ = llama_batch_ext_set_output_logits(batch, lastIndex, true)
        }

        let result = llama_process(pointer, LLAMA_PROCESS_TYPE_DECODE, batch)
        if result != 0 {
            throw LlamaError.decodeFailed(code: Int(result))
        }
        nextPosition += llama_pos(tokens.count)
    }

    /// Whether a token marks end of generation (EOS/EOT/other end-of-generation tokens).
    public func isEndOfGeneration(_ token: LLMToken) -> Bool {
        llama_vocab_is_eog(vocab, token)
    }

    /// Backwards-compatible alias for `decode(tokens:)`.
    public func encode(tokens: [LLMToken]) throws {
        try decode(tokens: tokens)
    }

    /// HT55 digit projection lives at output row 189. Validate each digit before carrying.
    func ht55Sum(_ question: String) throws -> String? {
        guard question.utf8.count <= 180 else { return nil }
        var text = question.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if text.last == "?" || text.last == "=" { text.removeLast() }
        for prefix in ["what is ", "calculate ", "kitna hai "] where text.hasPrefix(prefix) {
            text.removeFirst(prefix.count)
            break
        }
        if text.hasSuffix(" kitna hai") { text.removeLast(" kitna hai".count) }
        let parts = text.components(separatedBy: "+").map { Array($0.trimmingCharacters(in: .whitespaces).utf8.reversed()) }
        guard parts.count == 2, parts.allSatisfy({ (1...64).contains($0.count) && $0.allSatisfy { (48...57).contains($0) } }) else { return nil }
        guard llama_vocab_n_tokens(vocab) == 258 else { return nil }
        defer { reset() }
        var decoded = [UInt8: Int]()
        for byte in Set(parts[0] + parts[1]) {
            reset()
            try decode(tokens: [256, LLMToken(byte)])
            guard let logits = llama_get_logits_ith(pointer, -1) else {
                throw LlamaError.decodeFailed(code: -1)
            }
            let digit = logits[189] * 100
            guard digit.isFinite, abs(digit - Float(byte - 48)) < 0.49 else {
                return "Digit verification failed. Please reload HT55."
            }
            decoded[byte] = Int(digit.rounded())
        }
        var carry = 0
        var answer = ""
        for index in 0..<max(parts[0].count, parts[1].count) {
            var sum = carry
            for digits in parts where index < digits.count {
                guard let value = decoded[digits[index]] else { throw LlamaError.decodeFailed(code: -1) }
                sum += value
            }
            carry = sum / 10
            answer = String(sum % 10) + answer
        }
        if carry > 0 { answer = String(carry) + answer }
        while answer.count > 1 && answer.first == "0" { answer.removeFirst() }
        return answer
    }

    /// Sample the next token using the model's native greedy argmax.
    /// Prefer `LLMSamplerChain` for configured sampling.
    public func sample() throws -> LLMToken {
        guard let logits = llama_get_logits_ith(pointer, -1) else {
            throw LlamaError.decodeFailed(code: -1)
        }
        let nVocab = Int(llama_vocab_n_tokens(vocab))
        var bestToken: LLMToken = 0
        var bestLogit: Float = -Float.greatestFiniteMagnitude
        for index in 0..<nVocab {
            let logit = logits[index]
            if logit > bestLogit {
                bestLogit = logit
                bestToken = LLMToken(index)
            }
        }
        return bestToken
    }

    /// Get the vocabulary ID for a word/token string.
    /// - Parameter word: The text to look up.
    /// - Returns: The corresponding LLMToken, or nil if not found.
    public func tokenId(for word: String) -> LLMToken? {
        let tokens = try? tokenize(text: word, addBos: false, parseSpecial: true)
        return tokens?.first
    }
}

// MARK: - Sampler chain

/// Configuration wrapper for a llama.cpp sampler chain.
public struct LLMSampler {
    public var temperature: Float = 0.7
    public var topK: Int32 = 40
    public var topP: Float = 0.9
    public var repeatPenalty: Float = 1.1

    public init(
        temperature: Float = 0.7,
        topK: Int32 = 40,
        topP: Float = 0.9,
        repeatPenalty: Float = 1.1
    ) {
        self.temperature = temperature
        self.topK = topK
        self.topP = topP
        self.repeatPenalty = repeatPenalty
    }
}

/// Owns a llama.cpp sampler chain built from `SamplingOptions`.
public final class LLMSamplerChain {
    private let pointer: UnsafeMutablePointer<llama_sampler>

    public init?(nVocab: Int, options: SamplingOptions) {
        let params = llama_sampler_chain_default_params()
        guard let chain = llama_sampler_chain_init(params) else { return nil }

        if options.repeatPenalty != 1.0 && options.repeatLastN > 0 && options.repeatPenalty > 0 {
            if let penalties = llama_sampler_init_penalties(
                Int32(nVocab),
                options.repeatLastN,
                options.repeatPenalty,
                0.0,
                0.0
            ) {
                llama_sampler_chain_add(chain, penalties)
            }
        }

        if options.temperature <= 0.01 {
            if let greedy = llama_sampler_init_greedy() {
                llama_sampler_chain_add(chain, greedy)
            }
        } else {
            if options.topK > 0, let topK = llama_sampler_init_top_k(options.topK) {
                llama_sampler_chain_add(chain, topK)
            }
            if options.topP > 0 && options.topP < 1.0, let topP = llama_sampler_init_top_p(options.topP, 1) {
                llama_sampler_chain_add(chain, topP)
            }
            if options.minP > 0 && options.minP < 1.0, let minP = llama_sampler_init_min_p(options.minP, 1) {
                llama_sampler_chain_add(chain, minP)
            }
            if let temperature = llama_sampler_init_temp(options.temperature) {
                llama_sampler_chain_add(chain, temperature)
            }
            let seed = options.seed == 0 ? UInt32.random(in: 1...UInt32.max) : options.seed
            if let dist = llama_sampler_init_dist(seed) {
                llama_sampler_chain_add(chain, dist)
            }
        }

        self.pointer = chain
    }

    deinit {
        llama_sampler_free(pointer)
    }

    /// Sample the next token from the logits produced by the most recent decode.
    public func sample(context: LLMContext) -> LLMToken {
        llama_sampler_sample(pointer, context.pointer, -1)
    }
}

// MARK: - Errors

/// Errors thrown by the LlamaCppWrapper.
public enum LlamaError: Error, LocalizedError {
    case modelLoadFailed(path: String)
    case contextCreationFailed
    case tokenizationFailed
    case detokenizationFailed
    case decodeFailed(code: Int)

    public var errorDescription: String? {
        switch self {
        case .modelLoadFailed(let path):
            return "Failed to load model from \(path)"
        case .contextCreationFailed:
            return "Failed to create llama context"
        case .tokenizationFailed:
            return "Failed to tokenize text"
        case .detokenizationFailed:
            return "Failed to detokenize tokens"
        case .decodeFailed(let code):
            return "Failed to decode/encode tokens (code: \(code))"
        }
    }
}
