//
//  LLMWrapper.swift
//  JARVISApp
//
//  Swift wrapper around the llama.cpp C API (b13368) shared by LlamaEngine,
//  SpeculativeDecoder and InferenceEngine. Provides LLMModel, LLMContext and
//  LLMSamplerChain plus configuration structs used by the advanced engine.
//

import Foundation
import LlamaSwift

// MARK: - Typealiases

/// A llama.cpp token ID.
public typealias LLMToken = Int32

// MARK: - Cache types

/// Swift-friendly representation of KV-cache element types.
public enum llama_cache_type: Sendable {
    case f16, q8_0, q4_0, q4_1, q5_0, q5_1
}

public let LLAMA_CACHE_TYPE_F16: llama_cache_type = .f16
public let LLAMA_CACHE_TYPE_Q8_0: llama_cache_type = .q8_0
public let LLAMA_CACHE_TYPE_Q4_0: llama_cache_type = .q4_0
public let LLAMA_CACHE_TYPE_Q4_1: llama_cache_type = .q4_1
public let LLAMA_CACHE_TYPE_Q5_0: llama_cache_type = .q5_0
public let LLAMA_CACHE_TYPE_Q5_1: llama_cache_type = .q5_1

extension llama_cache_type {
    var ggmlType: ggml_type {
        switch self {
        case .f16: return GGML_TYPE_F16
        case .q8_0: return GGML_TYPE_Q8_0
        case .q4_0: return GGML_TYPE_Q4_0
        case .q4_1: return GGML_TYPE_Q4_1
        case .q5_0: return GGML_TYPE_Q5_0
        case .q5_1: return GGML_TYPE_Q5_1
        }
    }
}

// MARK: - Model parameters

/// Configuration used when loading a GGUF model.
public struct LLMModelParams: Sendable {
    public var nGpuLayers: Int
    public var useMmap: Bool
    public var useMlock: Bool

    public init(nGpuLayers: Int = -1, useMmap: Bool = true, useMlock: Bool = false) {
        self.nGpuLayers = nGpuLayers
        self.useMmap = useMmap
        self.useMlock = useMlock
    }

    public static let `default` = LLMModelParams()
}

/// Configuration used when creating an inference context.
public struct LLMContextParams: Sendable {
    public var nCtx: Int
    public var nThreads: Int
    public var nBatch: Int
    public var nUBatch: Int
    public var flashAttn: Bool
    public var cacheTypeK: llama_cache_type
    public var cacheTypeV: llama_cache_type
    public var ropeFreqBase: Float
    public var ropeScale: Float
    public var yarnExtFactor: Float
    public var yarnAttnScale: Float
    public var yarnBetaFast: Float
    public var yarnBetaSlow: Float

    public init(
        nCtx: Int = 4096,
        nThreads: Int = 4,
        nBatch: Int = 512,
        nUBatch: Int = 512,
        flashAttn: Bool = true,
        cacheTypeK: llama_cache_type = .f16,
        cacheTypeV: llama_cache_type = .f16,
        ropeFreqBase: Float = 0,
        ropeScale: Float = 1.0,
        yarnExtFactor: Float = 0,
        yarnAttnScale: Float = 1.0,
        yarnBetaFast: Float = 32.0,
        yarnBetaSlow: Float = 1.0
    ) {
        self.nCtx = nCtx
        self.nThreads = nThreads
        self.nBatch = nBatch
        self.nUBatch = nUBatch
        self.flashAttn = flashAttn
        self.cacheTypeK = cacheTypeK
        self.cacheTypeV = cacheTypeV
        self.ropeFreqBase = ropeFreqBase
        self.ropeScale = ropeScale
        self.yarnExtFactor = yarnExtFactor
        self.yarnAttnScale = yarnAttnScale
        self.yarnBetaFast = yarnBetaFast
        self.yarnBetaSlow = yarnBetaSlow
    }

    public static let `default` = LLMContextParams()
}

// MARK: - Model metadata

/// Metadata read from a GGUF model.
public struct LLMModelMetadata: Sendable, Equatable {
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

// MARK: - LLMModel

/// Wrapper around a loaded llama.cpp model (llama_model *).
public final class LLMModel {
    public let pointer: OpaquePointer
    public let metadata: LLMModelMetadata

    public init(path: String, params: LLMModelParams) throws {
        var cParams = llama_model_default_params()
        let gpuSupported = llama_supports_gpu_offload()
        let layers = gpuSupported && params.nGpuLayers != 0 ? params.nGpuLayers : 0
        cParams.n_gpu_layers = Int32(layers)
        // Note: use_mmap and use_mlock may not be exposed in all LlamaSwift versions
        // They are set via the C API directly if available
        #if canImport(LlamaSwift) && LLAMA_SWIFT_HAS_MMAP_MLOCK
        cParams.use_mmap = params.useMmap
        cParams.use_mlock = params.useMlock
        #endif

        guard let model = llama_model_load_from_file(path, cParams) else {
            throw LlamaError.modelLoadFailed(path: path)
        }
        self.pointer = model
        self.metadata = Self.buildMetadata(pointer: model, path: path)
    }

    public convenience init(path: String, gpuLayers: Int = -1) throws {
        try self.init(path: path, params: LLMModelParams(nGpuLayers: gpuLayers))
    }

    deinit {
        llama_model_free(pointer)
    }

    // MARK: Metadata helpers

    private static func buildMetadata(pointer: OpaquePointer, path: String) -> LLMModelMetadata {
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

        return LLMModelMetadata(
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

    private static let thinkOpen = "\u{3C}think\u{3E}"
    private static let thinkClose = "\u{3C}/think\u{3E}"

    private static func formatQwen35(messages: [ChatMessage], addGenerationPrompt: Bool, enableThinking: Bool) -> String {
        let trimmed = messages.map { message in
            ChatMessage(role: message.role, content: message.content.trimmingCharacters(in: .whitespacesAndNewlines))
        }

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
public final class LLMContext {
    public let pointer: OpaquePointer
    public let model: LLMModel
    public let vocab: OpaquePointer
    public let contextLength: Int
    public let threads: Int
    private var nextPosition: llama_pos = 0

    public init(model: LLMModel, params: LLMContextParams) throws {
        let trainCtx = Int(llama_model_n_ctx_train(model.pointer))
        var effective = max(512, params.nCtx)
        if trainCtx > 0 {
            effective = min(effective, trainCtx)
        }

        var cParams = llama_context_default_params()
        cParams.n_ctx = UInt32(effective)
        let batch = UInt32(max(32, min(effective, params.nBatch)))
        cParams.n_batch = batch
        cParams.n_ubatch = UInt32(max(32, min(effective, params.nUBatch)))
        cParams.n_seq_max = 1
        let threadCount = max(1, params.nThreads)
        cParams.n_threads = Int32(threadCount)
        cParams.n_threads_batch = Int32(threadCount)
        cParams.offload_kqv = true
        cParams.flash_attn_type = params.flashAttn ? LLAMA_FLASH_ATTN_TYPE_AUTO : LLAMA_FLASH_ATTN_TYPE_DISABLED
        cParams.no_perf = false
        cParams.type_k = params.cacheTypeK.ggmlType
        cParams.type_v = params.cacheTypeV.ggmlType
        if params.ropeFreqBase > 0 {
            cParams.rope_freq_base = params.ropeFreqBase
        }
        if params.ropeScale != 1.0 {
            cParams.rope_freq_scale = params.ropeScale
        }
        if params.yarnExtFactor > 0 {
            cParams.yarn_ext_factor = params.yarnExtFactor
            // Note: yarn_attn_scale may not be exposed in all LlamaSwift versions
            #if canImport(LlamaSwift) && LLAMA_SWIFT_HAS_YARN_ATTN_SCALE
            cParams.yarn_attn_scale = params.yarnAttnScale
            #endif
            cParams.yarn_beta_fast = params.yarnBetaFast
            cParams.yarn_beta_slow = params.yarnBetaSlow
        }

        guard let vocabPointer = llama_model_get_vocab(model.pointer) else {
            throw LlamaError.contextCreationFailed
        }
        guard let context = llama_init_from_model(model.pointer, cParams) else {
            throw LlamaError.contextCreationFailed
        }

        self.pointer = context
        self.model = model
        self.vocab = vocabPointer
        self.contextLength = effective
        self.threads = threadCount
    }

    public convenience init(
        model: LLMModel,
        nCtx: Int = 4096,
        threads: Int = 4,
        batchSize: Int = 512,
        useFlashAttention: Bool = true
    ) throws {
        try self.init(
            model: model,
            params: LLMContextParams(
                nCtx: nCtx,
                nThreads: threads,
                nBatch: batchSize,
                nUBatch: batchSize,
                flashAttn: useFlashAttention
            )
        )
    }

    deinit {
        llama_free(pointer)
    }

    // MARK: - Tokenization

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

    // MARK: - Decoding

    public func reset() {
        if let memory = llama_get_memory(pointer) {
            llama_memory_clear(memory, true)
        }
        nextPosition = 0
    }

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

    public func isEndOfGeneration(_ token: LLMToken) -> Bool {
        llama_vocab_is_eog(vocab, token)
    }

    public func encode(tokens: [LLMToken]) throws {
        try decode(tokens: tokens)
    }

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

    public func tokenId(for word: String) -> LLMToken? {
        let tokens = try? tokenize(text: word, addBos: false, parseSpecial: true)
        return tokens?.first
    }
}

// MARK: - Sampler chain

/// Owns a llama.cpp sampler chain built from `SamplingOptions`.
public final class LLMSamplerChain {
    private let pointer: UnsafeMutablePointer<llama_sampler>

    public init?(nVocab: Int, options: SamplingOptions) {
        let params = llama_sampler_chain_default_params()
        guard let chain = llama_sampler_chain_init(params) else { return nil }

        if options.repeatPenalty != 1.0 && options.repeatLastN > 0 && options.repeatPenalty > 0 {
            if let penalties = llama_sampler_init_penalties(
                Int32(nVocab),
                Int32(options.repeatLastN),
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
            let seed = options.seed == 0 ? UInt64.random(in: 1...UInt64(UInt32.max)) : options.seed
            if let dist = llama_sampler_init_dist(UInt32(truncatingIfNeeded: seed)) {
                llama_sampler_chain_add(chain, dist)
            }
        }

        self.pointer = chain
    }

    deinit {
        llama_sampler_free(pointer)
    }

    public func sample(context: LLMContext) -> LLMToken {
        llama_sampler_sample(pointer, context.pointer, -1)
    }
}

// MARK: - Errors

/// Errors thrown by the llama.cpp wrapper.
public enum LlamaError: Error, LocalizedError, Sendable {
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
