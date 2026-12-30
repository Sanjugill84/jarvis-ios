import Foundation
import Combine
@preconcurrency import PDFKit

/// A document registered in JARVIS's encrypted, on-device knowledge library.
struct JARVISKnowledgeDocument: Codable, Identifiable, Sendable {
    let id: String
    let fileName: String
    let fileSizeBytes: Int64
    let importedAt: Date
    let chunkCount: Int
}

/// A text chunk with stable source provenance for local retrieval.
private struct JARVISKnowledgeChunk: Codable, Identifiable, Sendable {
    let id: String
    let documentID: String
    let fileName: String
    let pageNumber: Int?
    let text: String
}

/// Search result returned to the prompt builder and UI.
struct JARVISKnowledgeHit: Identifiable, Sendable {
    let id: String
    let fileName: String
    let pageNumber: Int?
    let excerpt: String
    let relevanceScore: Double
}

private struct JARVISExtractedPage: Sendable {
    let pageNumber: Int?
    let text: String
}

private struct JARVISExtractedDocument: Sendable {
    let fileName: String
    let fileSizeBytes: Int64
    let pages: [JARVISExtractedPage]
}

private enum JARVISDocumentExtractor {
    static let maximumFileBytes: Int64 = 25 * 1_024 * 1_024
    static let maximumExtractedCharacters = 1_200_000
    static let maximumPDFPages = 600

    static func extract(from url: URL) throws -> JARVISExtractedDocument {
        let didStart = url.startAccessingSecurityScopedResource()
        defer {
            if didStart { url.stopAccessingSecurityScopedResource() }
        }

        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        guard let fileSize = (attributes[.size] as? NSNumber)?.int64Value,
              fileSize >= 1,
              fileSize <= maximumFileBytes else {
            throw JARVISKnowledgeError.fileTooLarge
        }

        let fileName = url.lastPathComponent
        let fileExtension = url.pathExtension.lowercased()
        var pages: [JARVISExtractedPage] = []

        if fileExtension == "pdf" {
            guard let pdf = PDFDocument(url: url), pdf.pageCount > 0,
                  pdf.pageCount <= maximumPDFPages else {
                throw JARVISKnowledgeError.invalidDocument
            }

            var characterCount = 0
            for pageIndex in 0..<pdf.pageCount {
                let pageText = pdf.page(at: pageIndex)?.string ?? ""
                let cleaned = pageText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !cleaned.isEmpty else { continue }

                let remaining = maximumExtractedCharacters - characterCount
                guard remaining > 0 else { break }
                let bounded = String(cleaned.prefix(remaining))
                pages.append(JARVISExtractedPage(pageNumber: pageIndex + 1, text: bounded))
                characterCount += bounded.count
            }
        } else {
            let supported = ["txt", "md", "markdown", "json", "csv", "tsv"]
            guard supported.contains(fileExtension) else {
                throw JARVISKnowledgeError.unsupportedFormat
            }

            let data = try Data(contentsOf: url, options: [.mappedIfSafe])
            guard let decoded = String(data: data, encoding: .utf8) else {
                throw JARVISKnowledgeError.invalidDocument
            }
            let cleaned = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { throw JARVISKnowledgeError.emptyDocument }
            pages = [
                JARVISExtractedPage(
                    pageNumber: nil,
                    text: String(cleaned.prefix(maximumExtractedCharacters))
                )
            ]
        }

        guard !pages.isEmpty else { throw JARVISKnowledgeError.emptyDocument }
        return JARVISExtractedDocument(fileName: fileName, fileSizeBytes: fileSize, pages: pages)
    }
}

enum JARVISKnowledgeError: Error, LocalizedError {
    case unsupportedFormat
    case fileTooLarge
    case invalidDocument
    case emptyDocument
    case tooManyDocuments
    case vaultUnavailable
    case persistenceFailed

    var errorDescription: String? {
        switch self {
        case .unsupportedFormat:
            return "Supported local knowledge files: PDF, TXT, Markdown, JSON, CSV and TSV."
        case .fileTooLarge:
            return "The file exceeds the 25 MB import limit or is empty."
        case .invalidDocument:
            return "The selected file could not be safely decoded."
        case .emptyDocument:
            return "No extractable text was found in this document."
        case .tooManyDocuments:
            return "The local knowledge library is limited to 50 documents."
        case .vaultUnavailable:
            return "The encrypted knowledge vault is unavailable; the existing data was preserved."
        case .persistenceFailed:
            return "The document could not be saved to the encrypted local knowledge vault."
        }
    }
}

/// Offline-first document knowledge base. Only extracted chunks and source
/// metadata are retained; original files stay in the user's Files/iCloud location.
@MainActor
final class LocalKnowledgeManager: ObservableObject {
    static let shared = LocalKnowledgeManager()

    @Published private(set) var documents: [JARVISKnowledgeDocument] = []
    @Published private(set) var isImporting = false
    @Published var lastError: String?

    private let vaultURL: URL
    private let vaultPurpose = "local-document-knowledge"
    private var chunks: [JARVISKnowledgeChunk] = []
    private var hasLoaded = false
    private var vaultReadFailed = false

    private let maximumDocuments = 50
    private let maximumChunks = 2_000
    private let chunkCharacters = 1_000
    private let overlapCharacters = 160

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        vaultURL = docs.appendingPathComponent("local_knowledge.vault", isDirectory: false)
    }

    private func ensureLoaded() {
        guard !hasLoaded else { return }

        guard FileManager.default.fileExists(atPath: vaultURL.path) else {
            documents = []
            chunks = []
            hasLoaded = true
            vaultReadFailed = false
            return
        }

        do {
            let data = try JARVISLocalVault.read(from: vaultURL, purpose: vaultPurpose)
            let payload = try JSONDecoder().decode(KnowledgeVaultPayload.self, from: data)
            documents = payload.documents
            chunks = payload.chunks
            vaultReadFailed = false
            hasLoaded = true
            lastError = nil
        } catch {
            // Keep this retryable: a Keychain key may be unavailable until first unlock.
            vaultReadFailed = true
            hasLoaded = false
            lastError = "Encrypted local knowledge is locked or unreadable: \(error.localizedDescription)"
        }
    }

    @discardableResult
    private func save() -> Bool {
        guard hasLoaded, !vaultReadFailed else {
            lastError = JARVISKnowledgeError.vaultUnavailable.localizedDescription
            return false
        }
        do {
            let payload = KnowledgeVaultPayload(documents: documents, chunks: chunks)
            let data = try JSONEncoder().encode(payload)
            try JARVISLocalVault.write(data, to: vaultURL, purpose: vaultPurpose)
            lastError = nil
            return true
        } catch {
            lastError = "Encrypted knowledge save failed: \(error.localizedDescription)"
            return false
        }
    }

    /// Import one or more user-selected files, extract bounded text, split it
    /// into overlapping chunks and persist them encrypted on this iPhone.
    @discardableResult
    func importDocuments(from urls: [URL]) async throws -> Int {
        ensureLoaded()
        guard hasLoaded, !vaultReadFailed else {
            throw JARVISKnowledgeError.vaultUnavailable
        }
        guard documents.count + urls.count <= maximumDocuments else {
            throw JARVISKnowledgeError.tooManyDocuments
        }
        guard !isImporting else { throw JARVISKnowledgeError.persistenceFailed }

        isImporting = true
        defer { isImporting = false }

        var importedCount = 0
        for url in urls {
            let extracted = try await Task.detached(priority: .utility) {
                try JARVISDocumentExtractor.extract(from: url)
            }.value

            let documentID = UUID().uuidString
            let newChunks = Self.makeChunks(
                documentID: documentID,
                fileName: extracted.fileName,
                pages: extracted.pages,
                maximumCharacters: chunkCharacters,
                overlapCharacters: overlapCharacters
            )
            guard !newChunks.isEmpty,
                  chunks.count + newChunks.count <= maximumChunks else {
                throw JARVISKnowledgeError.fileTooLarge
            }

            let document = JARVISKnowledgeDocument(
                id: documentID,
                fileName: extracted.fileName,
                fileSizeBytes: extracted.fileSizeBytes,
                importedAt: Date(),
                chunkCount: newChunks.count
            )
            documents.append(document)
            chunks.append(contentsOf: newChunks)

            guard save() else {
                documents.removeAll { $0.id == documentID }
                chunks.removeAll { $0.documentID == documentID }
                throw JARVISKnowledgeError.persistenceFailed
            }
            importedCount += 1
        }
        return importedCount
    }

    func deleteDocument(id: String) {
        ensureLoaded()
        guard hasLoaded, !vaultReadFailed else {
            lastError = JARVISKnowledgeError.vaultUnavailable.localizedDescription
            return
        }

        let oldDocuments = documents
        let oldChunks = chunks
        documents.removeAll { $0.id == id }
        chunks.removeAll { $0.documentID == id }

        if !save() {
            documents = oldDocuments
            chunks = oldChunks
        }
    }

    var documentCount: Int {
        ensureLoaded()
        return documents.count
    }

    /// Local BM25 retrieval. Source filename and optional PDF page number are
    /// retained so the model can identify where evidence came from.
    func searchKnowledge(query: String, limit: Int = 4) -> [JARVISKnowledgeHit] {
        ensureLoaded()
        guard hasLoaded, !vaultReadFailed else { return [] }

        let queryTokens = Self.tokens(query)
        guard !queryTokens.isEmpty, limit > 0, !chunks.isEmpty else { return [] }

        var documentFrequency: [String: Int] = [:]
        for chunk in chunks {
            for term in Set(Self.tokens(chunk.text)) {
                documentFrequency[term, default: 0] += 1
            }
        }

        let tokenized = chunks.map { (chunk: $0, tokens: Self.tokens($0.text)) }
        let averageLength = max(
            Double(tokenized.reduce(0) { $0 + $1.tokens.count }) / Double(tokenized.count),
            1.0
        )
        let totalDocuments = Double(tokenized.count)
        let uniqueTerms = Set(queryTokens)
        let k1 = 1.2
        let b = 0.75

        let hits: [JARVISKnowledgeHit] = tokenized.compactMap { entry in
            var frequencies: [String: Int] = [:]
            for term in entry.tokens {
                frequencies[term, default: 0] += 1
            }

            var score = 0.0
            for term in uniqueTerms {
                guard let frequency = frequencies[term],
                      let df = documentFrequency[term] else { continue }
                let inverse = log(1.0 + (totalDocuments - Double(df) + 0.5) / (Double(df) + 0.5))
                let tf = Double(frequency)
                let normalizedLength = Double(entry.tokens.count) / averageLength
                score += inverse * (tf * (k1 + 1.0)) / (tf + k1 * (1.0 - b + b * normalizedLength))
            }

            guard score > 0 else { return nil }
            let pageLabel = entry.chunk.pageNumber.map { " · page \($0)" } ?? ""
            let title = entry.chunk.fileName + pageLabel
            return JARVISKnowledgeHit(
                id: entry.chunk.id,
                fileName: title,
                pageNumber: entry.chunk.pageNumber,
                excerpt: String(entry.chunk.text.prefix(800)),
                relevanceScore: score
            )
        }

        return hits
            .sorted {
                if abs($0.relevanceScore - $1.relevanceScore) > 0.0001 {
                    return $0.relevanceScore > $1.relevanceScore
                }
                return $0.fileName.localizedCaseInsensitiveCompare($1.fileName) == .orderedAscending
            }
            .prefix(limit)
            .map { $0 }
    }

    private static func makeChunks(
        documentID: String,
        fileName: String,
        pages: [JARVISExtractedPage],
        maximumCharacters: Int,
        overlapCharacters: Int
    ) -> [JARVISKnowledgeChunk] {
        var output: [JARVISKnowledgeChunk] = []

        for page in pages {
            let text = page.text
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }

            var start = text.startIndex
            while start < text.endIndex, output.count < maximumChunks {
                let hardEnd = text.index(start, offsetBy: maximumCharacters, limitedBy: text.endIndex) ?? text.endIndex
                var end = hardEnd

                if hardEnd < text.endIndex {
                    let searchStart = text.index(hardEnd, offsetBy: -min(200, text.distance(from: start, to: hardEnd)))
                    if let boundary = text[searchStart..<hardEnd].lastIndex(where: { $0.isWhitespace || $0.isPunctuation }) {
                        let proposed = text.index(after: boundary)
                        if text.distance(from: start, to: proposed) >= maximumCharacters / 2 {
                            end = proposed
                        }
                    }
                }

                let chunkText = String(text[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !chunkText.isEmpty {
                    output.append(
                        JARVISKnowledgeChunk(
                            id: UUID().uuidString,
                            documentID: documentID,
                            fileName: fileName,
                            pageNumber: page.pageNumber,
                            text: chunkText
                        )
                    )
                }

                if end >= text.endIndex { break }
                let length = text.distance(from: start, to: end)
                let overlap = min(overlapCharacters, max(0, length - 1))
                let nextStart = text.index(end, offsetBy: -overlap)
                start = nextStart > start ? nextStart : end
            }
        }
        return output
    }

    private static func tokens(_ text: String) -> [String] {
        let normalized = text.lowercased().precomposedStringWithCanonicalMapping
        let tokenCharacters = CharacterSet.alphanumerics.union(.nonBaseCharacters)
        var result: [String] = []
        var current = ""

        for scalar in normalized.unicodeScalars {
            if tokenCharacters.contains(scalar) {
                current.unicodeScalars.append(scalar)
            } else if !current.isEmpty {
                result.append(current)
                current = ""
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }
}

private struct KnowledgeVaultPayload: Codable {
    let documents: [JARVISKnowledgeDocument]
    let chunks: [JARVISKnowledgeChunk]
}
