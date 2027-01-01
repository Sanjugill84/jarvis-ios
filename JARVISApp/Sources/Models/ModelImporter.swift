import CryptoKit
import Foundation
import UniformTypeIdentifiers

// MARK: - Import Errors

public enum ModelImportError: Error, LocalizedError, Sendable {
    case invalidFileType
    case notGGUFFile
    case securityScopeFailed
    case fileAccessDenied
    case copyFailed(String)
    case validationFailed(String)
    case duplicateModel(String)
    case insufficientSpace(requiredMB: Int64, availableMB: Int64)
    case catalogMatchFailed
    case metadataExtractionFailed

    public var errorDescription: String? {
        switch self {
        case .invalidFileType:
            return "Invalid file type. Only .gguf files are supported."
        case .notGGUFFile:
            return "The selected file is not a valid GGUF model (missing magic bytes)."
        case .securityScopeFailed:
            return "Failed to access the selected file. Please try again."
        case .fileAccessDenied:
            return "Access to the file was denied."
        case .copyFailed(let message):
            return "Failed to copy model file: \(message)"
        case .validationFailed(let message):
            return "Model validation failed: \(message)"
        case .duplicateModel(let name):
            return "A model named '\(name)' already exists."
        case .insufficientSpace(let required, let available):
            return "Not enough space: need \(required) MB, only \(available) MB available."
        case .catalogMatchFailed:
            return "Could not match model to catalog. Manual configuration may be needed."
        case .metadataExtractionFailed:
            return "Failed to extract model metadata from filename."
        }
    }
}

// MARK: - Import Result

/// Result of a model import operation.
public struct ImportResult: Sendable, Codable, Hashable {
    public let modelInfo: ModelInfo
    public let catalogMatch: CatalogMatch?
    public let warnings: [String]
    public let importedAt: Date

    public init(
        modelInfo: ModelInfo,
        catalogMatch: CatalogMatch? = nil,
        warnings: [String] = [],
        importedAt: Date = Date()
    ) {
        self.modelInfo = modelInfo
        self.catalogMatch = catalogMatch
        self.warnings = warnings
        self.importedAt = importedAt
    }

    // Manual Hashable conformance since ModelInfo may not be Hashable
    public func hash(into hasher: inout Hasher) {
        hasher.combine(modelInfo.id)
        hasher.combine(catalogMatch)
        hasher.combine(warnings)
        hasher.combine(importedAt)
    }

    public static func == (lhs: ImportResult, rhs: ImportResult) -> Bool {
        lhs.modelInfo.id == rhs.modelInfo.id &&
        lhs.catalogMatch == rhs.catalogMatch &&
        lhs.warnings == rhs.warnings &&
        lhs.importedAt == rhs.importedAt
    }
}

/// Catalog match information.
public struct CatalogMatch: Sendable, Codable, Hashable {
    public let catalogModel: CatalogModel
    public let matchedVariant: QuantizationVariant
    public let confidence: Double // 0-1
    public let matchType: MatchType

    public enum MatchType: String, Sendable, Codable {
        case exact      = "exact"      // Exact filename + SHA256 match
        case filename   = "filename"   // Filename match
        case heuristic  = "heuristic"  // Heuristic match from filename parsing
        case manual     = "manual"     // User-selected match
    }
}

// MARK: - Model Metadata

/// Extracted metadata from GGUF file or filename.
public struct ModelMetadata: Sendable, Codable, Hashable {
    public var fileName: String
    public var fileSize: Int64
    public var sha256: String
    public var ggufMagic: Bool
    public var architecture: String?
    public var parameterCount: String?
    public var quantization: QuantizationFormat?
    public var contextLength: Int?
    public var embeddingLength: Int?
    public var blockCount: Int?
    public var feedForwardLength: Int?
    public var attentionHeadCount: Int?
    public var attentionHeadCountKV: Int?
    public var ropeDimensionCount: Int?
    public var ropeFreqBase: Double?
    public var tokenizerModel: String?
    public var generalName: String?
    public var generalDescription: String?
    public var generalAuthor: String?
    public var generalLicense: String?
    public var tags: [String]

    public static let empty = ModelMetadata(
        fileName: "",
        fileSize: 0,
        sha256: "",
        ggufMagic: false,
        architecture: nil,
        parameterCount: nil,
        quantization: nil,
        contextLength: nil,
        embeddingLength: nil,
        blockCount: nil,
        feedForwardLength: nil,
        attentionHeadCount: nil,
        attentionHeadCountKV: nil,
        ropeDimensionCount: nil,
        ropeFreqBase: nil,
        tokenizerModel: nil,
        generalName: nil,
        generalDescription: nil,
        generalAuthor: nil,
        generalLicense: nil,
        tags: []
    )
    
    // Mutable copy for parser
    public init(
        fileName: String = "",
        fileSize: Int64 = 0,
        sha256: String = "",
        ggufMagic: Bool = false,
        architecture: String? = nil,
        parameterCount: String? = nil,
        quantization: QuantizationFormat? = nil,
        contextLength: Int? = nil,
        embeddingLength: Int? = nil,
        blockCount: Int? = nil,
        feedForwardLength: Int? = nil,
        attentionHeadCount: Int? = nil,
        attentionHeadCountKV: Int? = nil,
        ropeDimensionCount: Int? = nil,
        ropeFreqBase: Double? = nil,
        tokenizerModel: String? = nil,
        generalName: String? = nil,
        generalDescription: String? = nil,
        generalAuthor: String? = nil,
        generalLicense: String? = nil,
        tags: [String] = []
    ) {
        self.fileName = fileName
        self.fileSize = fileSize
        self.sha256 = sha256
        self.ggufMagic = ggufMagic
        self.architecture = architecture
        self.parameterCount = parameterCount
        self.quantization = quantization
        self.contextLength = contextLength
        self.embeddingLength = embeddingLength
        self.blockCount = blockCount
        self.feedForwardLength = feedForwardLength
        self.attentionHeadCount = attentionHeadCount
        self.attentionHeadCountKV = attentionHeadCountKV
        self.ropeDimensionCount = ropeDimensionCount
        self.ropeFreqBase = ropeFreqBase
        self.tokenizerModel = tokenizerModel
        self.generalName = generalName
        self.generalDescription = generalDescription
        self.generalAuthor = generalAuthor
        self.generalLicense = generalLicense
        self.tags = tags
    }
}

// MARK: - GGUF Parser

/// Minimal GGUF metadata parser for validation and info extraction.
public struct GGUFParser {
    /// GGUF magic bytes
    static let magicBytes: [UInt8] = [0x47, 0x47, 0x55, 0x46] // "GGUF"

    /// Parse GGUF header and metadata from file.
    public static func parseMetadata(from url: URL) throws -> ModelMetadata {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            throw ModelImportError.validationFailed("Cannot open file")
        }
        defer { try? handle.close() }

        // Read magic bytes
        guard let magic = try? handle.read(upToCount: 4),
              magic.count == 4,
              Array(magic) == magicBytes else {
            throw ModelImportError.notGGUFFile
        }

        // Read version (4 bytes, little endian)
        guard let versionData = try? handle.read(upToCount: 4), versionData.count == 4 else {
            throw ModelImportError.validationFailed("Cannot read version")
        }
        let version = versionData.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.bitPattern
        guard version >= 1 && version <= 3 else {
            throw ModelImportError.validationFailed("Unsupported GGUF version: \(version)")
        }

        // Read tensor count (8 bytes)
        guard let _ = try? handle.read(upToCount: 8) else {
            throw ModelImportError.validationFailed("Cannot read tensor count")
        }

        // Read metadata KV count (8 bytes)
        guard let kvCountData = try? handle.read(upToCount: 8), kvCountData.count == 8 else {
            throw ModelImportError.validationFailed("Cannot read KV count")
        }
        let kvCount = kvCountData.withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) }.bitPattern

        // Parse metadata key-value pairs
        var metadata = ModelMetadata(
            fileName: url.lastPathComponent,
            fileSize: Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0),
            sha256: "",
            ggufMagic: true
        )

        // Calculate SHA-256
        metadata.sha256 = try calculateSHA256(url)

        var dict: [String: Any] = [:]

        for _ in 0..<kvCount {
            // Read key length (8 bytes)
            guard let keyLenData = try? handle.read(upToCount: 8), keyLenData.count == 8 else { break }
            let keyLen = keyLenData.withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) }.bitPattern
            guard keyLen > 0 && keyLen < 1024 else { break }

            // Read key
            guard let keyData = try? handle.read(upToCount: Int(keyLen)), keyData.count == keyLen,
                  let key = String(data: keyData, encoding: .utf8) else { break }

            // Read value type (4 bytes)
            guard let typeData = try? handle.read(upToCount: 4), typeData.count == 4 else { break }
            let valueType = typeData.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.bitPattern

            // Read value based on type
            let value = try readGGUFValue(handle: handle, type: valueType)
            dict[key] = value
        }

        // Extract known fields
        let architecture = dict["general.architecture"] as? String
        let generalName = dict["general.name"] as? String
        let generalDescription = dict["general.description"] as? String
        let generalAuthor = dict["general.author"] as? String
        let generalLicense = dict["general.license"] as? String
        
        metadata = ModelMetadata(
            fileName: metadata.fileName,
            fileSize: metadata.fileSize,
            sha256: metadata.sha256,
            ggufMagic: metadata.ggufMagic,
            architecture: architecture,
            parameterCount: metadata.parameterCount,
            quantization: metadata.quantization,
            contextLength: metadata.contextLength,
            embeddingLength: metadata.embeddingLength,
            blockCount: metadata.blockCount,
            feedForwardLength: metadata.feedForwardLength,
            attentionHeadCount: metadata.attentionHeadCount,
            attentionHeadCountKV: metadata.attentionHeadCountKV,
            ropeDimensionCount: metadata.ropeDimensionCount,
            ropeFreqBase: metadata.ropeFreqBase,
            tokenizerModel: metadata.tokenizerModel,
            generalName: generalName,
            generalDescription: generalDescription,
            generalAuthor: generalAuthor,
            generalLicense: generalLicense,
            tags: metadata.tags
        )

        // Extract all fields
        let parameterCount: String?
        if let paramCount = dict["llama.parameter_count"] as? UInt64 {
            parameterCount = formatParameterCount(paramCount)
        } else if let paramCount = dict["general.parameter_count"] as? UInt64 {
            parameterCount = formatParameterCount(paramCount)
        } else {
            parameterCount = metadata.parameterCount
        }

        let quantization = (dict["general.quantization_version"] as? String).flatMap(ModelInfo.ModelFormat.init(rawValue:))
            ?? (dict["general.file_type"] as? UInt32).flatMap { ModelInfo.ModelFormat.fromGGMLType($0) }
            ?? metadata.quantization

        let contextLength = (dict["llama.context_length"] as? UInt32).map(Int.init)
            ?? (dict["general.context_length"] as? UInt32).map(Int.init)
            ?? metadata.contextLength

        let embeddingLength = (dict["llama.embedding_length"] as? UInt32).map(Int.init) ?? metadata.embeddingLength
        let blockCount = (dict["llama.block_count"] as? UInt32).map(Int.init) ?? metadata.blockCount
        let feedForwardLength = (dict["llama.feed_forward_length"] as? UInt32).map(Int.init) ?? metadata.feedForwardLength
        let attentionHeadCount = (dict["llama.attention.head_count"] as? UInt32).map(Int.init) ?? metadata.attentionHeadCount
        let attentionHeadCountKV = (dict["llama.attention.head_count_kv"] as? UInt32).map(Int.init) ?? metadata.attentionHeadCountKV
        let ropeDimensionCount = (dict["llama.rope.dimension_count"] as? UInt32).map(Int.init) ?? metadata.ropeDimensionCount
        let ropeFreqBase = (dict["llama.rope.freq_base"] as? Double) ?? metadata.ropeFreqBase
        let tokenizerModel = dict["tokenizer.ggml.model"] as? String ?? metadata.tokenizerModel

        // Extract tags
        let tags: [String]
        if let tagArray = dict["general.tags"] as? [String] {
            tags = tagArray
        } else if let tagStr = dict["general.tags"] as? String {
            tags = tagStr.split(separator: ",").map { String($0).trimmingCharacters(in: .whitespaces) }
        } else {
            tags = metadata.tags
        }

        // Return final metadata
        return ModelMetadata(
            fileName: metadata.fileName,
            fileSize: metadata.fileSize,
            sha256: metadata.sha256,
            ggufMagic: metadata.ggufMagic,
            architecture: architecture,
            parameterCount: parameterCount,
            quantization: quantization,
            contextLength: contextLength,
            embeddingLength: embeddingLength,
            blockCount: blockCount,
            feedForwardLength: feedForwardLength,
            attentionHeadCount: attentionHeadCount,
            attentionHeadCountKV: attentionHeadCountKV,
            ropeDimensionCount: ropeDimensionCount,
            ropeFreqBase: ropeFreqBase,
            tokenizerModel: tokenizerModel,
            generalName: generalName,
            generalDescription: generalDescription,
            generalAuthor: generalAuthor,
            generalLicense: generalLicense,
            tags: tags
        )
    }

    private static func readGGUFValue(handle: FileHandle, type: UInt32) throws -> Any {
        switch type {
        case 0: // uint8
            guard let data = try? handle.read(upToCount: 1), data.count == 1 else { throw ModelImportError.validationFailed("Read uint8") }
            return data[0]
        case 1: // int8
            guard let data = try? handle.read(upToCount: 1), data.count == 1 else { throw ModelImportError.validationFailed("Read int8") }
            return Int8(bitPattern: data[0])
        case 2: // uint16
            guard let data = try? handle.read(upToCount: 2), data.count == 2 else { throw ModelImportError.validationFailed("Read uint16") }
            return data.withUnsafeBytes { $0.loadUnaligned(as: UInt16.self) }.bitPattern
        case 3: // int16
            guard let data = try? handle.read(upToCount: 2), data.count == 2 else { throw ModelImportError.validationFailed("Read int16") }
            return Int16(bitPattern: data.withUnsafeBytes { $0.loadUnaligned(as: UInt16.self) }.bitPattern)
        case 4: // uint32
            guard let data = try? handle.read(upToCount: 4), data.count == 4 else { throw ModelImportError.validationFailed("Read uint32") }
            return data.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.bitPattern
        case 5: // int32
            guard let data = try? handle.read(upToCount: 4), data.count == 4 else { throw ModelImportError.validationFailed("Read int32") }
            return Int32(bitPattern: data.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.bitPattern)
        case 6: // float32
            guard let data = try? handle.read(upToCount: 4), data.count == 4 else { throw ModelImportError.validationFailed("Read float32") }
            return data.withUnsafeBytes { $0.loadUnaligned(as: Float32.self) }.bitPattern
        case 7: // bool
            guard let data = try? handle.read(upToCount: 1), data.count == 1 else { throw ModelImportError.validationFailed("Read bool") }
            return data[0] != 0
        case 8: // string
            guard let lenData = try? handle.read(upToCount: 8), lenData.count == 8 else { throw ModelImportError.validationFailed("Read string len") }
            let len = lenData.withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) }.bitPattern
            guard len > 0 && len < 1024*1024 else { throw ModelImportError.validationFailed("Invalid string len") }
            guard let data = try? handle.read(upToCount: Int(len)), data.count == len,
                  let str = String(data: data, encoding: .utf8) else { throw ModelImportError.validationFailed("Read string") }
            return str
        case 9: // array
            guard let lenData = try? handle.read(upToCount: 8), lenData.count == 8 else { throw ModelImportError.validationFailed("Read array len") }
            let len = lenData.withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) }.bitPattern
            guard let typeData = try? handle.read(upToCount: 4), typeData.count == 4 else { throw ModelImportError.validationFailed("Read array type") }
            let elemType = typeData.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }.bitPattern
            var array: [Any] = []
            for _ in 0..<len {
                array.append(try readGGUFValue(handle: handle, type: elemType))
            }
            return array
        case 10: // uint64
            guard let data = try? handle.read(upToCount: 8), data.count == 8 else { throw ModelImportError.validationFailed("Read uint64") }
            return data.withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) }.bitPattern
        case 11: // int64
            guard let data = try? handle.read(upToCount: 8), data.count == 8 else { throw ModelImportError.validationFailed("Read int64") }
            return Int64(bitPattern: data.withUnsafeBytes { $0.loadUnaligned(as: UInt64.self) }.bitPattern)
        case 12: // float64
            guard let data = try? handle.read(upToCount: 8), data.count == 8 else { throw ModelImportError.validationFailed("Read float64") }
            return data.withUnsafeBytes { $0.loadUnaligned(as: Float64.self) }.bitPattern
        default:
            throw ModelImportError.validationFailed("Unknown GGUF value type: \(type)")
        }
    }

    private static func calculateSHA256(_ url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }

        var hasher = SHA256()
        let chunkSize = 1024 * 1024 // 1MB chunks
        while let chunk = try handle.read(upToCount: chunkSize), !chunk.isEmpty {
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func formatParameterCount(_ count: UInt64) -> String {
        if count >= 1_000_000_000 {
            return String(format: "%.1fB", Double(count) / 1_000_000_000)
        } else if count >= 1_000_000 {
            return String(format: "%.1fM", Double(count) / 1_000_000)
        } else {
            return "\(count)"
        }
    }
}

extension QuantizationFormat {
    /// Create from GGML file type enum.
    static func fromGGMLType(_ type: UInt32) -> QuantizationFormat? {
        // GGML quantization types
        switch type {
        case 2: return .GGMLQuantization.q4_0  // Q4_0
        case 3: return .GGMLQuantization.q4_1  // Q4_1
        case 8: return .q8_0  // Q8_0
        case 10: return .GGMLQuantization.q5_0 // Q5_0
        case 11: return .GGMLQuantization.q5_1 // Q5_1
        case 13: return .q2K  // Q2_K
        case 14: return .q3KM // Q3_K_M
        case 15: return .q4KM // Q4_K_M
        case 16: return .q5KM // Q5_K_M
        case 17: return .q6K  // Q6_K
        case 18: return .iq4XS // IQ4_XS
        case 19: return .iq4NL // IQ4_NL
        case 20: return .iq3XXS // IQ3_XXS
        default: return nil
        }
    }
}

// MARK: - Filename Parser

/// Parse model metadata from filename using heuristics.
public struct FilenameParser {
    public static func parse(_ filename: String) -> ModelMetadata {
        let ggufMagic = filename.lowercased().hasSuffix(".gguf")

        let name = filename
            .replacingOccurrences(of: ".gguf", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: ".GGUF", with: "")

        // Common patterns:
        // Model-Name-Quant.gguf
        // Model-Name-Q4_K_M.gguf
        // repo/Model-Name-Q4_K_M.gguf

        var working = name
        var quantization: QuantizationFormat? = nil

        // Extract quantization
        for quant in ModelInfo.ModelFormat.allCases {
            let patterns = [
                "-\(quant.rawValue)",
                "_\(quant.rawValue)",
                ".\(quant.rawValue)",
                "\(quant.rawValue)"
            ]
            for pattern in patterns {
                if working.uppercased().contains(pattern.uppercased()) {
                    quantization = quant
                    working = working.replacingOccurrences(of: pattern, with: "", options: .caseInsensitive)
                    break
                }
            }
            if quantization != nil { break }
        }

        // Extract parameter count (e.g., "7b", "1.5b", "700m")
        var parameterCount: String? = nil
        let paramPattern = #"(\d+(?:\.\d+)?)\s*([bm])"#
        if let regex = try? NSRegularExpression(pattern: paramPattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: working, range: NSRange(working.startIndex..., in: working)),
           let numRange = Range(match.range(at: 1), in: working),
           let unitRange = Range(match.range(at: 2), in: working) {
            let num = Double(working[numRange]) ?? 0
            let unit = working[unitRange].lowercased()
            if unit == "b" {
                parameterCount = String(format: "%.1fB", num)
            } else if unit == "m" {
                parameterCount = String(format: "%.0fM", num)
            }
        }

        // Remaining is likely model name
        let generalName = working
            .replacingOccurrences(of: "-", with: " ")
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        // Try to detect architecture from name
        let lower = name.lowercased()
        var architecture: String? = nil
        if lower.contains("qwen") { architecture = "qwen" }
        else if lower.contains("llama") { architecture = "llama" }
        else if lower.contains("gemma") { architecture = "gemma" }
        else if lower.contains("lfm") || lower.contains("liquid") { architecture = "lfm" }
        else if lower.contains("mistral") { architecture = "mistral" }
        else if lower.contains("phi") { architecture = "phi" }

        return ModelMetadata(
            fileName: filename,
            fileSize: 0,
            sha256: "",
            ggufMagic: ggufMagic,
            architecture: architecture,
            parameterCount: parameterCount,
            quantization: quantization,
            contextLength: nil,
            embeddingLength: nil,
            blockCount: nil,
            feedForwardLength: nil,
            attentionHeadCount: nil,
            attentionHeadCountKV: nil,
            ropeDimensionCount: nil,
            ropeFreqBase: nil,
            tokenizerModel: nil,
            generalName: generalName,
            generalDescription: nil,
            generalAuthor: nil,
            generalLicense: nil,
            tags: []
        )
    }
}

// MARK: - Model Importer

/// Handles importing models from Files app, AirDrop, or Share Sheet.
@MainActor
public final class ModelImporter: ObservableObject, Sendable {
    public static let shared = ModelImporter()

    @Published public private(set) var isImporting = false
    @Published public private(set) var importProgress: Double = 0
    @Published public private(set) var lastResult: ImportResult?
    @Published public private(set) var lastError: ModelImportError?

    private let modelsDirectory: URL
    private let fileManager = FileManager.default

    private init() {
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.modelsDirectory = docs.appendingPathComponent("Models", isDirectory: true)
        try? fileManager.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Public API

    /// Import a model from a security-scoped URL (Files app, AirDrop, Share Sheet).
    @discardableResult
    public func importModel(from url: URL, allowOverwrite: Bool = false) async throws -> ImportResult {
        isImporting = true
        importProgress = 0
        lastError = nil
        defer { isImporting = false; importProgress = 0 }

        // Validate file extension
        guard url.pathExtension.lowercased() == "gguf" else {
            throw ModelImportError.invalidFileType
        }

        importProgress = 0.1

        // Start security-scoped access
        let didStart = url.startAccessingSecurityScopedResource()
        guard didStart else {
            throw ModelImportError.securityScopeFailed
        }
        defer {
            if didStart { url.stopAccessingSecurityScopedResource() }
        }

        importProgress = 0.2

        // Check disk space
        let fileSize = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let requiredMB = (fileSize + 100_000_000) / 1_048_576
        let availableMB = availableDiskMB()
        if availableMB > 0 && availableMB < requiredMB {
            throw ModelImportError.insufficientSpace(requiredMB: requiredMB, availableMB: availableMB)
        }

        importProgress = 0.3

        // Validate GGUF magic bytes
        guard hasGGUFMagic(at: url) else {
            throw ModelImportError.notGGUFFile
        }

        importProgress = 0.4

        // Parse metadata from file
        let fileMetadata: ModelMetadata
        do {
            fileMetadata = try GGUFParser.parseMetadata(from: url)
        } catch {
            // Fallback to filename parsing
            fileMetadata = FilenameParser.parse(url.lastPathComponent)
        }

        importProgress = 0.5

        // Determine destination
        let destURL = modelsDirectory.appendingPathComponent(url.lastPathComponent)
        let samePath = url.standardizedFileURL.path == destURL.standardizedFileURL.path

        if samePath {
            // File already in models directory
            importProgress = 0.8
        } else {
            // Copy to models directory
            let stagingURL = destURL.appendingPathExtension("part")
            try await copyWithProgress(from: url, to: stagingURL) { progress in
                self.importProgress = 0.5 + progress * 0.3
            }

            // Validate copied file
            guard hasGGUFMagic(at: stagingURL) else {
                try? fileManager.removeItem(at: stagingURL)
                throw ModelImportError.validationFailed("Copied file is not a valid GGUF model")
            }

            // Handle existing file
            if fileManager.fileExists(atPath: destURL.path) {
                if allowOverwrite {
                    try fileManager.removeItem(at: destURL)
                } else {
                    try? fileManager.removeItem(at: stagingURL)
                    throw ModelImportError.duplicateModel(destURL.lastPathComponent)
                }
            }

            try fileManager.moveItem(at: stagingURL, to: destURL)
            importProgress = 0.8
        }

        // Match with catalog
        let catalogMatch = findCatalogMatch(for: destURL, fileMetadata: fileMetadata)

        importProgress = 0.9

        // Create ModelInfo
        let modelInfo = createModelInfo(
            for: destURL,
            fileMetadata: fileMetadata,
            catalogMatch: catalogMatch
        )

        let result = ImportResult(
            modelInfo: modelInfo,
            catalogMatch: catalogMatch,
            warnings: generateWarnings(fileMetadata: fileMetadata, catalogMatch: catalogMatch)
        )

        lastResult = result
        importProgress = 1.0
        return result
    }

    /// Import multiple models.
    public func importModels(from urls: [URL]) async throws -> [ImportResult] {
        var results: [ImportResult] = []
        for (index, url) in urls.enumerated() {
            do {
                let result = try await importModel(from: url)
                results.append(result)
            } catch {
                // Continue with other files
                print("Failed to import \(url.lastPathComponent): \(error)")
            }
        }
        return results
    }

    /// Validate a model file without importing.
    public func validateModel(at url: URL) async throws -> ModelMetadata {
        let didStart = url.startAccessingSecurityScopedResource()
        defer { if didStart { url.stopAccessingSecurityScopedResource() } }

        guard hasGGUFMagic(at: url) else {
            throw ModelImportError.notGGUFFile
        }

        return try GGUFParser.parseMetadata(from: url)
    }

    /// Get available disk space in MB.
    public func availableDiskMB() -> Int64 {
        guard let values = try? modelsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let capacity = values.volumeAvailableCapacityForImportantUsage else {
            return -1
        }
        return Int64(capacity) / 1_048_576
    }

    // MARK: - Private Methods

    private func copyWithProgress(
        from source: URL,
        to destination: URL,
        progressHandler: @escaping (Double) -> Void
    ) async throws {
        let fileSize = (try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard fileSize > 0 else { return }

        try await Task.detached(priority: .utility) {
            let sourceHandle = try FileHandle(forReadingFrom: source)
            defer { try? sourceHandle.close() }

            try self.fileManager.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            if self.fileManager.fileExists(atPath: destination.path) {
                try self.fileManager.removeItem(at: destination)
            }
            self.fileManager.createFile(atPath: destination.path, contents: nil)
            let destHandle = try FileHandle(forWritingTo: destination)
            defer { try? destHandle.close() }

            let bufferSize = 1024 * 1024 // 1MB
            var totalRead: Int64 = 0

            while let chunk = try sourceHandle.read(upToCount: bufferSize), !chunk.isEmpty {
                try destHandle.write(contentsOf: chunk)
                totalRead += Int64(chunk.count)
                let progress = Double(totalRead) / Double(fileSize)
                await Task { @MainActor in progressHandler(progress) }.value
            }
        }.value
    }

    private func findCatalogMatch(for url: URL, fileMetadata: ModelMetadata) -> CatalogMatch? {
        let fileName = url.lastPathComponent.lowercased()

        // 1. Exact match by filename in catalog
        if let catalogModel = ModelCatalog.model(matchingFileName: fileName),
           let variant = catalogModel.variants.first(where: { $0.fileName.lowercased() == fileName }) {
            let shaMatch = !variant.sha256.isEmpty && !fileMetadata.sha256.isEmpty &&
                          variant.sha256.lowercased() == fileMetadata.sha256.lowercased()
            return CatalogMatch(
                catalogModel: catalogModel,
                matchedVariant: variant,
                confidence: shaMatch ? 1.0 : 0.9,
                matchType: shaMatch ? .exact : .filename
            )
        }

        // 2. Heuristic match by name and quantization
        if let name = fileMetadata.generalName,
           let quant = fileMetadata.quantization {
            for catalogModel in ModelCatalog.models {
                // Check family match
                let familyMatch = catalogModel.family.lowercased().contains(name.lowercased()) ||
                                 name.lowercased().contains(catalogModel.family.lowercased())

                if familyMatch,
                   let variant = catalogModel.variants.first(where: { $0.quantization == quant }) {
                    return CatalogMatch(
                        catalogModel: catalogModel,
                        matchedVariant: variant,
                        confidence: 0.7,
                        matchType: .heuristic
                    )
                }
            }
        }

        // 3. Architecture-based match
        if let arch = fileMetadata.architecture,
           let quant = fileMetadata.quantization {
            for catalogModel in ModelCatalog.models {
                if catalogModel.family.lowercased().contains(arch) ||
                   arch.contains(catalogModel.family.lowercased()) {
                    if let variant = catalogModel.variants.first(where: { $0.quantization == quant }) {
                        return CatalogMatch(
                            catalogModel: catalogModel,
                            matchedVariant: variant,
                            confidence: 0.5,
                            matchType: .heuristic
                        )
                    }
                }
            }
        }

        return nil
    }

    private func createModelInfo(
        for url: URL,
        fileMetadata: ModelMetadata,
        catalogMatch: CatalogMatch?
    ) -> ModelInfo {
        let sizeMB = Double(fileMetadata.fileSize) / 1_048_576

        if let match = catalogMatch {
            return ModelInfo(
                id: match.catalogModel.id,
                name: match.catalogModel.name,
                format: .gguf,
                sizeMB: sizeMB,
                isLocal: true,
                isLoaded: false,
                localURL: url,
                downloadURL: match.matchedVariant.downloadURL?.absoluteString,
                contextLength: match.catalogModel.contextLength,
                supportsVision: match.catalogModel.supportsVision,
                supportsTools: match.catalogModel.supportsTools,
                supportsReasoning: match.catalogModel.supportsReasoning,
                quantization: match.matchedVariant.quantization.rawValue,
                parameterCount: nil,
                architecture: fileMetadata.architecture,
                description: match.catalogModel.notes,
                hfRepo: match.matchedVariant.repo,
                sha256: match.matchedVariant.sha256
            )
        }

        // Fallback: create from file metadata
        let name = fileMetadata.generalName ?? url.deletingPathExtension().lastPathComponent
        let quant = fileMetadata.quantization?.rawValue ?? "Unknown"
        let paramCount = fileMetadata.parameterCount ?? "Unknown"
        let id = name.lowercased().replacingOccurrences(of: " ", with: "-")

        return ModelInfo(
            id: id,
            name: name,
            format: .gguf,
            sizeMB: sizeMB,
            isLocal: true,
            isLoaded: false,
            localURL: url,
            downloadURL: nil,
            contextLength: fileMetadata.contextLength ?? 4096,
            supportsVision: false,
            supportsTools: false,
            supportsReasoning: false,
            quantization: quant,
            parameterCount: nil,
            architecture: fileMetadata.architecture,
            description: fileMetadata.generalDescription,
            hfRepo: nil,
            sha256: fileMetadata.sha256.isEmpty ? nil : fileMetadata.sha256
        )
    }

    private func generateWarnings(fileMetadata: ModelMetadata, catalogMatch: CatalogMatch?) -> [String] {
        var warnings: [String] = []

        if catalogMatch == nil {
            warnings.append("Model not found in catalog. Capabilities (tools, vision, reasoning) may not be configured correctly.")
        } else if catalogMatch!.confidence < 0.8 {
            warnings.append("Catalog match confidence is low (\(Int(catalogMatch!.confidence * 100))%). Verify model capabilities manually.")
        }

        if fileMetadata.quantization == nil {
            warnings.append("Could not detect quantization from file. Using filename heuristic.")
        }

        if fileMetadata.parameterCount == nil {
            warnings.append("Could not detect parameter count.")
        }

        if fileMetadata.contextLength == nil {
            warnings.append("Context length not found in metadata. Defaulting to 4096.")
        }

        if !fileMetadata.ggufMagic {
            warnings.append("File does not have valid GGUF magic bytes.")
        }

        return warnings
    }
}

// MARK: - Import UI Helpers

/// Supported UTTypes for model import.
public extension UTType {
    static let gguf = UTType(importedAs: "com.gguf.model", conformingTo: .data) ?? .data
}

/// Document picker configuration for model import.
public struct ModelDocumentPickerConfig {
    public let allowedContentTypes: [UTType]
    public let allowsMultipleSelection: Bool
    public let prompt: String

    public static let `default` = ModelDocumentPickerConfig(
        allowedContentTypes: [.gguf, .data],
        allowsMultipleSelection: true,
        prompt: "Select GGUF model files to import"
    )
}

/// Share sheet activity item provider for model export.
public struct ModelShareProvider: Sendable {
    public let url: URL
    public let title: String

    public init(url: URL, title: String) {
        self.url = url
        self.title = title
    }
}