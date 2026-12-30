import Foundation
import NaturalLanguage

struct MemorySearchHit: Identifiable {
    let id: String
    let conversationTitle: String
    let excerpt: String
    let timestamp: Date
    let relevanceScore: Double
}

/// Persistent conversation memory. New writes are AES-GCM encrypted; existing
/// plaintext JSON is migrated once and removed only after encrypted write succeeds.
@MainActor
final class MemoryManager: ObservableObject {
    static let shared = MemoryManager()

    private let conversationsURL: URL
    private let legacyConversationsURL: URL
    private let vaultPurpose = "conversation-memory"
    private var vaultReadFailed = false
    private var hasLoadedCache = false

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.conversationsURL = docs.appendingPathComponent("conversations.vault", isDirectory: false)
        self.legacyConversationsURL = docs.appendingPathComponent("conversations.json", isDirectory: false)
    }

    /// Load all conversations, migrating the legacy JSON file without losing it
    /// if encryption or persistence fails.
    func loadConversations() -> [Conversation] {
        if FileManager.default.fileExists(atPath: conversationsURL.path) {
            do {
                let data = try JARVISLocalVault.read(from: conversationsURL, purpose: vaultPurpose)
                let conversations = try JSONDecoder().decode([Conversation].self, from: data)
                vaultReadFailed = false
                // Complete cleanup after an interrupted successful migration.
                if FileManager.default.fileExists(atPath: legacyConversationsURL.path) {
                    do {
                        try FileManager.default.removeItem(at: legacyConversationsURL)
                    } catch {
                        print("MemoryManager: encrypted memory is active, but legacy JSON cleanup failed: \(error)")
                    }
                }
                return conversations.sorted { $0.updatedAt > $1.updatedAt }
            } catch {
                // Never overwrite an unreadable encrypted vault with an empty cache.
                vaultReadFailed = true
                print("MemoryManager: encrypted memory could not be opened: \(error)")
                return []
            }
        }

        guard let legacyData = try? Data(contentsOf: legacyConversationsURL) else {
            vaultReadFailed = false
            return []
        }
        do {
            let conversations = try JSONDecoder().decode([Conversation].self, from: legacyData)
            do {
                try JARVISLocalVault.write(legacyData, to: conversationsURL, purpose: vaultPurpose)
                // Keep the source file until the encrypted file can be read back.
                let verification = try JARVISLocalVault.read(from: conversationsURL, purpose: vaultPurpose)
                _ = try JSONDecoder().decode([Conversation].self, from: verification)
                try FileManager.default.removeItem(at: legacyConversationsURL)
                vaultReadFailed = false
            } catch {
                // If a vault envelope now exists but cannot be verified, never overwrite it.
                vaultReadFailed = FileManager.default.fileExists(atPath: conversationsURL.path)
                print("MemoryManager: migration not completed; original JSON preserved: \(error)")
            }
            return conversations.sorted { $0.updatedAt > $1.updatedAt }
        } catch {
            vaultReadFailed = true
            print("MemoryManager: failed to decode legacy conversations: \(error)")
            return []
        }
    }

    /// Save all conversations using AES-GCM with a purpose-specific Keychain key.
    @discardableResult
    func save() -> Bool {
        guard !vaultReadFailed else {
            print("MemoryManager: save blocked to protect the unreadable encrypted memory file.")
            return false
        }
        do {
            let data = try JSONEncoder().encode(conversationsCache)
            try JARVISLocalVault.write(data, to: conversationsURL, purpose: vaultPurpose)
            return true
        } catch {
            print("MemoryManager: encrypted save failed: \(error)")
            return false
        }
    }

    private var conversationsCache: [Conversation] = []

    /// Load the encrypted conversation store once, including for Siri/App Intent calls
    /// that execute before the SwiftUI command-center view appears.
    private func ensureCacheLoaded() {
        guard !hasLoadedCache else { return }
        conversationsCache = loadConversations()
        // A locked-device Keychain read can fail before the first unlock.
        // Keep the cache retryable so the next foreground/Siri access can load
        // the original encrypted store after the Keychain becomes available.
        hasLoadedCache = !vaultReadFailed
        if hasLoadedCache {
            ConversationSpotlightIndexer.shared.reindexAll(conversationsCache)
        }
    }

    /// Load conversations into cache when the app enters its initialized state.
    func loadIntoCache() {
        ensureCacheLoaded()
    }

    /// Add a message to a conversation and persist.
    func addMessage(_ message: Message, to conversation: Conversation) {
        ensureCacheLoaded()
        if let index = conversationsCache.firstIndex(where: { $0.id == conversation.id }) {
            conversationsCache[index].messages.append(message)
            conversationsCache[index].updatedAt = Date()
            if save() {
                ConversationSpotlightIndexer.shared.indexConversation(conversationsCache[index])
            }
        }
    }

    /// Create and persist a new conversation.
    func createConversation(title: String) -> Conversation {
        ensureCacheLoaded()
        let conv = Conversation(title: title)
        conversationsCache.insert(conv, at: 0)
        if save() {
            ConversationSpotlightIndexer.shared.indexConversation(conv)
        }
        return conv
    }

    /// Delete a conversation and persist.
    func deleteConversation(_ conversation: Conversation) {
        ensureCacheLoaded()
        conversationsCache.removeAll { $0.id == conversation.id }
        if save() {
            ConversationSpotlightIndexer.shared.deleteConversation(conversation.id)
        }
    }

    /// Get all cached conversations.
    var allConversations: [Conversation] {
        ensureCacheLoaded()
        return conversationsCache
    }

    /// Retrieve relevant past messages using a lightweight BM25-style lexical ranker.
    /// It runs offline, needs no downloaded embedding model, and tokenizes Unicode
    /// letters/numbers so Devanagari and Latin Hinglish can both be searched.
    func searchMemory(
        query: String,
        limit: Int = 5,
        excludingExactText: String? = nil
    ) -> [MemorySearchHit] {
        ensureCacheLoaded()
        let queryTokens = Self.searchTokens(query)
        guard !queryTokens.isEmpty, limit > 0 else { return [] }

        struct Document {
            let id: String
            let title: String
            let text: String
            let timestamp: Date
            let tokens: [String]
        }

        let excluded = excludingExactText?.trimmingCharacters(in: .whitespacesAndNewlines)
        let documents: [Document] = conversationsCache.flatMap { conversation in
            conversation.messages.compactMap { message in
                let body = message.text.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !body.isEmpty, body != excluded else { return nil }
                let tokens = Self.searchTokens(body)
                guard !tokens.isEmpty else { return nil }
                return Document(
                    id: "\(conversation.id.uuidString)-\(message.id.uuidString)",
                    title: conversation.title,
                    text: body,
                    timestamp: message.timestamp,
                    tokens: tokens
                )
            }
        }
        guard !documents.isEmpty else { return [] }

        var documentFrequency: [String: Int] = [:]
        for document in documents {
            for term in Set(document.tokens) {
                documentFrequency[term, default: 0] += 1
            }
        }

        let averageLength = max(
            Double(documents.reduce(0) { $0 + $1.tokens.count }) / Double(documents.count),
            1.0
        )
        let documentCount = Double(documents.count)
        let uniqueQueryTerms = Set(queryTokens)
        let k1 = 1.2
        let b = 0.75

        // Build lexical candidates first. Keep the native embedding instance local to
        // this MainActor call because Apple's NLEmbedding is not safe for concurrent use.
        struct RankedDocument {
            let hit: MemorySearchHit
            let document: Document
            let lexicalScore: Double
        }

        let lexicalCandidates: [RankedDocument] = documents.compactMap { document in
            var termFrequency: [String: Int] = [:]
            for term in document.tokens {
                termFrequency[term, default: 0] += 1
            }

            let titleTerms = Set(Self.searchTokens(document.title))
            var score = 0.0
            for term in uniqueQueryTerms {
                guard let frequency = termFrequency[term],
                      let frequencyInDocuments = documentFrequency[term] else { continue }
                let df = Double(frequencyInDocuments)
                let inverseDocumentFrequency = log(1.0 + (documentCount - df + 0.5) / (df + 0.5))
                let tf = Double(frequency)
                let lengthNormalization = Double(document.tokens.count) / averageLength
                let bm25 = inverseDocumentFrequency * (tf * (k1 + 1.0)) /
                    (tf + k1 * (1.0 - b + b * lengthNormalization))
                score += bm25
                if titleTerms.contains(term) {
                    score += inverseDocumentFrequency * 0.6
                }
            }

            guard score > 0 else { return nil }
            let normalizedScore = score / (score + 2.0)
            let hit = MemorySearchHit(
                id: document.id,
                conversationTitle: document.title,
                excerpt: String(document.text.prefix(700)),
                timestamp: document.timestamp,
                relevanceScore: normalizedScore
            )
            return RankedDocument(hit: hit, document: document, lexicalScore: normalizedScore)
        }

        let lexicalSorted = lexicalCandidates.sorted {
            if abs($0.lexicalScore - $1.lexicalScore) > 0.0001 {
                return $0.lexicalScore > $1.lexicalScore
            }
            return $0.hit.timestamp > $1.hit.timestamp
        }

        guard !lexicalSorted.isEmpty else { return [] }

        // Optional native semantic reranking is bounded to the strongest BM25
        // candidates. If this language has no sentence model, BM25 is the result.
        let queryLanguage = Self.sentenceLanguage(for: query)
        guard let sentenceEmbedding = NLEmbedding.sentenceEmbedding(for: queryLanguage),
              let queryVector = sentenceEmbedding.vector(for: String(query.prefix(500))) else {
            return lexicalSorted.prefix(limit).map(\.hit)
        }

        let candidateLimit = min(lexicalSorted.count, min(max(limit * 4, 12), 30))
        let reranked = lexicalSorted.prefix(candidateLimit).map { candidate -> MemorySearchHit in
            guard Self.sentenceLanguage(for: candidate.document.text) == queryLanguage,
                  let documentVector = sentenceEmbedding.vector(
                    for: String(candidate.document.text.prefix(1_200))
                  ),
                  let semanticSimilarity = Self.cosineSimilarity(queryVector, documentVector) else {
                return candidate.hit
            }

            let normalizedSemantic = min(max((semanticSimilarity + 1.0) / 2.0, 0.0), 1.0)
            let combinedScore = (0.60 * candidate.lexicalScore) + (0.40 * normalizedSemantic)
            return MemorySearchHit(
                id: candidate.hit.id,
                conversationTitle: candidate.hit.conversationTitle,
                excerpt: candidate.hit.excerpt,
                timestamp: candidate.hit.timestamp,
                relevanceScore: combinedScore
            )
        }

        return reranked
            .sorted {
                if abs($0.relevanceScore - $1.relevanceScore) > 0.0001 {
                    return $0.relevanceScore > $1.relevanceScore
                }
                return $0.timestamp > $1.timestamp
            }
            .prefix(limit)
            .map { $0 }
    }

    private static func sentenceLanguage(for text: String) -> NLLanguage {
        let hasDevanagari = text.unicodeScalars.contains {
            (0x0900...0x097F).contains(Int($0.value))
        }
        return hasDevanagari ? .hindi : .english
    }

    private static func cosineSimilarity(_ lhs: [Double], _ rhs: [Double]) -> Double? {
        guard !lhs.isEmpty, lhs.count == rhs.count else { return nil }
        var dot = 0.0
        var lhsMagnitude = 0.0
        var rhsMagnitude = 0.0
        for index in lhs.indices {
            dot += lhs[index] * rhs[index]
            lhsMagnitude += lhs[index] * lhs[index]
            rhsMagnitude += rhs[index] * rhs[index]
        }
        guard lhsMagnitude > 0, rhsMagnitude > 0 else { return nil }
        return dot / (sqrt(lhsMagnitude) * sqrt(rhsMagnitude))
    }

    private static func searchTokens(_ text: String) -> [String] {
        // Keep combining marks (including Devanagari vowel signs) attached
        // to their base characters instead of stripping them as "diacritics".
        let normalized = text.lowercased().precomposedStringWithCanonicalMapping
        let tokenCharacters = CharacterSet.alphanumerics.union(.nonBaseCharacters)
        var results: [String] = []
        var current = ""

        for scalar in normalized.unicodeScalars {
            if tokenCharacters.contains(scalar) {
                current.unicodeScalars.append(scalar)
            } else if !current.isEmpty {
                results.append(current)
                current = ""
            }
        }
        if !current.isEmpty {
            results.append(current)
        }
        return results
    }

    /// Set the cached conversations (used after initial load).
    func setConversations(_ conversations: [Conversation]) {
        conversationsCache = conversations
        hasLoadedCache = true
        ConversationSpotlightIndexer.shared.reindexAll(conversationsCache)
    }
}
