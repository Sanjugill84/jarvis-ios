import Foundation
import SwiftData

/// Data manager using SwiftData for persistence
@MainActor
final class DataManager: ObservableObject {
    static let shared = DataManager()

    @Published var isInitialized = false
    @Published var modelContainer: ModelContainer?

    private init() {}

    func initialize() async {
        guard !isInitialized else { return }

        do {
            let schema = Schema([
                ConversationModel.self,
                MessageModel.self,
                StoredModelMetadata.self,
                UserPreference.self,
                InferenceSession.self
            ])

            let configuration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false,
                allowsSave: true
            )

            modelContainer = try ModelContainer(for: schema, configurations: [configuration])
            isInitialized = true
            print("DataManager: Initialized successfully")
        } catch {
            print("DataManager: Failed to initialize: \(error)")
        }
    }

    // MARK: - Conversation Operations

    func createConversation(title: String, systemPrompt: String? = nil, modelId: String? = nil) -> ConversationModel {
        let conversation = ConversationModel(
            title: title,
            systemPrompt: systemPrompt,
            modelId: modelId
        )
        insert(conversation)
        return conversation
    }

    func fetchConversations() -> [ConversationModel] {
        guard let context = modelContainer?.mainContext else { return [] }
        let descriptor = FetchDescriptor<ConversationModel>(sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        return (try? context.fetch(descriptor)) ?? []
    }

    func fetchConversation(id: UUID) -> ConversationModel? {
        guard let context = modelContainer?.mainContext else { return nil }
        let descriptor = FetchDescriptor<ConversationModel>(predicate: #Predicate { $0.id == id })
        return try? context.fetch(descriptor).first
    }

    func updateConversation(_ conversation: ConversationModel) {
        conversation.updatedAt = Date()
        save()
    }

    func deleteConversation(_ conversation: ConversationModel) {
        guard let context = modelContainer?.mainContext else { return }
        context.delete(conversation)
        save()
    }

    // MARK: - Message Operations

    func addMessage(_ message: MessageModel, to conversation: ConversationModel) {
        conversation.messages.append(message)
        conversation.updatedAt = Date()
        insert(message)
        save()
    }

    func fetchMessages(for conversation: ConversationModel) -> [MessageModel] {
        return conversation.messages.sorted { $0.timestamp < $1.timestamp }
    }

    // MARK: - Model Metadata

    func saveModelMetadata(_ metadata: StoredModelMetadata) {
        insert(metadata)
        save()
    }

    func fetchModelMetadata(id: String) -> StoredModelMetadata? {
        guard let context = modelContainer?.mainContext else { return nil }
        let descriptor = FetchDescriptor<StoredModelMetadata>(predicate: #Predicate { $0.id == id })
        return try? context.fetch(descriptor).first
    }

    func fetchAllModelMetadata() -> [StoredModelMetadata] {
        guard let context = modelContainer?.mainContext else { return [] }
        let descriptor = FetchDescriptor<StoredModelMetadata>(sortBy: [SortDescriptor(\.name)])
        return (try? context.fetch(descriptor)) ?? []
    }

    // MARK: - User Preferences

    func getPreference<T: Codable>(key: String, defaultValue: T) -> T {
        guard let context = modelContainer?.mainContext else { return defaultValue }
        let descriptor = FetchDescriptor<UserPreference>(predicate: #Predicate { $0.key == key })
        guard let preference = try? context.fetch(descriptor).first,
              let data = preference.value,
              let value = try? JSONDecoder().decode(T.self, from: data) else {
            return defaultValue
        }
        return value
    }

    func setPreference<T: Codable>(key: String, value: T) {
        guard let context = modelContainer?.mainContext,
              let data = try? JSONEncoder().encode(value) else { return }

        let descriptor = FetchDescriptor<UserPreference>(predicate: #Predicate { $0.key == key })
        if let existing = try? context.fetch(descriptor).first {
            existing.value = data
            existing.updatedAt = Date()
        } else {
            let preference = UserPreference(key: key, value: data)
            context.insert(preference)
        }
        save()
    }

    // MARK: - Inference Sessions

    func saveInferenceSession(_ session: InferenceSession) {
        insert(session)
        save()
    }

    func fetchInferenceSessions(limit: Int = 50) -> [InferenceSession] {
        guard let context = modelContainer?.mainContext else { return [] }
        var descriptor = FetchDescriptor<InferenceSession>(sortBy: [SortDescriptor(\.startTime, order: .reverse)])
        descriptor.fetchLimit = limit
        return (try? context.fetch(descriptor)) ?? []
    }

    // MARK: - Helper Methods

    private func insert<T: PersistentModel>(_ model: T) {
        modelContainer?.mainContext.insert(model)
    }

    private func save() {
        do {
            try modelContainer?.mainContext.save()
        } catch {
            print("DataManager: Failed to save: \(error)")
        }
    }

    // MARK: - Maintenance

    func cleanupOldData(olderThan days: Int = 30) {
        guard let context = modelContainer?.mainContext else { return }
        let cutoffDate = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? Date()

        // Delete old conversations
        let convDescriptor = FetchDescriptor<ConversationModel>(predicate: #Predicate { $0.updatedAt < cutoffDate })
        if let oldConversations = try? context.fetch(convDescriptor) {
            for conv in oldConversations {
                context.delete(conv)
            }
        }

        // Delete old inference sessions
        let sessionDescriptor = FetchDescriptor<InferenceSession>(predicate: #Predicate { $0.startTime < cutoffDate })
        if let oldSessions = try? context.fetch(sessionDescriptor) {
            for session in oldSessions {
                context.delete(session)
            }
        }

        save()
    }

    func vacuum() {
        // SwiftData handles this automatically, but we can force a save
        save()
    }
}

// MARK: - SwiftData Models

@Model
final class ConversationModel {
    @Attribute(.unique) var id: UUID
    var title: String
    var systemPrompt: String?
    var modelId: String?
    var createdAt: Date
    var updatedAt: Date
    @Relationship(deleteRule: .cascade) var messages: [MessageModel] = []

    init(title: String, systemPrompt: String? = nil, modelId: String? = nil) {
        self.id = UUID()
        self.title = title
        self.systemPrompt = systemPrompt
        self.modelId = modelId
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}

@Model
final class MessageModel {
    @Attribute(.unique) var id: UUID
    var text: String
    var isUser: Bool
    var modelUsed: String?
    var latencyMs: Double?
    var timestamp: Date
    var tokensPerSecond: Double?
    var promptTokens: Int?
    var generatedTokens: Int?
    var conversation: ConversationModel?

    init(text: String, isUser: Bool, modelUsed: String? = nil, latencyMs: Double? = nil) {
        self.id = UUID()
        self.text = text
        self.isUser = isUser
        self.modelUsed = modelUsed
        self.latencyMs = latencyMs
        self.timestamp = Date()
    }
}

@Model
final class StoredModelMetadata {
    @Attribute(.unique) var id: String
    var name: String
    var family: String
    var quantization: String
    var sizeBytes: Int64
    var sha256: String?
    var localPath: String?
    var isDownloaded: Bool
    var downloadDate: Date?
    var lastUsedDate: Date?
    var usageCount: Int
    var tags: [String]
    var isFavorite: Bool

    init(id: String, name: String, family: String, quantization: String, sizeBytes: Int64) {
        self.id = id
        self.name = name
        self.family = family
        self.quantization = quantization
        self.sizeBytes = sizeBytes
        self.isDownloaded = false
        self.usageCount = 0
        self.tags = []
        self.isFavorite = false
    }
}

@Model
final class UserPreference {
    @Attribute(.unique) var key: String
    var value: Data?
    var updatedAt: Date

    init(key: String, value: Data? = nil) {
        self.key = key
        self.value = value
        self.updatedAt = Date()
    }
}

@Model
final class InferenceSession {
    @Attribute(.unique) var id: UUID
    var modelId: String
    var modelName: String
    var startTime: Date
    var endTime: Date?
    var totalTokens: Int
    var promptTokens: Int
    var generatedTokens: Int
    var averageTokensPerSecond: Double
    var averageLatencyMs: Double
    var contextLength: Int
    var quantization: String
    var success: Bool
    var error: String?

    init(
        modelId: String,
        modelName: String,
        contextLength: Int,
        quantization: String
    ) {
        self.id = UUID()
        self.modelId = modelId
        self.modelName = modelName
        self.startTime = Date()
        self.contextLength = contextLength
        self.quantization = quantization
        self.totalTokens = 0
        self.promptTokens = 0
        self.generatedTokens = 0
        self.averageTokensPerSecond = 0
        self.averageLatencyMs = 0
        self.success = true
    }
}