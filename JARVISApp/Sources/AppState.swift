import Foundation
import SwiftUI
// import Support - not a module

/// Central app state coordinator
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    // Core State
    @Published var isInitialized = false
    @Published var activeConversation: ChatConversation?
    @Published var conversations: [ChatConversation] = []
    @Published var currentModel: LoadedModel?
    @Published var connectionMode: ConnectionMode = .local
    @Published var mcpConnected = false
    @Published var mcpError: String?

    // Feature Flags
    @Published var voiceEnabled = true
    @Published var autoConnectMCP = true

    // Diagnostics
    @Published var diagnostics: DiagnosticsReport?

    // Managers (shared singletons; injected as environment objects at app launch)
    let voiceManager = VoiceManager.shared
    let memoryManager = MemoryManager.shared
    let modelManager = ModelManager.shared
    let inferenceManager = InferenceManager.shared
    let mcpClient = MCPClient.shared

    private init() {}

    /// Human-readable connection mode label.
    var connectionModeLabel: String {
        connectionMode.label
    }

    func initialize() {
        loadConversations()
        isInitialized = true
    }

    // MARK: - ChatConversation Management

    func startNewConversation(systemPrompt: String? = nil, modelId: String? = nil) {
        let conversation = ChatConversation(
            title: "New ChatConversation",
            systemPrompt: systemPrompt,
            modelId: modelId
        )
        conversations.insert(conversation, at: 0)
        activeConversation = conversation
        saveConversations()
    }

    func selectConversation(_ conversation: ChatConversation) {
        activeConversation = conversation
    }

    func deleteConversation(_ conversation: ChatConversation) {
        conversations.removeAll { $0.id == conversation.id }
        if activeConversation?.id == conversation.id {
            activeConversation = conversations.first
        }
        saveConversations()
    }

    func updateConversationTitle(_ conversation: ChatConversation, title: String) {
        conversation.title = title
        conversation.updatedAt = Date()
        saveConversations()
    }

    private func loadConversations() {
        // Load from memory manager or persistence
        conversations = memoryManager.loadConversations()
        if let first = conversations.first {
            activeConversation = first
        }
    }

    private func saveConversations() {
        memoryManager.saveConversations(conversations)
    }

    // MARK: - Model Management

    func selectModel(_ model: LocalModel) {
        let modelInfo = model.toModelInfo()
        
        // Load model asynchronously
        loadModelAsync(modelInfo)
    }
    
    private func loadModelAsync(_ modelInfo: ModelInfo) {
        Task { [weak self] in
            guard let self else { return }
            await self.inferenceManager.loadModel(modelInfo)
            self.currentModel = self.inferenceManager.runtimeInfo
        }
    }

    func selectRemoteModel(_ model: RemoteModel) {
        connectionMode = .remote(model.endpoint)
        currentModel = LoadedModel(
            id: model.id,
            path: "",
            name: model.name,
            architecture: "Remote",
            description: "Remote model via JARVIS VM",
            contextLength: model.maxContextLength,
            contextTrain: model.maxContextLength,
            parameterCount: 0,
            modelSizeBytes: 0,
            gpuOffloadSupported: false,
            loadTimeMs: 0,
            isQwen35: false,
            isQwen25: false,
            gpuLayers: 0,
            threads: 0,
            batchSize: 0
        )
    }

    func reloadCurrentModel() {
        guard let model = modelManager.localModels.first(where: { $0.id == currentModel?.id }) else { return }
        selectModel(model)
    }

    func refreshModelStatus() async {
        modelManager.loadLocalModels()
    }

    // MARK: - MCP Connection

    func connectMCP(token: String) async {
        do {
            try await mcpClient.connectToJarvisMCP(token: token)
            mcpConnected = true
            mcpError = nil
        } catch {
            mcpConnected = false
            mcpError = error.localizedDescription
        }
    }

    func disconnectMCP() {
        mcpClient.disconnect()
        mcpConnected = false
    }

    // MARK: - Model Import

    func importModel(from url: URL) async {
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let modelsURL = documentsURL.appendingPathComponent("Models")
        
        try? FileManager.default.createDirectory(at: modelsURL, withIntermediateDirectories: true)

        let destURL = modelsURL.appendingPathComponent(url.lastPathComponent)
        
        do {
            if FileManager.default.fileExists(atPath: destURL.path) {
                try FileManager.default.removeItem(at: destURL)
            }
            try FileManager.default.copyItem(at: url, to: destURL)
            modelManager.loadLocalModels()
        } catch {
            mcpError = "Import failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Analytics
    
    func trackTabSelection(_ tab: ContentView.Tab) {
        // Analytics tracking
    }
    
    // MARK: - Diagnostics
    
    /// Run system diagnostics and return a report.
    func runDiagnostics() async -> JARVISSupport.DiagnosticsReport {
        let report = await inferenceManager.runDiagnostics()
        diagnostics = report
        return report
    }
}

// MARK: - Supporting Types

enum ConnectionMode: Equatable {
    case local
    case remote(String)
    case hybrid

    var label: String {
        switch self {
        case .local: return "Local"
        case .remote(let url): return "Remote: \(url)"
        case .hybrid: return "Hybrid"
        }
    }
}

// For compatibility with InferenceManager
typealias LoadedModel = InferenceManager.InferenceLoadedModel
// ModelFormat is available via InferenceManager.ModelFormat
// ModelInfo is defined in InferenceEvents.swift and is directly accessible in the same target