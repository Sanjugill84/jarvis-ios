import Foundation
import SwiftUI
import Models

/// Central app state coordinator
@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    // Core State
    @Published var isInitialized = false
    @Published var activeConversation: Models.Conversation?
    @Published var conversations: [Models.Conversation] = []
    @Published var currentModel: LoadedModel?
    @Published var connectionMode: ConnectionMode = .local
    @Published var mcpConnected = false
    @Published var mcpError: String?

    // Feature Flags
    @Published var voiceEnabled = true
    @Published var autoConnectMCP = true

    // Managers (set via environment objects)
    var voiceManager: VoiceManager?
    var memoryManager: MemoryManager?
    var modelManager: ModelManager?
    var inferenceManager: InferenceManager?
    var mcpClient: MCPClient?

    private init() {}

    func initialize() {
        loadConversations()
        isInitialized = true
    }

    // MARK: - Conversation Management

    func startNewConversation(systemPrompt: String? = nil, modelId: String? = nil) {
        let conversation = Conversation(
            title: "New Conversation",
            systemPrompt: systemPrompt,
            modelId: modelId
        )
        conversations.insert(conversation, at: 0)
        activeConversation = conversation
        saveConversations()
    }

    func selectConversation(_ conversation: Conversation) {
        activeConversation = conversation
    }

    func deleteConversation(_ conversation: Conversation) {
        conversations.removeAll { $0.id == conversation.id }
        if activeConversation?.id == conversation.id {
            activeConversation = conversations.first
        }
        saveConversations()
    }

    func updateConversationTitle(_ conversation: Conversation, title: String) {
        conversation.title = title
        conversation.updatedAt = Date()
        saveConversations()
    }

    private func loadConversations() {
        // Load from memory manager or persistence
        if let memoryManager = memoryManager {
            conversations = memoryManager.loadConversations()
            if let first = conversations.first {
                activeConversation = first
            }
        }
    }

    private func saveConversations() {
        memoryManager?.saveConversations(conversations)
    }

    // MARK: - Model Management

    func selectModel(_ model: LocalModel) {
        Task {
            do {
                try await inferenceManager?.loadModel(model)
                currentModel = inferenceManager?.currentModel
            } catch {
                mcpError = error.localizedDescription
            }
        }
    }

    func selectRemoteModel(_ model: RemoteModel) {
        connectionMode = .remote(model.endpoint)
        currentModel = LoadedModel(
            id: model.id,
            name: model.name,
            path: "",
            format: .gguf,
            quantization: "Remote",
            contextLength: model.maxContextLength
        )
    }

    func reloadCurrentModel() {
        guard let model = modelManager?.localModels.first(where: { $0.id == currentModel?.id }) else { return }
        selectModel(model)
    }

    func refreshModelStatus() async {
        modelManager?.loadLocalModels()
    }

    // MARK: - MCP Connection

    func connectMCP(token: String) async {
        do {
            try await mcpClient?.connectToJarvisMCP(token: token)
            mcpConnected = true
            mcpError = nil
        } catch {
            mcpConnected = false
            mcpError = error.localizedDescription
        }
    }

    func disconnectMCP() {
        mcpClient?.disconnect()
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
            modelManager?.loadLocalModels()
        } catch {
            mcpError = "Import failed: \(error.localizedDescription)"
        }
    }

    // MARK: - Analytics

    func trackTabSelection(_ tab: ContentView.Tab) {
        // Analytics tracking
    }
}

// MARK: - Supporting Types

enum ConnectionMode: Equatable {
    case local
    case remote(String)

    var label: String {
        switch self {
        case .local: return "Local"
        case .remote(let url): return "Remote: \(url)"
        }
    }
}

struct Conversation: Identifiable, Codable {
    let id = UUID()
    var title: String
    var systemPrompt: String?
    var modelId: String?
    var messages: [Message] = []
    var createdAt = Date()
    var updatedAt = Date()

    var unreadCount: Int {
        messages.filter { !$0.isUser && !$0.isRead }.count
    }

    var lastMessage: Message? {
        messages.last
    }

    var preview: String {
        lastMessage?.text ?? "No messages"
    }
}

struct Message: Identifiable, Codable {
    let id = UUID()
    var text: String
    var isUser: Bool
    var modelUsed: String?
    var latencyMs: Double?
    var timestamp = Date()
    var isRead = false
    var tokensPerSecond: Double?
    var promptTokens: Int?
    var generatedTokens: Int?

    init(text: String, isUser: Bool, modelUsed: String? = nil, latencyMs: Double? = nil) {
        self.text = text
        self.isUser = isUser
        self.modelUsed = modelUsed
        self.latencyMs = latencyMs
    }
}

// For compatibility with InferenceManager
typealias LoadedModel = InferenceManager.LoadedModel
typealias ModelFormat = InferenceManager.ModelFormat