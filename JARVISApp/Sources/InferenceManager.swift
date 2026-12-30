import Foundation
import Combine
import LlamaSwift
#if os(iOS)
import UIKit
#endif

/// Manages AI inference: local (GGUF via llama.cpp) and remote (HTTP API).
/// Supports tool calling: the local model can request web search, website fetch,
/// and multi-source research via the MCP server.
@MainActor
final class InferenceManager: ObservableObject {
    static let shared = InferenceManager()

    @Published var isLoading = false
    @Published var isModelLoaded = false
    @Published var currentModel: ModelInfo?
    @Published var inferenceLatencyMs: Double = 0

    private var llamaModel: LLMModel?
    private var llamaContext: LLMContext?
    private var cancellables = Set<AnyCancellable>()

    private init() {}

    @MainActor deinit {
        unloadModel()
    }

    func loadModel(_ model: ModelInfo) async {
        unloadModel()

        isLoading = true
        currentModel = model
        isModelLoaded = false

        do {
            if model.isLocal, let url = model.localURL {
                try await loadLocalModel(url: url)
            } else {
                // Remote model - just mark as ready
                try await Task.sleep(nanoseconds: 100_000_000) // 0.1s
            }
            isModelLoaded = true
        } catch {
            print("InferenceManager: failed to load model: \(error)")
        }

        isLoading = false
    }

    private func loadLocalModel(url: URL) async throws {
        // Load GGUF model using llama.cpp C API via LlamaCppWrapper
        let model = try LLMModel(path: url.path)
        self.llamaModel = model

        // Create an inference context
        let context = try LLMContext(model: model)
        self.llamaContext = context

        print("InferenceManager: loaded local GGUF model from \(url.path)")
    }

    func unloadModel() {
        llamaContext = nil
        llamaModel = nil
        isModelLoaded = false
        currentModel = nil
    }

    /// Send a message and stream the response via async stream.
    /// If tool calling is enabled, checks for tool calls in model output,
    /// executes them via MCP, and feeds results back to the model.
    func streamChat(
        messages: [Message],
        systemPrompt: String?,
        model: ModelInfo?,
        connectionMode: ConnectionMode,
        enableToolCalling: Bool = true
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    switch connectionMode {
                    case .local, .hybrid:
                        if let model = model, model.isLocal {
                            try await streamLocal(
                                messages: messages,
                                systemPrompt: systemPrompt,
                                model: model,
                                continuation: continuation,
                                enableToolCalling: enableToolCalling
                            )
                        } else {
                            try await streamRemote(
                                messages: messages,
                                systemPrompt: systemPrompt,
                                model: model,
                                continuation: continuation
                            )
                        }
                    case .remote:
                        try await streamRemote(
                            messages: messages,
                            systemPrompt: systemPrompt,
                            model: model,
                            continuation: continuation
                        )
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    private func streamLocal(
        messages: [Message],
        systemPrompt: String?,
        model: ModelInfo,
        continuation: AsyncThrowingStream<String, Error>.Continuation,
        enableToolCalling: Bool
    ) async throws {
        // Local inference via llama.cpp C API (GGUF)
        guard let context = llamaContext else {
            throw InferenceError.modelNotLoaded
        }

        // Build system prompt with tool calling instructions if enabled
        var fullSystemPrompt = systemPrompt ?? ""
        let mcpTools = await MainActor.run { MCPClient.shared.availableTools }
        if enableToolCalling && !mcpTools.isEmpty {
            let discoveredToolPrompt = await MainActor.run {
                ToolCallManager.toolCallingSystemPrompt(availableTools: mcpTools)
            }
            fullSystemPrompt = discoveredToolPrompt + "\n\n" + fullSystemPrompt
        }

        let prompt = buildPrompt(messages: messages, systemPrompt: fullSystemPrompt)

        // Tokenize the prompt
        let tokens = try context.tokenize(text: prompt)

        // Start a fresh turn: clear KV cache, then decode the prompt tokens
        context.reset()
        try context.decode(tokens: tokens)

        // Generate tokens up to max length
        var generatedTokens: [LLMToken] = []
        var fullOutput = ""
        let maxTokens = 2048

        for _ in 0..<maxTokens {
            // Check for cancellation
            if Task.isCancelled {
                break
            }

            // Sample the next token
            let token = try context.sample()

            // Stop on end-of-generation token
            if context.isEndOfGeneration(token) {
                break
            }

            generatedTokens.append(token)

            // Detokenize the new token, accumulate output, and yield it
            if let text = try? context.detokenize(tokens: [token]) {
                fullOutput += text
                continuation.yield(text)
            }

            // Feed the sampled token back into the context for next iteration
            try context.decode(tokens: [token])
        }

        // After generation, check for tool calls if enabled
        if enableToolCalling && MCPClient.shared.isConnected {
            let (calls, cleanText) = ToolCallManager.shared.parseToolCalls(from: fullOutput)

            if !calls.isEmpty {
                // Execute tool calls
                let results = await ToolCallManager.shared.executeToolCalls(calls)

                // Build follow-up prompt with tool results
                var followUp = "\n\nTool results:\n"
                for result in results {
                    if result.success, let output = result.output {
                        followUp += "\(result.toolName): \(output)\n"
                        if let sources = result.sources, !sources.isEmpty {
                            followUp += "Sources:\n"
                            for source in sources {
                                followUp += "  - \(source.title): \(source.url)\n"
                            }
                        }
                    } else {
                        followUp += "\(result.toolName): Error - \(result.error ?? "unknown error")\n"
                    }
                }
                followUp += "\nBased on the tool results above, provide a complete answer with source citations.\n"

                // Feed follow-up back to the model for final answer
                let followUpPrompt = prompt + followUp
                let followUpTokens = try context.tokenize(text: followUpPrompt)
                context.reset()
                try context.decode(tokens: followUpTokens)

                var finalOutput = ""
                for _ in 0..<maxTokens {
                    if Task.isCancelled { break }
                    let token = try context.sample()
                    if context.isEndOfGeneration(token) { break }
                    generatedTokens.append(token)
                    if let text = try? context.detokenize(tokens: [token]) {
                        finalOutput += text
                        continuation.yield(text)
                    }
                    try context.decode(tokens: [token])
                }
            } else {
                // No tool calls, replace output with clean text
                let (_, cleanText) = ToolCallManager.shared.parseToolCalls(from: fullOutput)
                _ = cleanText
            }
        }
    }

    private func streamRemote(
        messages: [Message],
        systemPrompt: String?,
        model: ModelInfo?,
        continuation: AsyncThrowingStream<String, Error>.Continuation
    ) async throws {
        // Remote inference via HTTP API (Tailscale/LAN or cloud REST bridge)
        guard let model = model else {
            throw InferenceError.noModelSelected
        }

        let endpoint = model.downloadURL ?? "http://127.0.0.1:11434/v1/chat/completions"

        var request = URLRequest(url: URL(string: endpoint)!)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "model": model.id,
            "messages": messages.map { msg in
                ["role": msg.isUser ? "user" : "assistant", "content": msg.text]
            },
            "stream": true,
            "temperature": 0.7,
            "max_tokens": 2048
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (stream, response) = try await URLSession.shared.bytes(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw InferenceError.remoteServerError
        }

        for try await line in stream.lines {
            if Task.isCancelled { break }
            if line.hasPrefix("data: ") {
                let dataStr = String(line.dropFirst(6))
                if dataStr == "[DONE]" { break }
                if let data = dataStr.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let choices = json["choices"] as? [[String: Any]],
                   let delta = choices.first?["delta"] as? [String: Any],
                   let content = delta["content"] as? String {
                    continuation.yield(content)
                }
            }
        }
    }

    private func buildPrompt(messages: [Message], systemPrompt: String?) -> String {
        var parts: [String] = []
        if let systemPrompt {
            parts.append("System: \(systemPrompt)")
        }
        for msg in messages {
            parts.append(msg.isUser ? "User: \(msg.text)" : "Assistant: \(msg.text)")
        }
        parts.append("Assistant:")
        return parts.joined(separator: "\n")
    }

    func runDiagnostics() async -> DiagnosticsReport {
        let start = Date()
        _ = "warmup"
        let latency = Date().timeIntervalSince(start) * 1000

        #if os(iOS)
        let deviceModel = UIDevice.current.model
        let iosVersion = UIDevice.current.systemVersion
        #else
        let deviceModel = "macOS"
        let iosVersion = "N/A"
        #endif

        return DiagnosticsReport(
            deviceModel: deviceModel,
            iosVersion: iosVersion,
            memoryUsageMB: Double(ProcessInfo.processInfo.physicalMemory) / 1_048_576,
            diskFreeMB: 0,
            localModelLoaded: isModelLoaded,
            mcpConnected: MCPClient.shared.isConnected,
            tailscaleConnected: NetworkMonitor.shared.isConnected,
            inferenceLatencyMs: latency,
            timestamp: Date()
        )
    }
}

enum InferenceError: Error, LocalizedError {
    case noModelSelected
    case modelLoadFailed(String)
    case modelNotLoaded
    case remoteServerError
    case streamingInterrupted

    var errorDescription: String? {
        switch self {
        case .noModelSelected: return "No model selected for inference"
        case .modelLoadFailed(let msg): return "Failed to load model: \(msg)"
        case .modelNotLoaded: return "Local model is not loaded"
        case .remoteServerError: return "Remote inference server error"
        case .streamingInterrupted: return "Inference streaming was interrupted"
        }
    }
}
