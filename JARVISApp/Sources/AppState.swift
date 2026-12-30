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
        // Restore conversations from persistent memory
        memoryManager.loadIntoCache()
        conversations = memoryManager.allConversations

        // Load available models
        availableModels = modelManager.availableModels
        currentModel = modelManager.selectedModel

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

        isInitialized = true
    }

    func selectModel(_ model: ModelInfo) {
        currentModel = model
        modelManager.selectModel(model)
        Task {
            await inferenceManager.loadModel(model)
        }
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

    /// Restore a conversation selected from the private iPhone Spotlight index.
    @discardableResult
    func openSpotlightConversation(identifier: String) -> Bool {
        let prefix = "jarvis-conversation-"
        guard identifier.hasPrefix(prefix),
              let conversationID = UUID(uuidString: String(identifier.dropFirst(prefix.count))) else {
            return false
        }

        if conversations.isEmpty {
            memoryManager.loadIntoCache()
            conversations = memoryManager.allConversations
        }
        guard let conversation = conversations.first(where: { $0.id == conversationID }) else {
            return false
        }
        activeConversation = conversation
        return true
    }

    var connectionModeLabel: String {
        switch connectionMode {
        case .local: return "Local (On-Device)"
        case .remote: return "Remote (Tailscale/LAN)"
        case .hybrid: return "Hybrid (Local + Remote)"
        }
    }
}

enum ConnectionMode: String, CaseIterable, Codable {
    case local = "local"
    case remote = "remote"
    case hybrid = "hybrid"
}

struct DiagnosticsReport: Codable {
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
