import Foundation
import Combine
import CryptoKit
#if os(iOS)
import UIKit
#endif
#if canImport(Darwin)
import Darwin
#endif

// ModelInfo is defined at top level in InferenceEvents.swift
// LoadedModelSummary is defined at top level in LlamaEngine.swift
public typealias LlamaLoadedModelSummary = LoadedModelSummary

/// Holds back trailing characters that might be the start of a tool-call marker,
/// and suppresses everything from a tool-call marker onward so raw markup never
/// leaks into the visible chat bubble while a tool call is streaming.
struct StreamingToolFilter {
    private static let markers = ["\u{3C}tool_call", "\u{3C}tool:"]
    private var raw = ""
    private(set) var emitted = ""

    mutating func consume(_ delta: String) -> String {
        raw += delta

        var cut = raw.endIndex
        for marker in Self.markers {
            if let range = raw.range(of: marker, options: [.caseInsensitive]), range.lowerBound < cut {
                cut = range.lowerBound
            }
        }

        let prefix = raw[raw.startIndex..<cut]
        let maxMarkerLength = Self.markers.map(\.count).max() ?? 16
        var holdCount = 0
        let tailLength = min(maxMarkerLength - 1, prefix.count)
        if tailLength > 0 {
            for length in stride(from: tailLength, through: 1, by: -1) {
                let suffix = String(prefix.suffix(length)).lowercased()
                if Self.markers.contains(where: { $0.hasPrefix(suffix) }) {
                    holdCount = length
                    break
                }
            }
        }

        var visibleEnd = cut
        if holdCount > 0 {
            visibleEnd = raw.index(visibleEnd, offsetBy: -holdCount)
        }
        guard visibleEnd >= raw.startIndex, visibleEnd <= raw.endIndex else { return "" }

        let visible = String(raw[raw.startIndex..<visibleEnd])
        guard visible.count > emitted.count, visible.hasPrefix(emitted) else { return "" }
        let start = visible.index(visible.startIndex, offsetBy: emitted.count)
        let newText = String(visible[start...])
        emitted = visible
        return newText
    }
}

/// Summary of the currently loaded model in `InferenceManager`.
public struct InferenceLoadedModelSummary: Sendable, Equatable, Codable {
    public let id: String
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
    public let isQwen25: Bool
    public let gpuLayers: Int
    public let threads: Int
    public let batchSize: Int
    public var tokensPerSecond: Double? = nil
    
    
    public var quantization: String? = nil

    /// Convert to ModelInfo for inference calls.
    public func toModelInfo() -> ModelInfo {
        ModelInfo(
            id: id,
            name: name,
            format: ModelInfo.ModelFormat.gguf,
            sizeMB: Double(modelSizeBytes) / (1024 * 1024),
            isLocal: true,
            isLoaded: true,
            localURL: URL(fileURLWithPath: path),
            downloadURL: nil,
            contextLength: contextLength,
            supportsVision: false,
            supportsTools: false,
            supportsReasoning: false,
            quantization: quantization,
            parameterCount: parameterCount,
            architecture: architecture,
            description: description,
            hfRepo: nil,
            sha256: nil
        )
    }

public init(
        id: String,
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
        isQwen25: Bool,
        gpuLayers: Int,
        threads: Int,
        batchSize: Int,
        tokensPerSecond: Double? = nil
    ) {
        self.id = id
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
        self.isQwen25 = isQwen25
        self.gpuLayers = gpuLayers
        self.threads = threads
        self.batchSize = batchSize
        self.tokensPerSecond = tokensPerSecond
    }
    
    /// Create from LlamaEngine's LoadedModelSummary
    public init(from llamaSummary: LlamaLoadedModelSummary, modelId: String? = nil) {
        self.id = modelId ?? llamaSummary.name
        self.path = llamaSummary.path
        self.name = llamaSummary.name
        self.architecture = llamaSummary.architecture
        self.description = llamaSummary.description
        self.contextLength = llamaSummary.contextLength
        self.contextTrain = llamaSummary.contextTrain
        self.parameterCount = llamaSummary.parameterCount
        self.modelSizeBytes = llamaSummary.modelSizeBytes
        self.gpuOffloadSupported = llamaSummary.gpuOffloadSupported
        self.loadTimeMs = llamaSummary.loadTimeMs
        self.isQwen35 = llamaSummary.isQwen35
        self.isQwen25 = llamaSummary.isThinkingEnabled
        self.gpuLayers = llamaSummary.gpuLayers
        self.threads = llamaSummary.threads
        self.batchSize = llamaSummary.batchSize
        self.tokensPerSecond = llamaSummary.tokensPerSecond
    }
}

/// Manages AI inference: local (GGUF via llama.cpp) and remote (JARVIS VM REST / OpenAI SSE).
/// Supports a bounded tool-calling loop for the local model through the connected MCP server.
@MainActor
final class InferenceManager: ObservableObject {
    static let shared = InferenceManager()
    
    public typealias LoadedModel = InferenceLoadedModelSummary
    public typealias ModelFormat = ModelInfo.ModelFormat
    
    // Module-level typealias for AppState compatibility
    public typealias InferenceLoadedModel = InferenceLoadedModelSummary

    @Published var isLoading = false
    @Published var isModelLoaded = false
    @Published var isGenerating = false
    @Published var currentModel: ModelInfo?
    @Published var inferenceLatencyMs: Double = 0
    @Published var runtimeInfo: InferenceLoadedModelSummary?
    @Published var lastStats: GenerationStats?
    @Published var statusMessage: String?
    @Published var lastError: String?

    private var activeTask: Task<Void, Never>?
    private var activeStreamID: UUID?
    private var loadGeneration = 0

    private init() {}

    // MARK: - Model lifecycle

    func loadModel(_ model: ModelInfo) async {
        loadGeneration += 1
        let generation = loadGeneration

        lastError = nil
        isLoading = true
        currentModel = model
        isModelLoaded = false
        statusMessage = model.isLocal ? "Loading \(model.name)…" : "Connecting to JARVIS VM…"

        defer {
            if generation == loadGeneration {
                isLoading = false
            }
        }

        do {
            if model.isLocal {
                guard let url = model.localURL else {
                    throw InferenceError.modelLoadFailed("The local model file is missing.")
                }
                let summary = try await LlamaEngine.shared.load(
                    path: url.path,
                    contextLength: InferenceSettings.shared.contextLength
                )
                guard generation == loadGeneration else { return }
                runtimeInfo = InferenceLoadedModelSummary(from: summary, modelId: model.id)
                isModelLoaded = true
                lastError = nil
                statusMessage = nil
            } else {
                await LlamaEngine.shared.unload()
                guard generation == loadGeneration else { return }
                runtimeInfo = nil
                isModelLoaded = true
                lastError = nil
                statusMessage = nil
            }
        } catch {
            guard generation == loadGeneration else { return }
            isModelLoaded = false
            runtimeInfo = nil
            lastError = "Failed to load \(model.name): \(error.localizedDescription)"
            statusMessage = nil
        }
    }

    func unloadModel() async {
        activeTask?.cancel()
        loadGeneration += 1
        let generation = loadGeneration
        await LlamaEngine.shared.unload()
        guard generation == loadGeneration else { return }
        runtimeInfo = nil
        isModelLoaded = false
        currentModel = nil
        isLoading = false
        isGenerating = false
        statusMessage = nil
        lastError = nil
        lastStats = nil
    }

    func cancelCurrentGeneration() {
        activeTask?.cancel()
    }

    /// Make sure the local engine has a context at least as large as the current setting.
    private func ensureLocalModelLoaded(_ model: ModelInfo) async {
        guard let url = model.localURL else { return }
        let desired = InferenceSettings.shared.contextLength
        if isModelLoaded, currentModel?.id == model.id, let info = runtimeInfo, info.path == url.path {
            let train = info.contextTrain > 0 ? info.contextTrain : desired
            let effective = min(desired, max(train, 512))
            if info.contextLength >= effective {
                return
            }
        }
        await loadModel(model)
    }

    // MARK: - Public streaming APIs

    /// Backwards-compatible text-only stream used by legacy views.
    func streamChat(
        messages: [Message],
        systemPrompt: String?,
        model: ModelInfo?,
        connectionMode: ConnectionMode,
        enableToolCalling: Bool = true
    ) -> AsyncThrowingStream<String, Error> {
        let events = streamEvents(
            messages: messages,
            systemPrompt: systemPrompt,
            model: model,
            connectionMode: connectionMode,
            enableToolCalling: enableToolCalling
        )
        return AsyncThrowingStream<String, Error> { continuation in
            let task = Task {
                do {
                    for try await event in events {
                        if case .delta(let text) = event {
                            continuation.yield(text)
                        }
                    }
                    continuation.finish()
                } catch {
                    if error is CancellationError || Task.isCancelled {
                        continuation.finish()
                    } else {
                        continuation.finish(throwing: error)
                    }
                }
            }
            continuation.onTermination = { @Sendable _ in
                task.cancel()
            }
        }
    }

    /// Rich event stream used by the primary chat UI (deltas, tool cards, stats, status).
    func streamEvents(
        messages: [Message],
        systemPrompt: String?,
        model: ModelInfo?,
        connectionMode: ConnectionMode,
        enableToolCalling: Bool = true
    ) -> AsyncThrowingStream<InferenceEvent, Error> {
        activeTask?.cancel()

        let streamID = UUID()
        activeStreamID = streamID
        isGenerating = true
        statusMessage = nil
        lastError = nil

        let (stream, continuation) = AsyncThrowingStream<InferenceEvent, Error>.makeStream()
        let task = Task { [weak self] in
            guard let self else {
                continuation.finish()
                return
            }
            do {
                try await self.runStream(
                    messages: messages,
                    systemPrompt: systemPrompt,
                    model: model,
                    connectionMode: connectionMode,
                    enableToolCalling: enableToolCalling,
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
            if self.activeStreamID == streamID {
                self.activeTask = nil
                self.isGenerating = false
                self.statusMessage = nil
            }
        }
        activeTask = task
        continuation.onTermination = { @Sendable _ in
            task.cancel()
        }
        return stream
    }

    // MARK: - Stream routing

    private func runStream(
        messages: [Message],
        systemPrompt: String?,
        model: ModelInfo?,
        connectionMode: ConnectionMode,
        enableToolCalling: Bool,
        continuation: AsyncThrowingStream<InferenceEvent, Error>.Continuation
    ) async throws {
        let history = messages
            .map { ChatMessage(role: $0.isUser ? "user" : "assistant", content: $0.text) }
            .filter { !$0.content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !history.isEmpty else {
            throw InferenceError.noMessages
        }
        try Task.checkCancellation()

        let chosen = model ?? currentModel
        var useLocal = false
        var localModel: ModelInfo?

        switch connectionMode {
        case .local:
            guard let chosen, chosen.isLocal else {
                throw InferenceError.noLocalModelSelected
            }
            useLocal = true
            localModel = chosen
        case .remote:
            useLocal = false
        case .hybrid:
            if let chosen, chosen.isLocal {
                useLocal = true
                localModel = chosen
            } else {
                useLocal = false
            }
        }

        if useLocal, let localModel {
            await ensureLocalModelLoaded(localModel)
            try Task.checkCancellation()
            if !isModelLoaded {
                if connectionMode == .hybrid {
                    continuation.yield(.status("Local model unavailable — using JARVIS VM"))
                    try await runRemote(
                        history: history,
                        systemPrompt: systemPrompt,
                        model: nil,
                        continuation: continuation
                    )
                    return
                }
                throw InferenceError.modelLoadFailed(lastError ?? "The local model could not be loaded.")
            }
            try await runLocalLoop(
                history: history,
                systemPrompt: systemPrompt,
                enableToolCalling: enableToolCalling,
                continuation: continuation
            )
        } else {
            try await runRemote(
                history: history,
                systemPrompt: systemPrompt,
                model: chosen,
                continuation: continuation
            )
        }
    }

    // MARK: - Local generation + bounded tool loop

    private func runLocalLoop(
        history: [ChatMessage],
        systemPrompt: String?,
        enableToolCalling: Bool,
        continuation: AsyncThrowingStream<InferenceEvent, Error>.Continuation
    ) async throws {
        let settings = InferenceSettings.shared
        var systemText = (systemPrompt ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if systemText.isEmpty {
            systemText = settings.systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if systemText.isEmpty {
            systemText = InferenceSettings.defaultSystemPrompt
        }

        if enableToolCalling, MCPClient.shared.isConnected, !MCPClient.shared.availableTools.isEmpty {
            let toolPrompt = ToolCallManager.toolCallingSystemPrompt(
                availableTools: MCPClient.shared.availableTools,
                nativeQwenFormat: runtimeInfo?.isQwen35 == true
            )
            if !toolPrompt.isEmpty {
                systemText = toolPrompt + "\n\n" + systemText
            }
        }

        var chat: [ChatMessage] = [ChatMessage(role: "system", content: systemText)] + history
        let sampling = settings.samplingOptions
        let maxRounds = 3

        for round in 0..<maxRounds {
            try Task.checkCancellation()

            let roundResult = try await generateRound(chat: chat, sampling: sampling, continuation: continuation)
            let raw = roundResult.raw
            let (calls, cleanText) = ToolCallManager.shared.parseToolCallsForInference(from: raw)
            let remainder = Self.remainderText(clean: cleanText, emitted: roundResult.emitted)
            if !remainder.isEmpty {
                continuation.yield(.delta(remainder))
            }

            guard !calls.isEmpty else {
                break
            }
            if round == maxRounds - 1 {
                continuation.yield(.status("Tool-call limit reached (3 steps)."))
                break
            }

            for call in calls {
                continuation.yield(.toolStarted(call))
            }
            let results = await ToolCallManager.shared.executeToolCallsForInference(calls)
            try Task.checkCancellation()
            for result in results {
                continuation.yield(.toolFinished(result))
            }

            chat.append(ChatMessage(role: "assistant", content: raw.trimmingCharacters(in: .whitespacesAndNewlines)))
            let toolText = Self.formatToolResponses(results)
            chat.append(ChatMessage(role: "user", content: "\u{3C}tool_response>\n\(toolText)\n\u{3C}/tool_response>"))
        }
    }

    private func generateRound(
        chat: [ChatMessage],
        sampling: SamplingOptions,
        continuation: AsyncThrowingStream<InferenceEvent, Error>.Continuation
    ) async throws -> (raw: String, emitted: String) {
        var raw = ""
        var filter = StreamingToolFilter()
        var roundStats: GenerationStats?

        let stream = LlamaEngine.shared.stream(messages: chat, options: sampling)
        for try await event in stream {
            if Task.isCancelled { break }
            switch event {
            case .delta(let text):
                raw += text
                let visible = filter.consume(text)
                if !visible.isEmpty {
                    continuation.yield(.delta(visible))
                }
            case .stats(let stats):
                roundStats = stats
            case .thinkingStart, .thinkingEnd:
                // Thinking events are handled by the UI layer, not included in raw text
                break
            case .toolCallStarted, .toolCallFinished, .status:
                // Tool call and status events are handled elsewhere
                break
            }
        }

        if Task.isCancelled { throw CancellationError() }

        if let roundStats {
            self.lastStats = roundStats
            self.inferenceLatencyMs = roundStats.latencyMs
            continuation.yield(.stats(roundStats))
        }
        return (raw, filter.emitted)
    }

    private static func remainderText(clean: String, emitted: String) -> String {
        if emitted.isEmpty { return clean }
        if clean.hasPrefix(emitted) {
            return String(clean.dropFirst(emitted.count))
        }
        if let range = clean.range(of: emitted) {
            return String(clean[range.upperBound...])
        }
        return ""
    }

    private static func formatToolResponses(_ results: [ToolResult]) -> String {
        var blocks: [String] = []
        for result in results {
            var block = "Tool: \(result.toolName)\nStatus: \(result.success ? "success" : "error")\n"
            if result.success {
                let output = (result.output ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                block += output.isEmpty ? "Output: (empty)\n" : "Output:\n\(truncateOutput(output))\n"
                if let sources = result.sources, !sources.isEmpty {
                    let lines = sources.prefix(8).map { source -> String in
                        var line = "- \(source.title): \(source.url)"
                        if let snippet = source.snippet, !snippet.isEmpty {
                            line += "\n  \(snippet.trimmingCharacters(in: .whitespacesAndNewlines))"
                        }
                        return line
                    }.joined(separator: "\n")
                    block += "Sources:\n\(lines)\n"
                }
            } else {
                let message = result.error ?? result.output ?? "Unknown error"
                block += "Error: \(message)\n"
            }
            blocks.append(block)
        }
        return blocks.joined(separator: "\n")
    }

    private static func truncateOutput(_ text: String, maxCharacters: Int = 4000) -> String {
        guard text.count > maxCharacters else { return text }
        return String(text.prefix(maxCharacters)) + "\n…[truncated]"
    }

    // MARK: - Remote generation

    private func runRemote(
        history: [ChatMessage],
        systemPrompt: String?,
        model: ModelInfo?,
        continuation: AsyncThrowingStream<InferenceEvent, Error>.Continuation
    ) async throws {
        let remoteModel: ModelInfo?
        if let model, !model.isLocal {
            remoteModel = model
        } else {
            let rm = ModelManager.shared.remoteModels.first { $0.id == ModelManager.remoteVMId }
                ?? ModelManager.shared.remoteModels.first
            remoteModel = rm?.toModelInfo()
        }
        guard let remoteModel else {
            throw InferenceError.noModelSelected
        }

        let endpoint = remoteModel.downloadURL ?? ""
        if remoteModel.id == ModelManager.remoteVMId || endpoint.contains(":8444/chat") {
            try await runJarvisVMRest(history: history, continuation: continuation)
        } else {
            try await runOpenAISSE(
                history: history,
                systemPrompt: systemPrompt,
                remoteModel: remoteModel,
                endpoint: endpoint,
                continuation: continuation
            )
        }
    }

    private func runJarvisVMRest(
        history: [ChatMessage],
        continuation: AsyncThrowingStream<InferenceEvent, Error>.Continuation
    ) async throws {
        guard let token = MCPKeychain.load()?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty else {
            throw InferenceError.missingToken
        }
        guard let text = history.last(where: { $0.role == "user" })?.content.trimmingCharacters(in: .whitespacesAndNewlines),
              !text.isEmpty else {
            throw InferenceError.noMessages
        }
        guard let url = URL(string: "https://jarvis-ec2.taildddc83.ts.net:8444/chat") else {
            throw InferenceError.remoteServerError("The JARVIS VM endpoint is invalid.")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "text": text,
            "user_id": "ios",
            "role": "fast"
        ])

        let start = Date()
        let (data, response) = try await URLSession.shared.data(for: request)
        try Task.checkCancellation()

        guard let http = response as? HTTPURLResponse else {
            throw InferenceError.remoteServerError("JARVIS VM returned an invalid response.")
        }
        guard (200...299).contains(http.statusCode) else {
            if http.statusCode == 401 || http.statusCode == 403 {
                throw InferenceError.authenticationFailed
            }
            let bodyText = String(data: data, encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let detail = bodyText.isEmpty ? "" : ": \(String(bodyText.prefix(200)))"
            throw InferenceError.remoteServerError("JARVIS VM returned HTTP \(http.statusCode)\(detail)")
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw InferenceError.remoteServerError("JARVIS VM returned an unreadable reply.")
        }
        let reply = (json["reply"] as? String)
            ?? (json["response"] as? String)
            ?? (json["text"] as? String)
            ?? ""
        if reply.isEmpty, let serverError = json["error"] as? String, !serverError.isEmpty {
            throw InferenceError.remoteServerError("JARVIS VM error: \(serverError)")
        }
        guard !reply.isEmpty else {
            throw InferenceError.remoteServerError("JARVIS VM returned an empty reply.")
        }

        continuation.yield(.delta(reply))
        let latencyMs = Date().timeIntervalSince(start) * 1000
        inferenceLatencyMs = latencyMs
        let stats = GenerationStats(
            promptTokens: 0,
            generatedTokens: 0,
            prefillSeconds: latencyMs / 1000,
            decodeSeconds: 0
        )
        continuation.yield(.stats(stats))
    }

    private func runOpenAISSE(
        history: [ChatMessage],
        systemPrompt: String?,
        remoteModel: ModelInfo,
        endpoint: String,
        continuation: AsyncThrowingStream<InferenceEvent, Error>.Continuation
    ) async throws {
        guard let url = URL(string: endpoint) else {
            throw InferenceError.remoteServerError("The remote model endpoint is invalid.")
        }

        var messages: [[String: String]] = []
        let systemText = (systemPrompt ?? InferenceSettings.shared.systemPrompt).trimmingCharacters(in: .whitespacesAndNewlines)
        if !systemText.isEmpty {
            messages.append(["role": "system", "content": systemText])
        }
        messages.append(contentsOf: history.map { ["role": $0.role, "content": $0.content] })

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if let host = url.host, host.contains("jarvis-ec2.taildddc83.ts.net"),
           let token = MCPKeychain.load()?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": remoteModel.id,
            "messages": messages,
            "stream": true,
            "temperature": InferenceSettings.shared.temperature,
            "max_tokens": InferenceSettings.shared.maxTokens
        ])

        let start = Date()
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw InferenceError.remoteServerError("The remote model returned an invalid response.")
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw InferenceError.authenticationFailed
        }
        guard (200...299).contains(http.statusCode) else {
            throw InferenceError.remoteServerError("The remote model returned HTTP \(http.statusCode).")
        }

        for try await line in bytes.lines {
            try Task.checkCancellation()
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            guard let data = payload.data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let choices = json["choices"] as? [[String: Any]],
                  let delta = choices.first?["delta"] as? [String: Any],
                  let content = delta["content"] as? String,
                  !content.isEmpty else {
                continue
            }
            continuation.yield(.delta(content))
        }

        let latencyMs = Date().timeIntervalSince(start) * 1000
        inferenceLatencyMs = latencyMs
        let stats = GenerationStats(
            promptTokens: 0,
            generatedTokens: 0,
            prefillSeconds: latencyMs / 1000,
            decodeSeconds: 0
        )
        continuation.yield(.stats(stats))
    }

    // MARK: - Diagnostics

    func runDiagnostics() async -> DiagnosticsReport {
        // Warm up the local engine with a tiny generation only when idle.
        var latencyMs = 0.0
        if isModelLoaded, !isGenerating, runtimeInfo != nil {
            let start = Date()
            var options = InferenceSettings.shared.samplingOptions
            options.maxTokens = 4
            options.temperature = 0
            let messages = [ChatMessage(role: "user", content: "Reply with OK.")]
            do {
                let stream = LlamaEngine.shared.stream(messages: messages, options: options)
                for try await event in stream {
                    if case .stats(let stats) = event {
                        latencyMs = stats.latencyMs
                    }
                }
            } catch {
                // Keep the elapsed measurement as a best-effort warmup result.
            }
            if latencyMs <= 0 {
                latencyMs = Date().timeIntervalSince(start) * 1000
            }
            self.inferenceLatencyMs = latencyMs
        } else if inferenceLatencyMs > 0 {
            latencyMs = inferenceLatencyMs
        }

        #if os(iOS)
        let deviceModel = Self.hardwareIdentifier()
        let iosVersion = UIDevice.current.systemVersion
        #else
        let deviceModel = "Mac"
        let iosVersion = ProcessInfo.processInfo.operatingSystemVersionString
        #endif

        let report = DiagnosticsReport(
            deviceModel: deviceModel,
            iosVersion: iosVersion,
            memoryUsageMB: Self.currentMemoryUsageMB(),
            diskFreeMB: Self.freeDiskSpaceMB(),
            localModelLoaded: isModelLoaded,
            mcpConnected: MCPClient.shared.isConnected,
            tailscaleConnected: NetworkMonitor.shared.isConnected,
            inferenceLatencyMs: latencyMs,
            timestamp: Date()
        )
        AppState.shared.diagnostics = report
        return report
    }

    private static func hardwareIdentifier() -> String {
        #if os(iOS)
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        let identifier = mirror.children.reduce(into: "") { partialResult, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            partialResult.append(Character(UnicodeScalar(UInt8(value))))
        }
        return identifier.isEmpty ? "iPhone" : identifier
        #else
        return "Mac"
        #endif
    }

    private static func currentMemoryUsageMB() -> Double {
        #if canImport(Darwin)
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result: kern_return_t = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { rebound in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), rebound, &count)
            }
        }
        if result == KERN_SUCCESS {
            return Double(info.phys_footprint) / 1_048_576
        }
        #endif
        return 0
    }

    private static func freeDiskSpaceMB() -> Double {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        if let values = try? docs.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let capacity = values.volumeAvailableCapacityForImportantUsage {
            return Double(capacity) / 1_048_576
        }
        if let attributes = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()),
           let free = attributes[.systemFreeSize] as? NSNumber {
            return free.doubleValue / 1_048_576
        }
        return 0
    }

    /// Run a quick benchmark (64 tokens) and return tokens/sec.
    func runBenchmark(tokens: Int = 64) async -> Double? {
        guard isModelLoaded, !isGenerating, runtimeInfo != nil else { return nil }
        return await LlamaEngine.shared.benchmark(tokens: tokens)
    }
}

enum InferenceError: Error, LocalizedError {
    case noModelSelected
    case noLocalModelSelected
    case noMessages
    case modelLoadFailed(String)
    case modelNotLoaded
    case missingToken
    case authenticationFailed
    case remoteServerError(String)
    case streamingInterrupted

    var errorDescription: String? {
        switch self {
        case .noModelSelected:
            return "No model selected."
        case .noLocalModelSelected:
            return "No local model selected. Download or select a GGUF model in Brain, or switch Connection Mode to Remote."
        case .noMessages:
            return "Enter a message first."
        case .modelLoadFailed(let message):
            return message
        case .modelNotLoaded:
            return "The local model is not loaded."
        case .missingToken:
            return "JARVIS MCP token missing. Open Settings → JARVIS MCP and paste your token to use the JARVIS VM cloud model."
        case .authenticationFailed:
            return "JARVIS VM rejected the token (HTTP 401/403). Update the token in Settings."
        case .remoteServerError(let message):
            return message
        case .streamingInterrupted:
            return "Inference streaming was interrupted."
        }
    }
}
