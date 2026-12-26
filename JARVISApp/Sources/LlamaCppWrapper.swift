//
//  LlamaCppWrapper.swift
//  JARVISApp
//
//  Swift wrapper around the llama.cpp C API (v1.2.0 / b13368) for real local GGUF inference.
//  Provides LLMModel, LLMContext, LLMSampler, and LLMToken types that wrap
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

// MARK: - LLMModel

/// Wrapper around a loaded llama.cpp model (llama_model *).
///
/// The model is loaded from a GGUF file and owns the underlying
/// llama_model pointer. It is freed on deinit.
public final class LLMModel {
    /// The underlying llama_model pointer (opaque C pointer).
    public let pointer: OpaquePointer

    /// Create a model by loading a GGUF file from the given path.
    /// - Parameter path: Filesystem path to a .gguf model file.
    /// - Throws: LlamaError if the model cannot be loaded.
    public init(path: String) throws {
        let params = llama_model_default_params()
        guard let model = llama_model_load_from_file(path, params) else {
            throw LlamaError.modelLoadFailed(path: path)
        }
        self.pointer = model
    }

    deinit {
        llama_model_free(pointer)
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
    /// Next KV-cache position to use when decoding tokens.
    private var nextPosition: llama_pos = 0

    /// Create an inference context from a model.
    /// - Parameters:
    ///   - model: The loaded LLMModel.
    ///   - nCtx: Context window size in tokens (default: 4096).
    /// - Throws: LlamaError if the context cannot be created.
    public init(model: LLMModel, nCtx: UInt32 = 4096) throws {
        var params = llama_context_default_params()
        params.n_ctx = nCtx

        guard let context = llama_init_from_model(model.pointer, params) else {
            throw LlamaError.contextCreationFailed
        }
        self.pointer = context
        self.model = model
        self.vocab = llama_model_get_vocab(model.pointer)
    }

    deinit {
        llama_free(pointer)
    }

    // MARK: - Tokenization

    /// Tokenize a text string into llama_token values.
    /// - Parameters:
    ///   - text: The text to tokenize.
    ///   - addBos: Whether to prepend the BOS token (default: true).
    /// - Returns: An array of LLMToken values.
    /// - Throws: LlamaError if tokenization fails.
    public func tokenize(text: String, addBos: Bool = true) throws -> [LLMToken] {
        let cText = text.nulTerminatedUTF8
        var tokens = [LLMToken](repeating: 0, count: max(16, text.utf8.count + 4))
        var count = cText.withUnsafeBufferPointer { ptr in
            llama_tokenize(vocab, ptr.baseAddress!, Int32(ptr.count), &tokens, Int32(tokens.count), addBos, false)
        }
        if count < 0 {
            // llama_tokenize returns the negative of the required capacity.
            let needed = Int(-count)
            guard needed > 0 else { throw LlamaError.tokenizationFailed }
            tokens = [LLMToken](repeating: 0, count: needed)
            count = cText.withUnsafeBufferPointer { ptr in
                llama_tokenize(vocab, ptr.baseAddress!, Int32(ptr.count), &tokens, Int32(tokens.count), addBos, false)
            }
        }
        if count < 0 {
            throw LlamaError.tokenizationFailed
        }
        return Array(tokens[0..<Int(count)])
    }

    /// Detokenize an array of tokens back into a text string.
    /// - Parameters:
    ///   - tokens: The tokens to detokenize.
    ///   - addBos: Whether to include the BOS token text (default: false).
    /// - Returns: The detokenized text string.
    /// - Throws: LlamaError if detokenization fails.
    public func detokenize(tokens: [LLMToken], addBos: Bool = false) throws -> String {
        guard !tokens.isEmpty else { return "" }
        var text = [CChar](repeating: 0, count: max(16, tokens.count * 4 + 1))
        var count = tokens.withUnsafeBufferPointer { ptr in
            llama_detokenize(vocab, ptr.baseAddress!, Int32(tokens.count), &text, Int32(text.count), false, false)
        }
        if count < 0 {
            // llama_detokenize returns the negative of the required capacity.
            let needed = Int(-count)
            guard needed > 0 else { throw LlamaError.detokenizationFailed }
            text = [CChar](repeating: 0, count: needed)
            count = tokens.withUnsafeBufferPointer { ptr in
                llama_detokenize(vocab, ptr.baseAddress!, Int32(tokens.count), &text, Int32(text.count), false, false)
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
        if let mem = llama_get_memory(pointer) {
            llama_memory_clear(mem, true)
        }
        nextPosition = 0
    }

    /// Evaluate (decode) a batch of tokens through the model using the
    /// b13368 extended-batch API (llama_process + llama_batch_ext_*).
    /// Positions are tracked sequentially in `nextPosition`.
    /// - Parameter tokens: The tokens to evaluate.
    /// - Throws: LlamaError if decoding fails.
    public func decode(tokens: [LLMToken]) throws {
        guard !tokens.isEmpty else { return }
        guard let batch = llama_batch_ext_init(pointer) else {
            throw LlamaError.decodeFailed(code: -1)
        }
        defer { llama_batch_ext_free(batch) }

        for (i, token) in tokens.enumerated() {
            let idx = llama_batch_ext_add_token(batch, 0, token)
            if idx < 0 {
                throw LlamaError.decodeFailed(code: Int(idx))
            }
            var pos: llama_pos = nextPosition + llama_pos(i)
            if !llama_batch_ext_set_pos(batch, idx, &pos) {
                throw LlamaError.decodeFailed(code: -1)
            }
        }
        let lastIdx = Int32(tokens.count - 1)
        _ = llama_batch_ext_set_output_logits(batch, lastIdx, true)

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

    // MARK: - Sampling (greedy / argmax)

    /// Sample the next token using greedy argmax sampling.
    /// - Returns: The sampled LLMToken.
    /// - Throws: LlamaError if sampling fails.
    public func sample() throws -> LLMToken {
        guard let logits = llama_get_logits_ith(pointer, -1) else {
            throw LlamaError.decodeFailed(code: -1)
        }
        let nVocab = Int(llama_vocab_n_tokens(vocab))
        var bestToken: LLMToken = 0
        var bestLogit: Float = -Float.greatestFiniteMagnitude
        for i in 0..<nVocab {
            let logit = logits[i]
            if logit > bestLogit {
                bestLogit = logit
                bestToken = LLMToken(i)
            }
        }
        return bestToken
    }

    /// Get the vocabulary ID for a word/token string.
    /// - Parameter word: The text to look up.
    /// - Returns: The corresponding LLMToken, or nil if not found.
    public func tokenId(for word: String) -> LLMToken? {
        let tokens = try? tokenize(text: word, addBos: false)
        return tokens?.first
    }
}

// MARK: - LLMSampler

/// Sampler configuration for token generation.
///
/// Wraps llama.cpp sampling parameters. Provides basic temperature,
/// top-k, and top-p sampling controls.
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

// MARK: - String helper

private extension String {
    /// The UTF-8 bytes of the string with a null terminator.
    var nulTerminatedUTF8: [CChar] {
        Array(self.utf8CString)
    }
}

// MARK: - C API reference (imported from the "llama" module)

// These declarations document the llama.cpp b13368 C API used above. The
// actual symbols come from the llama-cpp XCFramework through LlamaSwift.
//
//   llama_model_default_params() -> llama_model_params
//   llama_model_load_from_file(path: UnsafePointer<CChar>, params: llama_model_params) -> OpaquePointer?
//   llama_model_free(model: OpaquePointer)
//   llama_context_default_params() -> llama_context_params
//   llama_init_from_model(model: OpaquePointer, params: llama_context_params) -> OpaquePointer?
//   llama_free(ctx: OpaquePointer)
//   llama_model_get_vocab(model: OpaquePointer) -> OpaquePointer?
//   llama_tokenize(vocab, text, text_len, tokens, n_tokens_max, add_special, parse_special) -> Int32
//   llama_detokenize(vocab, tokens, n_tokens, text, text_len_max, remove_special, unparse_special) -> Int32
//   llama_batch_ext_init(ctx: OpaquePointer) -> OpaquePointer?
//   llama_batch_ext_free(batch: OpaquePointer)
//   llama_batch_ext_add_token(batch, seq_id, id) -> Int32
//   llama_batch_ext_set_pos(batch, idx, pos) -> Bool
//   llama_batch_ext_set_output_logits(batch, idx, value) -> Bool
//   llama_process(ctx, LLAMA_PROCESS_TYPE_DECODE, batch) -> Int32
//   llama_get_logits_ith(ctx, i) -> UnsafeMutablePointer<Float>?
//   llama_get_memory(ctx) -> llama_memory_t
//   llama_memory_clear(mem, data: Bool)
//   llama_vocab_n_tokens(vocab) -> Int32
//   llama_vocab_is_eog(vocab, token) -> Bool
//   llama_vocab_eos(vocab) -> llama_token
