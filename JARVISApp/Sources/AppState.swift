import SwiftUI
import Combine

/// Central application state coordinating all managers.
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var isInitialized = false
    @Published var isOnline = false
    @Published var connectionMode: ConnectionMode = .local
    @Published var currentModel: ModelInfo?
    @Published var availableModels: [ModelInfo] = []
    @Published var activeConversation: Conversation?
    @Published var conversations: [Conversation] = []
    @Published var mcpConnected = false
    @Published var mcpError: String?
    @Published var voiceEnabled = true
    @Published var diagnostics: DiagnosticsReport?

    let inferenceManager = InferenceManager.shared
    let mcpClient = MCPClient.shared
    let voiceManager = VoiceManager.shared
    let memoryManager = MemoryManager.shared
    let modelManager = ModelManager.shared
    let networkMonitor = NetworkMonitor.shared

    private var cancellables = Set<AnyCancellable>()

    private init() {}

    func initialize() {
        guard !isInitialized else { return }

        // Restore conversations from persistent memory
        memoryManager.loadIntoCache()
        conversations = memoryManager.allConversations

        // Load available models and the selected model
        availableModels = modelManager.availableModels
        currentModel = modelManager.selectedModel
        if let model = currentModel { synchronizeConnectionMode(for: model) }

        // Set up network monitoring
        networkMonitor.startMonitoring()
        networkMonitor.$isConnected
            .receive(on: RunLoop.main)
            .assign(to: \.isOnline, on: self)
            .store(in: &cancellables)

        // MCP client connection state
        mcpClient.$isConnected
            .receive(on: RunLoop.main)
            .assign(to: \.mcpConnected, on: self)
            .store(in: &cancellables)

        mcpClient.$lastError
            .receive(on: RunLoop.main)
            .assign(to: \.mcpError, on: self)
            .store(in: &cancellables)

        // Forward nested manager updates so views observing AppState stay fresh.
        inferenceManager.objectWillChange
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.objectWillChange.send() }
            }
            .store(in: &cancellables)
        modelManager.objectWillChange
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.objectWillChange.send() }
            }
            .store(in: &cancellables)
        mcpClient.objectWillChange
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.objectWillChange.send() }
            }
            .store(in: &cancellables)
        voiceManager.objectWillChange
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in self?.objectWillChange.send() }
            }
            .store(in: &cancellables)

        // React to model downloads, imports, deletions, and manual selection.
        modelManager.$availableModels
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] models in
                Task { @MainActor [weak self] in
                    self?.availableModels = models
                }
            }
            .store(in: &cancellables)

        modelManager.$selectedModel
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] model in
                Task { @MainActor [weak self] in
                    self?.handleSelectedModel(model)
                }
            }
            .store(in: &cancellables)

        isInitialized = true

        // Auto-load the selected model on launch if enabled.
        if let selected = modelManager.selectedModel, InferenceSettings.shared.autoLoadOnLaunch {
            Task {
                await inferenceManager.loadModel(selected)
            }
        }
    }

    private func synchronizeConnectionMode(for model: ModelInfo) {
        if connectionMode == .hybrid { return }
        connectionMode = model.isLocal ? .local : .remote
    }

    private func handleSelectedModel(_ model: ModelInfo?) {
        availableModels = modelManager.availableModels
        guard let model else {
            currentModel = nil
            return
        }

        let previousID = inferenceManager.currentModel?.id
        currentModel = model
        synchronizeConnectionMode(for: model)

        if previousID == model.id {
            // Same model selected again: only retry if it is not loaded and not loading.
            if inferenceManager.isLoading || inferenceManager.isModelLoaded {
                return
            }
        } else {
            inferenceManager.cancelCurrentGeneration()
        }

        Task {
            await inferenceManager.loadModel(model)
        }
    }

    /// Select a model (persisted by ModelManager); triggers loading via the selectedModel subscription.
    func selectModel(_ model: ModelInfo) {
        currentModel = model
        modelManager.selectModel(model)
    }

    /// Reload the currently selected model, cancelling any active generation.
    func reloadCurrentModel() {
        guard let model = currentModel ?? modelManager.selectedModel else { return }
        inferenceManager.cancelCurrentGeneration()
        Task {
            await inferenceManager.loadModel(model)
        }
    }

    /// Delete a local model and keep the selection consistent.
    func deleteModel(_ model: ModelInfo) throws {
        try modelManager.deleteModel(model)
        availableModels = modelManager.availableModels
        if currentModel?.id == model.id {
            currentModel = modelManager.selectedModel
        }
    }

    /// Import a GGUF file handed to the app (document picker, Files, share sheet, AirDrop).
    func importModel(from url: URL) async {
        do {
            _ = try await modelManager.importModel(from: url)
            availableModels = modelManager.availableModels
        } catch {
            inferenceManager.lastError = "Import failed: \(error.localizedDescription)"
        }
    }

    /// Run real device diagnostics and store the report on AppState.
    @discardableResult
    func runDiagnostics() async -> DiagnosticsReport {
        let report = await inferenceManager.runDiagnostics()
        diagnostics = report
        return report
    }

    func startNewConversation() {
        let conv = memoryManager.createConversation(title: "New Conversation")
        conversations.insert(conv, at: 0)
        activeConversation = conv
    }

    func deleteConversation(_ conv: Conversation) {
        memoryManager.deleteConversation(conv)
        conversations.removeAll { $0.id == conv.id }
        if activeConversation?.id == conv.id {
            activeConversation = conversations.first
        }
    }

    var connectionModeLabel: String {
        switch connectionMode {
        case .local: return "Local (On-Device)"
        case .remote: return "Remote (Tailscale/LAN)"
        case .hybrid: return "Hybrid (Local + Remote)"
        }
    }
}

enum ConnectionMode: String, CaseIterable, Codable, Sendable {
    case local = "local"
    case remote = "remote"
    case hybrid = "hybrid"
}

struct DiagnosticsReport: Codable, Sendable {
    var deviceModel: String
    var iosVersion: String
    var memoryUsageMB: Double
    var diskFreeMB: Double
    var localModelLoaded: Bool
    var mcpConnected: Bool
    var tailscaleConnected: Bool
    var inferenceLatencyMs: Double
    var timestamp: Date
}
