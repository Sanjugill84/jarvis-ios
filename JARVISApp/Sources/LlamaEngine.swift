import Foundation
import LlamaSwift

/// Llama.cpp engine wrapper for JARVIS
@MainActor
final class LlamaEngine: ObservableObject {
    @Published var isLoaded = false
    @Published var loadProgress: Double = 0
    @Published var error: String?

    private var llama: LlamaSwift?

    init() {}

    func loadModel(at path: String, contextLength: Int = 4096, gpuLayers: Int = -1) async throws {
        loadProgress = 0
        error = nil

        do {
            let params = LlamaModelParams(
                nCtx: contextLength,
                nGpuLayers: gpuLayers,
                useMMap: true,
                useMLock: false
            )

            llama = try LlamaSwift(modelPath: path, params: params)
            
            loadProgress = 1.0
            isLoaded = true
        } catch {
            self.error = error.localizedDescription
            isLoaded = false
            throw error
        }
    }

    func unloadModel() {
        llama = nil
        isLoaded = false
        loadProgress = 0
    }

    func streamCompletion(
        prompt: String,
        maxTokens: Int = 2048,
        temperature: Double = 0.7,
        topP: Double = 0.9
    ) -> AsyncThrowingStream<String, Error> {
        guard let llama = llama else {
            return AsyncThrowingStream { continuation in
                continuation.finish(throwing: LlamaError.notLoaded)
            }
        }

        return AsyncThrowingStream { continuation in
            Task {
                do {
                    let params = LlamaCompletionParams(
                        maxTokens: maxTokens,
                        temperature: temperature,
                        topP: topP
                    )

                    for try await token in llama.completionStream(prompt: prompt, params: params) {
                        continuation.yield(token)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    func getRuntimeInfo() async throws -> RuntimeInfo {
        guard let llama = llama else { throw LlamaError.notLoaded }
        
        let modelInfo = try llama.getModelInfo()
        
        return RuntimeInfo(
            architecture: modelInfo.architecture,
            parameterCount: UInt64(modelInfo.nParams),
            contextLength: modelInfo.nCtx,
            contextTrain: modelInfo.nCtxTrain,
            gpuOffloadSupported: modelInfo.nGpuLayers > 0,
            loadTimeMs: 0, // Would track actual load time
            isQwen35: modelInfo.architecture.lowercased().contains("qwen"),
            tokensPerSecond: nil
        )
    }

    func benchmark(prompt: String, iterations: Int = 5) async throws -> InferenceStats {
        guard let llama = llama else { throw LlamaError.notLoaded }

        var totalTokens = 0
        var totalTime: TimeInterval = 0
        var totalPromptTokens = 0

        for _ in 0..<iterations {
            let start = Date()
            let params = LlamaCompletionParams(maxTokens: 100, temperature: 0.7)
            let result = try await llama.completion(prompt: prompt, params: params)
            let elapsed = Date().timeIntervalSince(start)

            totalTokens += result.tokensGenerated
            totalPromptTokens += result.tokensEvaluated
            totalTime += elapsed
        }

        let avgTokensPerSecond = Double(totalTokens) / totalTime
        let avgLatencyMs = (totalTime / Double(iterations)) * 1000

        return InferenceStats(
            tokensPerSecond: avgTokensPerSecond,
            latencyMs: avgLatencyMs,
            promptTokens: totalPromptTokens / iterations,
            generatedTokens: totalTokens / iterations
        )
    }
}

enum LlamaError: LocalizedError {
    case notLoaded
    case invalidModel
    case inferenceFailed(String)

    var errorDescription: String? {
        switch self {
        case .notLoaded: return "Model not loaded"
        case .invalidModel: return "Invalid model file"
        case .inferenceFailed(let msg): return "Inference failed: \(msg)"
        }
    }
}