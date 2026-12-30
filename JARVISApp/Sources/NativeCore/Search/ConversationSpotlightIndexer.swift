import Foundation
import Combine
import CoreSpotlight
import UniformTypeIdentifiers

/// Opt-in, title-only Spotlight indexing for JARVIS conversations.
/// Message bodies and model prompts are never added to the system search index.
@MainActor
final class ConversationSpotlightIndexer: ObservableObject {
    static let shared = ConversationSpotlightIndexer()

    private static let preferenceKey = "com.sanju.jarvis.agi.spotlightConversationIndexing"
    private static let indexName = "JARVISPrivateConversationIndex"
    private static let domainIdentifier = "com.sanju.jarvis.agi.conversations"
    private static let identifierPrefix = "jarvis-conversation-"

    @Published var isEnabled: Bool = UserDefaults.standard.bool(forKey: preferenceKey) {
        didSet {
            guard oldValue != isEnabled else { return }
            UserDefaults.standard.set(isEnabled, forKey: Self.preferenceKey)
            if isEnabled {
                reindexAll(MemoryManager.shared.allConversations)
            } else {
                removeAllIndexedConversations()
            }
        }
    }

    @Published private(set) var lastError: String?

    /// A named on-device index with complete data protection while the device is locked.
    private lazy var index = CSSearchableIndex(
        name: Self.indexName,
        protectionClass: .complete
    )

    private init() {}

    static func searchableIdentifier(for conversationID: UUID) -> String {
        identifierPrefix + conversationID.uuidString
    }

    /// Index conversation metadata only. Do not add message bodies or excerpts.
    func indexConversation(_ conversation: Conversation) {
        guard isEnabled else { return }
        guard CSSearchableIndex.isIndexingAvailable() else {
            lastError = "iPhone Search indexing is unavailable."
            return
        }

        let attributes = CSSearchableItemAttributeSet(contentType: .text)
        attributes.title = conversation.title.isEmpty ? "JARVIS Conversation" : conversation.title
        attributes.displayName = attributes.title
        attributes.contentDescription = "JARVIS conversation · \(conversation.messages.count) messages"
        attributes.keywords = ["JARVIS", "Conversation"]
        attributes.creator = "JARVIS"
        attributes.contentCreationDate = conversation.createdAt
        attributes.contentModificationDate = conversation.updatedAt

        let item = CSSearchableItem(
            uniqueIdentifier: Self.searchableIdentifier(for: conversation.id),
            domainIdentifier: Self.domainIdentifier,
            attributeSet: attributes
        )

        index.indexSearchableItems([item]) { [weak self] error in
            Task { @MainActor [weak self] in
                self?.lastError = error?.localizedDescription
            }
        }
    }

    /// Rebuild the title-only index when enabled or after the memory cache loads.
    func reindexAll(_ conversations: [Conversation]) {
        guard isEnabled else { return }
        guard CSSearchableIndex.isIndexingAvailable() else {
            lastError = "iPhone Search indexing is unavailable."
            return
        }

        let items = conversations.map { conversation -> CSSearchableItem in
            let attributes = CSSearchableItemAttributeSet(contentType: .text)
            attributes.title = conversation.title.isEmpty ? "JARVIS Conversation" : conversation.title
            attributes.displayName = attributes.title
            attributes.contentDescription = "JARVIS conversation · \(conversation.messages.count) messages"
            attributes.keywords = ["JARVIS", "Conversation"]
            attributes.creator = "JARVIS"
            attributes.contentCreationDate = conversation.createdAt
            attributes.contentModificationDate = conversation.updatedAt

            return CSSearchableItem(
                uniqueIdentifier: Self.searchableIdentifier(for: conversation.id),
                domainIdentifier: Self.domainIdentifier,
                attributeSet: attributes
            )
        }

        guard !items.isEmpty else {
            removeAllIndexedConversations()
            return
        }

        index.indexSearchableItems(items) { [weak self] error in
            Task { @MainActor [weak self] in
                self?.lastError = error?.localizedDescription
            }
        }
    }

    func deleteConversation(_ conversationID: UUID) {
        guard isEnabled else { return }
        index.deleteSearchableItems(
            withIdentifiers: [Self.searchableIdentifier(for: conversationID)]
        ) { [weak self] error in
            Task { @MainActor [weak self] in
                self?.lastError = error?.localizedDescription
            }
        }
    }

    private func removeAllIndexedConversations() {
        index.deleteSearchableItems(withDomainIdentifiers: [Self.domainIdentifier]) { [weak self] error in
            Task { @MainActor [weak self] in
                self?.lastError = error?.localizedDescription
            }
        }
    }
}
