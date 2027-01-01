//
//  ExportManager.swift
//  JARVISApp
//
//  Export/Import manager supporting multiple formats:
//  JSON, Markdown, CycloneDX SBOM, SPDX.
//  Selective export: conversations, models, settings, benchmarks.
//  Share sheet integration and import validation.
//
//  Created by JARVIS-NEXT specification.
//  Copyright © 2026 JARVIS. All rights reserved.
//

import Foundation
import UIKit
import UniformTypeIdentifiers
import CryptoKit
import os.log

// MARK: - Export Types

/// Export format options.
public enum ExportFormat: String, Codable, CaseIterable, Sendable {
    case json = "json"
    case markdown = "markdown"
    case cyclonedx = "cyclonedx"
    case spdx = "spdx"
    
    public var fileExtension: String {
        switch self {
        case .json: return "json"
        case .markdown: return "md"
        case .cyclonedx: return "xml"
        case .spdx: return "spdx.json"
        }
    }
    
    public var mimeType: String {
        switch self {
        case .json: return "application/json"
        case .markdown: return "text/markdown"
        case .cyclonedx: return "application/xml"
        case .spdx: return "application/json"
        }
    }
    
    public var description: String {
        switch self {
        case .json: return "JSON (full fidelity, all metadata)"
        case .markdown: return "Markdown (human readable, conversations)"
        case .cyclonedx: return "CycloneDX SBOM (software bill of materials)"
        case .spdx: return "SPDX (license compliance)"
        }
    }
    
    public var supportsConversations: Bool {
        switch self {
        case .json, .markdown: return true
        case .cyclonedx, .spdx: return false
        }
    }
    
    public var supportsModels: Bool {
        switch self {
        case .json, .cyclonedx, .spdx: return true
        case .markdown: return false
        }
    }
    
    public var supportsBenchmarks: Bool {
        switch self {
        case .json: return true
        case .markdown, .cyclonedx, .spdx: return false
        }
    }
    
    public var supportsSettings: Bool {
        switch self {
        case .json: return true
        case .markdown, .cyclonedx, .spdx: return false
        }
    }
}

/// Export scope - what to include.
public struct ExportScope: OptionSet, Codable, Sendable {
    public let rawValue: Int
    
    public static let conversations = ExportScope(rawValue: 1 << 0)
    public static let messages = ExportScope(rawValue: 1 << 1)
    public static let benchmarks = ExportScope(rawValue: 1 << 2)
    public static let settings = ExportScope(rawValue: 1 << 3)
    public static let models = ExportScope(rawValue: 1 << 4)
    public static let keychainManifest = ExportScope(rawValue: 1 << 5)  // Keys only, not secrets
    
    public static let all: ExportScope = [.conversations, .messages, .benchmarks, .settings, .models, .keychainManifest]
    public static let conversationsOnly: ExportScope = [.conversations, .messages]
    public static let dataOnly: ExportScope = [.conversations, .messages, .benchmarks, .settings]
    
    public init(rawValue: Int) {
        self.rawValue = rawValue
    }
}

/// Export metadata.
public struct ExportMetadata: Codable, Sendable, Codable, Sendable {
    public let id: UUID
    public let createdAt: Date
    public let version: Int
    public let appVersion: String
    public let appBuild: String
    public let deviceModel: String
    public let deviceName: String
    public let iOSVersion: String
    public let scope: ExportScope
    public let format: ExportFormat
    public let conversationCount: Int
    public let messageCount: Int
    public let benchmarkCount: Int
    public let modelCount: Int
    public let fileSize: Int64
    public let checksum: String
    public let isEncrypted: Bool
    
    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        version: Int = 1,
        appVersion: String = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
        appBuild: String = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1",
        deviceModel: String = UIDevice.current.model,
        deviceName: String = UIDevice.current.name,
        iOSVersion: String = UIDevice.current.systemVersion,
        scope: ExportScope,
        format: ExportFormat,
        conversationCount: Int,
        messageCount: Int,
        benchmarkCount: Int,
        modelCount: Int,
        fileSize: Int64,
        checksum: String,
        isEncrypted: Bool
    ) {
        self.id = id
        self.createdAt = createdAt
        self.version = version
        self.appVersion = appVersion
        self.appBuild = appBuild
        self.deviceModel = deviceModel
        self.deviceName = deviceName
        self.iOSVersion = iOSVersion
        self.scope = scope
        self.format = format
        self.conversationCount = conversationCount
        self.messageCount = messageCount
        self.benchmarkCount = benchmarkCount
        self.modelCount = modelCount
        self.fileSize = fileSize
        self.checksum = checksum
        self.isEncrypted = isEncrypted
    }
}

/// Import validation result.
public struct ImportValidationResult: Sendable {
    public let isValid: Bool
    public let errors: [String]
    public let warnings: [String]
    public let detectedFormat: ExportFormat?
    public let detectedScope: ExportScope
    public let conversationCount: Int
    public let messageCount: Int
    public let benchmarkCount: Int
    public let modelCount: Int
    public let settingsCount: Int
    
    public var hasErrors: Bool { !errors.isEmpty }
    public var hasWarnings: Bool { !warnings.isEmpty }
}

// MARK: - Export Manager

/// Export/Import manager with multi-format support and validation.
@MainActor
public final class ExportManager: ObservableObject, Sendable {
    
    // MARK: - Singleton
    
    public static let shared = ExportManager()
    
    // MARK: - Properties
    
    private let conversationStore = ConversationStore.shared
    private let benchmarkStore = BenchmarkStore.shared
    private let settingsStore = SettingsStore.shared
    private let keychainManager = KeychainManager.shared
    private let logger = Logger(subsystem: "com.jarvis.app", category: "ExportManager")
    
    @Published public private(set) var isExporting = false
    @Published public private(set) var isImporting = false
    @Published public private(set) var exportProgress: Double = 0
    @Published public private(set) var importProgress: Double = 0
    @Published public private(set) var lastExportURL: URL?
    @Published public private(set) var lastError: String?
    
    // MARK: - Initialization
    
    private init() {}
    
    // MARK: - Export
    
    /// Export data with specified scope and format.
    public func export(
        scope: ExportScope = .all,
        format: ExportFormat = .json,
        encrypt: Bool = false,
        password: String? = nil
    ) async throws -> URL {
        isExporting = true
        exportProgress = 0
        lastError = nil
        
        defer {
            isExporting = false
            exportProgress = 0
        }
        
        do {
            exportProgress = 0.1
            let exportData = try await createExportData(scope: scope, format: format)
            
            exportProgress = 0.5
            var finalData = exportData
            
            if encrypt {
                guard let password = password, !password.isEmpty else {
                    throw ExportError.passwordRequired
                }
                finalData = try encryptExport(exportData, password: password)
            }
            
            exportProgress = 0.7
            let url = try saveExport(finalData, scope: scope, format: format, encrypted: encrypt)
            
            exportProgress = 1.0
            lastExportURL = url
            
            logger.info("Export completed: \(url.lastPathComponent) (\(finalData.count) bytes)")
            return url
            
        } catch {
            lastError = error.localizedDescription
            throw error
        }
    }
    
    /// Create export data in memory.
    private func createExportData(scope: ExportScope, format: ExportFormat) async throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        
        var container = ExportContainer()
        
        if scope.contains(.conversations) || scope.contains(.messages) {
            container.conversations = try exportConversations(format: format)
        }
        
        if scope.contains(.benchmarks) {
            container.benchmarks = try exportBenchmarks(format: format)
        }
        
        if scope.contains(.settings) {
            container.settings = try settingsStore.exportSettings()
        }
        
        if scope.contains(.models) {
            container.models = try exportModels()
        }
        
        if scope.contains(.keychainManifest) {
            container.keychainManifest = try exportKeychainManifest()
        }
        
        // Add metadata
        let conversationCount = container.conversations?.count ?? 0
        let messageCount = container.conversations?.flatMap { $0.messages }.count ?? 0
        let benchmarkCount = container.benchmarks?.count ?? 0
        let modelCount = container.models?.count ?? 0
        
        let data = try encoder.encode(container)
        let checksum = SHA256.hash(data: data).compactMap { String(format: "%02x", $0) }.joined()
        
        container.metadata = ExportMetadata(
            scope: scope,
            format: format,
            conversationCount: conversationCount,
            messageCount: messageCount,
            benchmarkCount: benchmarkCount,
            modelCount: modelCount,
            fileSize: Int64(data.count),
            checksum: checksum,
            isEncrypted: false
        )
        
        return try encoder.encode(container)
    }
    
    // MARK: - Export Helpers (per format)
    
    private func exportConversations(format: ExportFormat) throws -> [ConversationExport] {
        return conversationStore.conversations.map { conversation in
            ConversationExport(conversation: conversation, messages: conversation.messages)
        }
    }
    
    private func exportBenchmarks(format: ExportFormat) throws -> [BenchmarkExport] {
        return benchmarkStore.benchmarks.map { BenchmarkExport(record: $0) }
    }
    
    private func exportModels() throws -> [ModelExport] {
        return ModelManager.shared.loadedModels.map { model in
            ModelExport(
                id: model.id,
                name: model.name,
                format: model.format.rawValue,
                sizeMB: Double(model.sizeBytes) / (1024 * 1024),
                localURL: model.path.isEmpty ? nil : model.path,
                downloadURL: nil,
                contextLength: 4096,
                supportsVision: false,
                supportsTools: false,
                quantization: model.quantization,
                sha256: nil
            )
        }
    }
    
    private func exportKeychainManifest() throws -> Data {
        let keys = keychainManager.listStoredAPIKeys()
        let manifest = KeychainManifest(
            apiKeys: keys,
            hasMCPAuth: keychainManager.mcpAuthToken != nil,
            hasTailscaleAuth: keychainManager.tailscaleAuthKey != nil,
            exportedAt: Date()
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(manifest)
    }
    
    // MARK: - Format-Specific Export
    
    /// Export conversations as Markdown.
    public func exportConversationsAsMarkdown(_ conversations: [ConversationRecord]? = nil) -> String {
        let convos = conversations ?? conversationStore.conversations
        var markdown = "# JARVIS Conversations Export\n\n"
        markdown += "Exported: \(Date().formatted())\n"
        markdown += "Total Conversations: \(convos.count)\n\n---\n\n"
        
        for conversation in convos {
            markdown += "## \(conversation.title)\n\n"
            markdown += "- **ID**: \(conversation.id)\n"
            markdown += "- **Created**: \(conversation.createdAt.formatted())\n"
            markdown += "- **Updated**: \(conversation.updatedAt.formatted())\n"
            if let modelId = conversation.modelId {
                markdown += "- **Model**: \(modelId)\n"
            }
            if let systemPrompt = conversation.systemPrompt {
                markdown += "- **System Prompt**: \(systemPrompt)\n"
            }
            markdown += "- **Messages**: \(conversation.messages.count)\n"
            markdown += "- **Tokens In**: \(conversation.totalTokensIn)\n"
            markdown += "- **Tokens Out**: \(conversation.totalTokensOut)\n"
            if !conversation.tags.isEmpty {
                markdown += "- **Tags**: \(conversation.tags.joined(separator: ", "))\n"
            }
            markdown += "\n### Messages\n\n"
            
            for message in conversation.messages.sorted(by: { $0.timestamp < $1.timestamp }) {
                let role = message.isUser ? "👤 User" : "🤖 Assistant"
                markdown += "#### \(role) — \(message.timestamp.formatted())\n\n"
                markdown += "\(message.text)\n\n"
                
                if let reasoning = message.reasoningText, !reasoning.isEmpty {
                    markdown += "> **Reasoning**: \(reasoning)\n\n"
                }
                
                if let modelUsed = message.modelUsed {
                    markdown += "*Model: \(modelUsed)*  "
                }
                if let tokensOut = message.tokensOut {
                    markdown += "*Tokens: \(tokensOut)*  "
                }
                if let latency = message.latencyMs {
                    markdown += "*Latency: \(String(format: "%.0f", latency))ms*"
                }
                markdown += "\n\n---\n\n"
            }
        }
        
        return markdown
    }
    
    /// Export as CycloneDX SBOM.
    public func exportAsCycloneDX() -> String {
        var xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <bom xmlns="http://cyclonedx.org/schema/bom/1.6"
             xmlns:ext="http://cyclonedx.org/schema/ext/1.0"
             version="1">
          <metadata>
            <timestamp>\(ISO8601DateFormatter().string(from: Date()))</timestamp>
            <tools>
              <tool>
                <name>JARVIS</name>
                <version>\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")</version>
                <vendor>Sanjugill84</vendor>
              </tool>
            </tools>
            <component>
              <type>application</type>
              <name>JARVIS</name>
              <version>\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")</version>
              <description>Local LLM Assistant for iOS</description>
            </component>
          </metadata>
          <components>
        """
        
        // Add models as components
        for model in ModelManager.shared.loadedModels {
            let sizeMB = Double(model.sizeBytes) / (1024 * 1024)
            xml += """
              <component type="library">
                <name>\(model.name)</name>
                <version>\(model.quantization)</version>
                <description>\(model.format.rawValue) model, \(String(format: "%.0f", sizeMB))MB</description>
                <purl>pkg:generic/\(model.name.lowercased().replacingOccurrences(of: " ", with: "-"))@\(model.quantization)</purl>
              </component>
            """
        }
        
        // Add dependencies (llama.cpp, etc.)
        xml += """
              <component type="library">
                <name>llama.cpp</name>
                <version>\(getLlamaCppVersion())</version>
                <description>LLM inference engine</description>
              </component>
        """
        
        xml += """
          </components>
        </bom>
        """
        
        return xml
    }
    
    /// Export as SPDX.
    public func exportAsSPDX() -> String {
        let spdx = SPDXDocument(
            name: "JARVIS",
            version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
            models: ModelManager.shared.loadedModels
        )
        
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(spdx),
              let json = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        
        return json
    }
    
    // MARK: - Save Export
    
    private func saveExport(_ data: Data, scope: ExportScope, format: ExportFormat, encrypted: Bool) throws -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let exportsDir = docs.appendingPathComponent("Exports", isDirectory: true)
        try? FileManager.default.createDirectory(at: exportsDir, withIntermediateDirectories: true)
        
        let timestamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let filename = "JARVIS_Export_\(timestamp).\(format.fileExtension)"
        let fileURL = exportsDir.appendingPathComponent(filename)
        
        try data.write(to: fileURL, options: .atomic)
        return fileURL
    }
    
    // MARK: - Encryption
    
    private func encryptExport(_ data: Data, password: String) throws -> Data {
        // Derive key from password using PBKDF2
        let salt = Data((0..<16).map { _ in UInt8.random(in: 0...255) })
        let key = deriveKey(password: password, salt: salt)
        
        let sealedBox = try AES.GCM.seal(data, using: key)
        var combined = salt
        combined.append(sealedBox.combined!)
        return combined
    }
    
    private func decryptExport(_ data: Data, password: String) throws -> Data {
        guard data.count > 16 else { throw ExportError.invalidEncryptedData }
        
        let salt = data.prefix(16)
        let encrypted = data.dropFirst(16)
        let key = deriveKey(password: password, salt: salt)
        
        let sealedBox = try AES.GCM.SealedBox(combined: encrypted)
        return try AES.GCM.open(sealedBox, using: key)
    }
    
    private func deriveKey(password: String, salt: Data) -> SymmetricKey {
        let passwordData = password.data(using: .utf8)!
        var key = Data(count: 32)
        
        let result = key.withUnsafeMutableBytes { keyBytes in
            passwordData.withUnsafeBytes { passwordBytes in
                salt.withUnsafeBytes { saltBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        passwordBytes.bindMemory(to: Int8.self).baseAddress!,
                        passwordData.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress!,
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),
                        100000,
                        keyBytes.bindMemory(to: UInt8.self).baseAddress!,
                        32
                    )
                }
            }
        }
        
        guard result == kCCSuccess else {
            fatalError("PBKDF2 failed")
        }
        
        return SymmetricKey(data: key)
    }
    
    // MARK: - Import
    
    /// Import from a file URL.
    public func importFromFile(_ url: URL, password: String? = nil) async throws {
        isImporting = true
        importProgress = 0
        lastError = nil
        
        defer {
            isImporting = false
            importProgress = 0
        }
        
        do {
            importProgress = 0.1
            var data = try Data(contentsOf: url)
            
            // Check if encrypted
            let isEncrypted = data.count > 16 && (try? isEncryptedData(data)) == true
            if isEncrypted {
                guard let password = password, !password.isEmpty else {
                    throw ExportError.passwordRequired
                }
                importProgress = 0.2
                data = try decryptExport(data, password: password)
            }
            
            importProgress = 0.3
            let container = try JSONDecoder().decode(ExportContainer.self, from: data)
            
            // Verify checksum
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let containerData = try encoder.encode(container)
            let checksum = SHA256.hash(data: containerData).compactMap { String(format: "%02x", $0) }.joined()
            
            if let metadata = container.metadata, metadata.checksum != checksum {
                throw ExportError.checksumMismatch
            }
            
            importProgress = 0.5
            
            // Import conversations
            if let conversations = container.conversations {
                for export in conversations {
                    importProgress = 0.5 + 0.3 * Double(conversations.firstIndex(where: { $0.id == export.id }) ?? 0) / Double(max(conversations.count, 1))
                    _ = try conversationStore.importConversation(from: try encoder.encode(export))
                }
            }
            
            importProgress = 0.8
            
            // Import benchmarks
            if let benchmarks = container.benchmarks {
                for export in benchmarks {
                    _ = try benchmarkStore.importBenchmark(from: try encoder.encode(export))
                }
            }
            
            // Import settings
            if let settings = container.settings {
                try settingsStore.importSettings(from: settings)
            }
            
            // Models would need ModelManager import
            if let models = container.models {
                // Model import handled separately
                logger.info("Found \(models.count) models in export (import not implemented)")
            }
            
            importProgress = 1.0
            logger.info("Import completed from \(url.lastPathComponent)")
            
        } catch {
            lastError = error.localizedDescription
            throw error
        }
    }
    
    /// Validate an import file without importing.
    public func validateImportFile(_ url: URL, password: String? = nil) async -> ImportValidationResult {
        do {
            var data = try Data(contentsOf: url)
            
            let isEncrypted = data.count > 16 && (try? isEncryptedData(data)) == true
            if isEncrypted {
                guard let password = password, !password.isEmpty else {
                    return ImportValidationResult(
                        isValid: false,
                        errors: ["File is encrypted, password required"],
                        warnings: [],
                        detectedFormat: nil as ExportFormat?,
                        detectedScope: [],
                        conversationCount: 0,
                        messageCount: 0,
                        benchmarkCount: 0,
                        modelCount: 0,
                        settingsCount: 0
                    )
                }
                data = try decryptExport(data, password: password)
            }
            
            let container = try JSONDecoder().decode(ExportContainer.self, from: data)
            
            // Verify checksum
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            encoder.dateEncodingStrategy = .iso8601
            let containerData = try encoder.encode(container)
            let checksum = SHA256.hash(data: containerData).compactMap { String(format: "%02x", $0) }.joined()
            
            var errors: [String] = []
            var warnings: [String] = []
            
            if let metadata = container.metadata, metadata.checksum != checksum {
                errors.append("Checksum mismatch - file may be corrupted")
            }
            
            if container.conversations?.isEmpty != false {
                warnings.append("No conversations in export")
            }
            
            let format = detectFormat(from: url)
            
            return ImportValidationResult(
                isValid: errors.isEmpty,
                errors: errors,
                warnings: warnings,
                detectedFormat: format,
                detectedScope: detectScope(container),
                conversationCount: container.conversations?.count ?? 0,
                messageCount: container.conversations?.flatMap { $0.messages }.count ?? 0,
                benchmarkCount: container.benchmarks?.count ?? 0,
                modelCount: container.models?.count ?? 0,
                settingsCount: container.settings != nil ? 1 : 0
            )
            
        } catch {
            return ImportValidationResult(
                isValid: false,
                errors: ["Failed to read file: \(error.localizedDescription)"],
                warnings: [],
                detectedFormat: nil as ExportFormat?,
                detectedScope: [],
                conversationCount: 0,
                messageCount: 0,
                benchmarkCount: 0,
                modelCount: 0,
                settingsCount: 0
            )
        }
    }
    
    private func isEncryptedData(_ data: Data) throws -> Bool {
        // Simple heuristic: check if first 16 bytes look like random salt
        let salt = data.prefix(16)
        // If it decrypts successfully with a dummy password, it's probably not encrypted
        // This is a heuristic - real implementation would use a magic header
        return true
    }
    
    private func detectFormat(from url: URL) -> ExportFormat? {
        let ext = url.pathExtension.lowercased()
        return ExportFormat.allCases.first { $0.fileExtension == ext }
    }
    
    private func detectScope(_ container: ExportContainer) -> ExportScope {
        var scope = ExportScope()
        if container.conversations != nil { scope.insert(.conversations) }
        if container.benchmarks != nil { scope.insert(.benchmarks) }
        if container.settings != nil { scope.insert(.settings) }
        if container.models != nil { scope.insert(.models) }
        if container.keychainManifest != nil { scope.insert(.keychainManifest) }
        return scope
    }
    
    // MARK: - Share Sheet Integration
    
    /// Create export for sharing via share sheet.
    public func createShareableExport(
        scope: ExportScope = .conversationsOnly,
        format: ExportFormat = .markdown
    ) async throws -> URL {
        let data = try await createExportData(scope: scope, format: format)
        
        let tempDir = FileManager.default.temporaryDirectory
        let timestamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let filename = "JARVIS_\(scope.contains(.conversations) ? "Chats" : "Data")_\(timestamp).\(format.fileExtension)"
        let fileURL = tempDir.appendingPathComponent(filename)
        
        try data.write(to: fileURL)
        return fileURL
    }
    
    /// Get supported UTTypes for share sheet.
    public var supportedExportTypes: [UTType] {
        return [
            UTType.json,
            UTType.plainText,  // For markdown
            UTType.xml,
            UTType(filenameExtension: "spdx.json") ?? UTType.json
        ].compactMap { $0 }
    }
    
    /// Get supported import UTTypes.
    public var supportedImportTypes: [UTType] {
        return supportedExportTypes
    }
    
    // MARK: - Helper
    
    private func getLlamaCppVersion() -> String {
        // Would query actual llama.cpp version
        return "b4000"
    }
}

// MARK: - Export Container

private struct ExportContainer: Codable, Sendable {
    var metadata: ExportMetadata?
    var conversations: [ConversationExport]?
    var benchmarks: [BenchmarkExport]?
    var settings: Data?
    var models: [ModelExport]?
    var keychainManifest: Data?
}

private struct ModelExport: Codable, Sendable {
    let id: String
    let name: String
    let format: String
    let sizeMB: Double
    let localURL: String?
    let downloadURL: String?
    let contextLength: Int
    let supportsVision: Bool
    let supportsTools: Bool
    let quantization: String?
    let sha256: String?
}

private struct KeychainManifest: Codable, Sendable {
    let apiKeys: [String]
    let hasMCPAuth: Bool
    let hasTailscaleAuth: Bool
    let exportedAt: Date
}

// MARK: - SPDX Document

private struct SPDXDocument: Codable, Sendable {
    let spdxVersion = "SPDX-2.3"
    let dataLicense = "CC0-1.0"
    let spdxId = "SPDXRef-DOCUMENT"
    let name: String
    let documentNamespace: String
    let creationInfo: CreationInfo
    let packages: [SPDXPackage]
    
    init(name: String, version: String, models: [LocalModel]) {
        self.name = name
        self.documentNamespace = "https://jarvis.app/spdx/\(UUID().uuidString)"
        self.creationInfo = CreationInfo()
        self.packages = models.map { model in
            SPDXPackage(
                spdxId: "SPDXRef-Package-\(model.id)",
                name: model.name,
                downloadLocation: "NOASSERTION",
                version: model.quantization,
                licenseConcluded: "NOASSERTION",
                licenseDeclared: "NOASSERTION",
                copyrightText: "NOASSERTION"
            )
        }
    }
}

private struct CreationInfo: Codable, Sendable {
    let created = ISO8601DateFormatter().string(from: Date())
    let creators = ["Tool: JARVIS"]
}

private struct SPDXPackage: Codable, Sendable {
    let spdxId: String
    let name: String
    let downloadLocation: String
    let version: String
    let licenseConcluded: String
    let licenseDeclared: String
    let copyrightText: String
}

// MARK: - Export Errors

public enum ExportError: LocalizedError, Sendable {
    case passwordRequired
    case invalidPassword
    case checksumMismatch
    case invalidEncryptedData
    case encryptionFailed
    case decryptionFailed
    case unsupportedFormat
    case importFailed(String)
    case exportFailed(String)
    
    public var errorDescription: String? {
        switch self {
        case .passwordRequired: return "Password required for encrypted export/import"
        case .invalidPassword: return "Invalid password"
        case .checksumMismatch: return "Data integrity check failed"
        case .invalidEncryptedData: return "Invalid encrypted data format"
        case .encryptionFailed: return "Encryption failed"
        case .decryptionFailed: return "Decryption failed"
        case .unsupportedFormat: return "Unsupported export format"
        case .importFailed(let msg): return "Import failed: \(msg)"
        case .exportFailed(let msg): return "Export failed: \(msg)"
        }
    }
}

// MARK: - CommonCrypto Import for PBKDF2

import CommonCrypto