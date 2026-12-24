import Foundation
import Combine

/// Manages AI inference: local (GGUF via llama.swift) and remote (HTTP API).
@MainActor
final class InferenceManager: ObservableObject {
    static let shared = InferenceManager()

    @Published var isLoading = false
    @Published var isModelLoaded = false
    @Published var currentModel: ModelInfo?
    @Published var inferenceLatencyMs: Double = 0

    private var llamaModel: AnyObject?  // llama.swift model instance
    private var llamaContext: AnyObject?  // llama.swift context
    private var cancellables = Set<AnyCancellable>()

    private init() {}

    func loadModel(_ model: ModelInfo) async {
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
        // In a real build with llama.swift, we'd load the GGUF model here.
        // llama.swift API would be used to create a model from the GGUF file.
        try await Task.sleep(nanoseconds: 500_000_000) // simulate load time
        print("InferenceManager: loaded local model from \(url.path)")
    }

    func unloadModel() {
        llamaModel = nil
        llamaContext = nil
        isModelLoaded = false
        currentModel = nil
    }

    /// Send a message and stream the response via async stream.
    func streamChat(
        messages: [Message],
        systemPrompt: String?,
        model: ModelInfo?,
        connectionMode: AppState.ConnectionMode
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    switch connectionMode {
                    case .local, .hybrid:
                        if let model = model, model.isLocal {
                            try await streamLocal(messages: messages, systemPrompt: systemPrompt, model: model, continuation: continuation)
                        } else {
                            try await streamRemote(messages: messages, systemPrompt: systemPrompt, model: model, continuation: continuation)
                        }
                    case .remote:
                        try await streamRemote(messages: messages, systemPrompt: systemPrompt, model: model, continuation: continuation)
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
        continuation: AsyncThrowingStream<String, Error>.Continuation
    ) async throws {
        // Local inference via llama.swift (GGUF)
        // This would use the llama.swift API to tokenize and generate tokens.
        let prompt = buildPrompt(messages: messages, systemPrompt: systemPrompt)

        // Simulate token streaming for development
        // In production, this calls llama_context_decode / llama_sample_token in a loop
        let response = "This is a placeholder local inference response. " +
            "On a real build with llama.swift, this would stream tokens from the GGUF model \(model.name)."

        for word in response.split(separator: " ", omittingEmptySubsequences: true) {
            try await Task.sleep(nanoseconds: 50_000_000) // 50ms per word
            continuation.yield(word + " ")
        }
    }

    private func streamRemote(
        messages: [Message],
        systemPrompt: String?,
        model: ModelInfo?,
        continuation: AsyncThrowingStream<String, Error>.Continuation
    ) async throws {
        // Remote inference via HTTP API (Tailscale/LAN or cloud)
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
        _ = "warmup" // placeholder inference
        let latency = Date().timeIntervalSince(start) * 1000

        return DiagnosticsReport(
            deviceModel: UIDevice.current.model,
            iosVersion: UIDevice.current.systemVersion,
            memoryUsageMB: ProcessInfo.processInfo.physicalMemory / 1_048_576,
            diskFreeMB: 0, // would calculate from FileManager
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
    case remoteServerError
    case streamingInterrupted

    var errorDescription: String? {
        switch self {
        case .noModelSelected: return "No model selected for inference"
        case .modelLoadFailed(let msg): return "Failed to load model: \(msg)"
        case .remoteServerError: return "Remote inference server error"
        case .streamingInterrupted: return "Inference streaming was interrupted"
        }
    }
}
