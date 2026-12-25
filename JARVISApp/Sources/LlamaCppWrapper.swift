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
        var params = llama_model_default_params()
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
        var tokens = [LLMToken](repeating: 0, count: text.utf8.count + 4)
        let count = cText.withUnsafeBufferPointer { ptr in
            llama_tokenize(vocab, ptr.baseAddress!, Int32(ptr.count), &tokens, Int32(tokens.count), addBos, false)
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
        var text = [CChar](repeating: 0, count: tokens.count * 4 + 1)
        let count = tokens.withUnsafeBufferPointer { ptr in
            llama_detokenize(vocab, ptr.baseAddress!, Int32(tokens.count), &text, Int32(text.count), false, false)
        }
        if count < 0 {
            throw LlamaError.detokenizationFailed
        }
        return String(cString: text)
    }

    // MARK: - Encoding (prompt evaluation)

    /// Encode (evaluate) a batch of tokens through the model.
    /// - Parameter tokens: The tokens to evaluate.
    /// - Throws: LlamaError if encoding fails.
    public func encode(tokens: [LLMToken]) throws {
        var batch = llama_batch_ext_init(Int32(tokens.count), 0, 1)
        defer { llama_batch_ext_free(&batch) }

        for (i, token) in tokens.enumerated() {
            batch.token[i] = token
            batch.pos[i] = Int32(i)
            batch.seq_id[i] = Int32(0)
            batch.n_seq_id[i] = 1
            batch.logits[i] = (i == tokens.count - 1) ? 1 : 0
        }
        batch.n_tokens = Int32(tokens.count)

        let result = llama_encode(pointer, batch)
        if result != 0 {
            throw LlamaError.decodeFailed(code: Int(result))
        }
    }

    // MARK: - Sampling (greedy / argmax)

    /// Sample the next token using greedy argmax sampling.
    /// - Returns: The sampled LLMToken.
    /// - Throws: LlamaError if sampling fails.
    public func sample() throws -> LLMToken {
        guard let logits = llama_get_logits(pointer) else {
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
        var bytes = self.utf8CString
        // utf8CString already includes a null terminator
        return bytes
    }
}

// MARK: - C function declarations (imported from the "llama" module)

/// These functions are imported from the llama.cpp C module via
// @_exported @preconcurrency import llama in LlamaSwift.
// They are declared here for documentation purposes; the actual
// implementations are provided by the llama binary target.
//
//   public func llama_model_load_from_file(_ path: UnsafePointer<CChar>, _ params: llama_model_params) -> OpaquePointer?
//   public func llama_model_free(_ model: OpaquePointer)
//   public func llama_init_from_model(_ model: OpaquePointer, _ params: llama_context_params) -> OpaquePointer?
//   public func llama_free(_ ctx: OpaquePointer)
//   public func llama_model_default_params() -> llama_model_params
//   public func llama_context_default_params() -> llama_context_params
//   public func llama_model_get_vocab(_ model: OpaquePointer) -> OpaquePointer?
//   public func llama_tokenize(_ vocab: OpaquePointer, _ text: UnsafePointer<CChar>, _ text_len: Int32, _ tokens: UnsafeMutablePointer<llama_token>, _ n_tokens_max: Int32, _ add_special: Bool, _ parse_special: Bool) -> Int32
//   public func llama_detokenize(_ vocab: OpaquePointer, _ tokens: UnsafePointer<llama_token>, _ n_tokens: Int32, _ text: UnsafeMutablePointer<CChar>, _ text_len_max: Int32, _ remove_special: Bool, _ unparse_special: Bool) -> Int32
//   public func llama_encode(_ ctx: OpaquePointer, _ batch: llama_batch_ext) -> Int32
//   public func llama_batch_ext_init(_ n_tokens: Int32, _ embd: Int32, _ n_seq_max: Int32) -> llama_batch_ext
//   public func llama_batch_ext_free(_ batch: UnsafeMutablePointer<llama_batch_ext>)
//   public func llama_get_logits(_ ctx: OpaquePointer) -> UnsafeMutablePointer<Float>?
//   public func llama_vocab_n_tokens(_ vocab: OpaquePointer) -> Int32
//   public func llama_vocab_bos(_ vocab: OpaquePointer) -> LLMToken
//   public func llama_vocab_eos(_ vocab: OpaquePointer) -> LLMToken
