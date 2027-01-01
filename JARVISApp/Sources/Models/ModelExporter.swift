import Foundation
import UniformTypeIdentifiers
import UIKit

// MARK: - Export Types

/// Export format options.
public enum ExportFormat: String, CaseIterable, Sendable, Codable {
    case json = "json"
    case markdown = "markdown"
    case cycloneDX = "cycloneDX"
    case spdx = "spdx"

    public var displayName: String {
        switch self {
        case .json: return "JSON"
        case .markdown: return "Markdown"
        case .cycloneDX: return "CycloneDX SBOM"
        case .spdx: return "SPDX"
        }
    }

    public var fileExtension: String {
        switch self {
        case .json: return "json"
        case .markdown: return "md"
        case .cycloneDX: return "json"
        case .spdx: return "spdx.json"
        }
    }
}

/// What to include in export.
public struct ExportOptions: Sendable, Codable, Hashable {
    public let includeModels: Bool
    public let includeConversations: Bool
    public let includeSettings: Bool
    public let includeBenchmarks: Bool
    public let includeSystemInfo: Bool
    public let anonymize: Bool
    public let format: ExportFormat

    public static let `default` = ExportOptions(
        includeModels: true,
        includeConversations: true,
        includeSettings: true,
        includeBenchmarks: true,
        includeSystemInfo: true,
        anonymize: false,
        format: .json
    )

    public static let conversationsOnly = ExportOptions(
        includeModels: false,
        includeConversations: true,
        includeSettings: false,
        includeBenchmarks: false,
        includeSystemInfo: false,
        anonymize: true,
        format: .json
    )

    public static let modelsOnly = ExportOptions(
        includeModels: true,
        includeConversations: false,
        includeSettings: false,
        includeBenchmarks: false,
        includeSystemInfo: true,
        anonymize: false,
        format: .json
    )

    public static let fullBackup = ExportOptions(
        includeModels: true,
        includeConversations: true,
        includeSettings: true,
        includeBenchmarks: true,
        includeSystemInfo: true,
        anonymize: false,
        format: .json
    )

    public static let shareableReport = ExportOptions(
        includeModels: true,
        includeConversations: true,
        includeSettings: false,
        includeBenchmarks: true,
        includeSystemInfo: true,
        anonymize: true,
        format: .markdown
    )
}

// MARK: - Export Data Models

/// Complete export data structure.
public struct ExportData: Sendable, Codable {
    public let metadata: ModelExportMetadata
    public let models: [ExportedModel]?
    public let conversations: [ExportedConversation]?
    public let settings: ExportedSettings?
    public let benchmarks: [ExportedBenchmark]?
    public let systemInfo: ExportedSystemInfo?

    public init(
        metadata: ModelExportMetadata,
        models: [ExportedModel]? = nil,
        conversations: [ExportedConversation]? = nil,
        settings: ExportedSettings? = nil,
        benchmarks: [ExportedBenchmark]? = nil,
        systemInfo: ExportedSystemInfo? = nil
    ) {
        self.metadata = metadata
        self.models = models
        self.conversations = conversations
        self.settings = settings
        self.benchmarks = benchmarks
        self.systemInfo = systemInfo
    }
}

/// Export metadata.
public struct ModelExportMetadata: Sendable, Codable {
    public let version: String
    public let exportedAt: Date
    public let exportedBy: String
    public let appVersion: String
    public let appBuild: String
    public let deviceModel: String
    public let iOSVersion: String
    public let options: ExportOptions

    public static func create(options: ExportOptions) -> ModelExportMetadata {
        ModelExportMetadata(
            version: "2.0",
            exportedAt: Date(),
            exportedBy: "JARVIS iOS",
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown",
            appBuild: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown",
            deviceModel: UIDevice.current.modelIdentifier,
            iOSVersion: UIDevice.current.systemVersion,
            options: options
        )
    }
}

/// Exported model info.
public struct ExportedModel: Sendable, Codable, Hashable {
    public let id: String
    public let name: String
    public let family: String
    public let parameterCount: String
    public let quantization: String
    public let sizeMB: Double
    public let sha256: String
    public let isLocal: Bool
    public let isLoaded: Bool
    public let contextLength: Int
    public let supportsVision: Bool
    public let supportsTools: Bool
    public let supportsReasoning: Bool
    public let downloadURL: String?
    public let approxRAMGB: Double
    public let license: String
    public let lastUsed: Date?
    public let benchmarkScores: [String: Double]?
}

/// Exported conversation.
public struct ExportedConversation: Sendable, Codable, Hashable {
    public let id: String
    public let title: String
    public let createdAt: Date
    public let updatedAt: Date
    public let modelId: String?
    public let systemPrompt: String?
    public let messages: [ExportedMessage]
    public let messageCount: Int
    public let totalTokensIn: Int
    public let totalTokensOut: Int
}

/// Exported message.
public struct ExportedMessage: Sendable, Codable, Hashable {
    public let id: String
    public let text: String
    public let isUser: Bool
    public let timestamp: Date
    public let modelUsed: String?
    public let tokensIn: Int?
    public let tokensOut: Int?
    public let latencyMs: Double?
    public let reasoning: String?
    public let toolCalls: [ExportedToolCall]?
}

/// Exported tool call.
public struct ExportedToolCall: Sendable, Codable, Hashable {
    public let name: String
    public let arguments: String
    public let result: String?
    public let timestamp: Date
    public let durationMs: Double?
}

/// Exported settings.
public struct ExportedSettings: Sendable, Codable, Hashable {
    public let systemPrompt: String
    public let temperature: Double
    public let topP: Double
    public let topK: Int
    public let minP: Double
    public let repeatPenalty: Double
    public let maxTokens: Int
    public let contextLength: Int
    public let enableThinking: Bool
    public let autoLoadOnLaunch: Bool
    public let defaultQuantization: String
    public let kvCacheType: String
    public let voiceSettings: ExportedVoiceSettings?
}

/// Exported voice settings.
public struct ExportedVoiceSettings: Sendable, Codable, Hashable {
    public let sttModel: String
    public let ttsVoice: String
    public let wakeWord: String
    public let vadSensitivity: String
    public let autoPlayTTS: Bool
    public let streamingTTS: Bool
}

/// Exported benchmark.
public struct ExportedBenchmark: Sendable, Codable, Hashable {
    public let id: String
    public let modelId: String
    public let modelName: String
    public let quantization: String
    public let promptTokens: Int
    public let generationTokens: Int
    public let promptProcessingTPS: Double
    public let tokenGenerationTPS: Double
    public let peakMemoryMB: Double
    public let kvCacheSizeMB: Double
    public let timestamp: Date
    public let deviceModel: String
    public let iOSVersion: String
    public let settings: BenchmarkSettings
}

/// Benchmark settings used.
public struct BenchmarkSettings: Sendable, Codable, Hashable {
    public let gpuLayers: Int
    public let flashAttention: Bool
    public let kvCacheType: String
    public let contextLength: Int
    public let batchSize: Int
    public let cpuThreads: Int
}

/// Exported system info.
public struct ExportedSystemInfo: Sendable, Codable, Hashable {
    public let deviceModel: String
    public let deviceName: String
    public let iOSVersion: String
    public let totalRAMGB: Double
    public let availableStorageGB: Double
    public let processorCount: Int
    public let metalDevice: String
    public let neuralEngineCores: Int?
    public let appVersion: String
    public let catalogVersion: Int
}

// MARK: - Export Manager

/// Manages exporting models, conversations, settings, and benchmarks.
@MainActor
public final class ModelExporter: ObservableObject, Sendable {
    public static let shared = ModelExporter()

    @Published public private(set) var isExporting = false
    @Published public private(set) var exportProgress: Double = 0
    @Published public private(set) var lastExportURL: URL?
    @Published public private(set) var lastError: Error?

    private let fileManager = FileManager.default
    private let tempDirectory: URL

    private init() {
        self.tempDirectory = fileManager.temporaryDirectory.appendingPathComponent("jarvis-export", isDirectory: true)
        try? fileManager.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }

    // MARK: - Public API

    /// Export data with options.
    public func export(
        options: ExportOptions,
        models: [ModelInfo] = [],
        conversations: [Conversation] = [],
        settings: InferenceSettings? = nil,
        benchmarks: [BenchmarkResult] = [],
        systemInfo: SystemInfo? = nil
    ) async throws -> URL {
        isExporting = true
        exportProgress = 0
        lastError = nil
        defer { isExporting = false; exportProgress = 0 }

        // Collect data
        exportProgress = 0.1
        let metadata = ModelExportMetadata.create(options: options)

        let exportedModels = options.includeModels ? models.map(ExportedModel.init) : nil
        exportProgress = 0.3

        let exportedConversations = options.includeConversations ? conversations.map(ExportedConversation.init) : nil
        exportProgress = 0.5

        let exportedSettings = options.includeSettings ? settings.map { ExportedSettings(from: $0) } : nil
        exportProgress = 0.6

        let exportedBenchmarks = options.includeBenchmarks ? benchmarks.map(ExportedBenchmark.init) : nil
        exportProgress = 0.7

        let exportedSystemInfo = options.includeSystemInfo ? systemInfo.map(ExportedSystemInfo.init) : nil
        exportProgress = 0.8

        let exportData = ExportData(
            metadata: metadata,
            models: exportedModels,
            conversations: exportedConversations,
            settings: exportedSettings,
            benchmarks: exportedBenchmarks,
            systemInfo: exportedSystemInfo
        )

        // Generate output based on format
        let url: URL
        switch options.format {
        case .json:
            url = try await exportJSON(exportData, options: options)
        case .markdown:
            url = try await exportMarkdown(exportData, options: options)
        case .cycloneDX:
            url = try await exportCycloneDX(exportData, options: options)
        case .spdx:
            url = try await exportSPDX(exportData, options: options)
        }

        exportProgress = 1.0
        lastExportURL = url
        return url
    }

    /// Export to JSON format.
    private func exportJSON(_ data: ExportData, options: ExportOptions) async throws -> URL {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let jsonData = try encoder.encode(data)

        let fileName = "jarvis-export-\(Date().ISO8601Format()).json"
        let url = tempDirectory.appendingPathComponent(fileName)
        try jsonData.write(to: url, options: .atomic)
        return url
    }

    /// Export to Markdown format.
    private func exportMarkdown(_ data: ExportData, options: ExportOptions) async throws -> URL {
        var markdown = ""

        // Header
        markdown += "# JARVIS Export Report\n\n"
        markdown += "**Exported:** \(data.metadata.exportedAt.formatted())\n"
        markdown += "**App Version:** \(data.metadata.appVersion) (\(data.metadata.appBuild))\n"
        markdown += "**Device:** \(data.metadata.deviceModel) running iOS \(data.metadata.iOSVersion)\n"
        markdown += "**Options:** \(options.format.displayName)\n\n"

        // Models
        if let models = data.models, !models.isEmpty {
            markdown += "## Models (\(models.count))\n\n"
            markdown += "| Name | Family | Parameters | Quantization | Size | RAM | Vision | Tools | Reasoning |\n"
            markdown += "|------|--------|------------|--------------|------|-----|--------|-------|-----------|\n"
            for model in models {
                markdown += "| \(model.name) | \(model.family) | \(model.parameterCount) | \(model.quantization) | \(String(format: "%.1f", model.sizeMB)) MB | \(String(format: "%.1f", model.approxRAMGB)) GB | \(model.supportsVision ? "✅" : "❌") | \(model.supportsTools ? "✅" : "❌") | \(model.supportsReasoning ? "✅" : "❌") |\n"
            }
            markdown += "\n"
        }

        // Conversations
        if let conversations = data.conversations, !conversations.isEmpty {
            markdown += "## Conversations (\(conversations.count))\n\n"
            for conv in conversations {
                markdown += "### \(conv.title)\n"
                markdown += "- **ID:** \(conv.id)\n"
                markdown += "- **Created:** \(conv.createdAt.formatted())\n"
                markdown += "- **Updated:** \(conv.updatedAt.formatted())\n"
                markdown += "- **Model:** \(conv.modelId ?? "Unknown")\n"
                markdown += "- **Messages:** \(conv.messageCount)\n"
                markdown += "- **Tokens In/Out:** \(conv.totalTokensIn) / \(conv.totalTokensOut)\n\n"

                for msg in conv.messages {
                    let role = msg.isUser ? "👤 User" : "🤖 Assistant"
                    markdown += "**\(role)** (\(msg.timestamp.formatted())):\n\n"
                    markdown += "\(msg.text)\n\n"
                    if let reasoning = msg.reasoning, !reasoning.isEmpty {
                        markdown += "> **Reasoning:** \(reasoning)\n\n"
                    }
                    if let toolCalls = msg.toolCalls, !toolCalls.isEmpty {
                        markdown += "**Tool Calls:**\n"
                        for call in toolCalls {
                            markdown += "- \(call.name): \(call.arguments)\n"
                        }
                        markdown += "\n"
                    }
                }
                markdown += "---\n\n"
            }
        }

        // Settings
        if let settings = data.settings {
            markdown += "## Settings\n\n"
            markdown += "- **System Prompt:** \(settings.systemPrompt)\n"
            markdown += "- **Temperature:** \(settings.temperature)\n"
            markdown += "- **Top P:** \(settings.topP)\n"
            markdown += "- **Top K:** \(settings.topK)\n"
            markdown += "- **Min P:** \(settings.minP)\n"
            markdown += "- **Repeat Penalty:** \(settings.repeatPenalty)\n"
            markdown += "- **Max Tokens:** \(settings.maxTokens)\n"
            markdown += "- **Context Length:** \(settings.contextLength)\n"
            markdown += "- **Enable Thinking:** \(settings.enableThinking ? "Yes" : "No")\n"
            markdown += "- **Auto Load on Launch:** \(settings.autoLoadOnLaunch ? "Yes" : "No")\n"
            markdown += "- **Default Quantization:** \(settings.defaultQuantization)\n"
            markdown += "- **KV Cache Type:** \(settings.kvCacheType)\n\n"
        }

        // Benchmarks
        if let benchmarks = data.benchmarks, !benchmarks.isEmpty {
            markdown += "## Benchmarks (\(benchmarks.count))\n\n"
            markdown += "| Model | Quantization | Prompt TPS | Gen TPS | Peak RAM | KV Cache | Date |\n"
            markdown += "|-------|--------------|------------|---------|----------|----------|------|\n"
            for bench in benchmarks {
                markdown += "| \(bench.modelName) | \(bench.quantization) | \(String(format: "%.1f", bench.promptProcessingTPS)) | \(String(format: "%.1f", bench.tokenGenerationTPS)) | \(String(format: "%.1f", bench.peakMemoryMB)) MB | \(String(format: "%.1f", bench.kvCacheSizeMB)) MB | \(bench.timestamp.formatted()) |\n"
            }
            markdown += "\n"
        }

        // System Info
        if let sysInfo = data.systemInfo {
            markdown += "## System Information\n\n"
            markdown += "- **Device:** \(sysInfo.deviceModel) (\(sysInfo.deviceName))\n"
            markdown += "- **iOS:** \(sysInfo.iOSVersion)\n"
            markdown += "- **RAM:** \(String(format: "%.1f", sysInfo.totalRAMGB)) GB\n"
            markdown += "- **Storage:** \(String(format: "%.1f", sysInfo.availableStorageGB)) GB\n"
            markdown += "- **CPU Cores:** \(sysInfo.processorCount)\n"
            markdown += "- **Metal Device:** \(sysInfo.metalDevice)\n"
            if let ne = sysInfo.neuralEngineCores { markdown += "- **Neural Engine Cores:** \(ne)\n" }
            markdown += "- **App Version:** \(sysInfo.appVersion)\n"
            markdown += "- **Catalog Models:** \(sysInfo.catalogVersion)\n\n"
        }

        let fileName = "jarvis-export-\(Date().ISO8601Format()).md"
        let url = tempDirectory.appendingPathComponent(fileName)
        try markdown.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Export to CycloneDX SBOM format.
    private func exportCycloneDX(_ data: ExportData, options: ExportOptions) async throws -> URL {
        var sbom = CycloneDXBOM(
            bomFormat: "CycloneDX",
            specVersion: "1.6",
            serialNumber: "urn:uuid:\(UUID().uuidString)",
            version: 1,
            metadata: CycloneDXMetadata(
                timestamp: Date().ISO8601Format(),
                tools: [CycloneDXTool(name: "JARVIS iOS", version: data.metadata.appVersion)],
                component: CycloneDXComponent(
                    type: "application",
                    name: "JARVIS",
                    version: data.metadata.appVersion,
                    description: "On-device AI assistant",
                    licenses: [CycloneDXLicense(id: "MIT")],
                    properties: [
                        CycloneDXProperty(name: "device", value: data.metadata.deviceModel),
                        CycloneDXProperty(name: "iOS", value: data.metadata.iOSVersion)
                    ]
                )
            ),
            components: data.models?.map { model in
                CycloneDXComponent(
                    type: "library",
                    name: model.name,
                    version: model.quantization,
                    description: "\(model.family) \(model.parameterCount) \(model.quantization)",
                    licenses: [CycloneDXLicense(id: model.license)],
                    hashes: [CycloneDXHash(alg: "SHA-256", content: model.sha256)],
                    properties: [
                        CycloneDXProperty(name: "size-mb", value: String(model.sizeMB)),
                        CycloneDXProperty(name: "ram-gb", value: String(model.approxRAMGB)),
                        CycloneDXProperty(name: "vision", value: String(model.supportsVision)),
                        CycloneDXProperty(name: "tools", value: String(model.supportsTools)),
                        CycloneDXProperty(name: "reasoning", value: String(model.supportsReasoning)),
                        CycloneDXProperty(name: "context-length", value: String(model.contextLength))
                    ]
                )
            } ?? [],
            services: nil,
            dependencies: nil
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let jsonData = try encoder.encode(sbom)

        let fileName = "jarvis-sbom-\(Date().ISO8601Format()).json"
        let url = tempDirectory.appendingPathComponent(fileName)
        try jsonData.write(to: url, options: .atomic)
        return url
    }

    /// Export to SPDX format.
    private func exportSPDX(_ data: ExportData, options: ExportOptions) async throws -> URL {
        var spdx = ModelSPDXDocument(
            spdxVersion: "SPDX-2.3",
            dataLicense: "CC0-1.0",
            spdxId: "SPDXRef-DOCUMENT",
            name: "JARVIS Export",
            documentNamespace: "https://jarvis.local/export/\(UUID().uuidString)",
            creationInfo: SPDXCreationInfo(
                created: Date().ISO8601Format(),
                creators: ["Tool: JARVIS iOS \(data.metadata.appVersion)"],
                licenseListVersion: "3.21"
            ),
            packages: data.models?.map { model in
                ModelSPDXPackage(
                    spdxId: "SPDXRef-Package-\(model.id)",
                    name: model.name,
                    downloadLocation: model.downloadURL ?? "NOASSERTION",
                    filesAnalyzed: false,
                    licenseConcluded: model.license,
                    licenseDeclared: model.license,
                    copyrightText: "NOASSERTION",
                    checksums: [SPDXChecksum(algorithm: "SHA256", value: model.sha256)],
                    externalRefs: [
                        SPDXExternalRef(category: "PACKAGE-MANAGER", type: "huggingface", locator: model.downloadURL ?? "")
                    ]
                )
            } ?? [],
            relationships: []
        )

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let jsonData = try encoder.encode(spdx)

        let fileName = "jarvis-spdx-\(Date().ISO8601Format()).spdx.json"
        let url = tempDirectory.appendingPathComponent(fileName)
        try jsonData.write(to: url, options: .atomic)
        return url
    }

    /// Get shareable items for UIShareSheet.
    public func getShareableItems(for url: URL) -> [Any] {
        [url]
    }

    /// Clean up temporary export files.
    public func cleanupTempFiles() {
        try? fileManager.removeItem(at: tempDirectory)
        try? fileManager.createDirectory(at: tempDirectory, withIntermediateDirectories: true)
    }
}

// MARK: - CycloneDX Models

private struct CycloneDXBOM: Codable {
    let bomFormat: String
    let specVersion: String
    let serialNumber: String
    let version: Int
    let metadata: CycloneDXMetadata
    let components: [CycloneDXComponent]
    let services: [String]?
    let dependencies: [String]?
}

private struct CycloneDXMetadata: Codable {
    let timestamp: String
    let tools: [CycloneDXTool]
    let component: CycloneDXComponent
}

private struct CycloneDXTool: Codable {
    let name: String
    let version: String
}

private struct CycloneDXComponent: Codable {
    let type: String
    let name: String
    let version: String
    let description: String?
    let licenses: [CycloneDXLicense]
    let hashes: [CycloneDXHash]?
    let properties: [CycloneDXProperty]?
}

private struct CycloneDXLicense: Codable {
    let id: String
}

private struct CycloneDXHash: Codable {
    let alg: String
    let content: String
}

private struct CycloneDXProperty: Codable {
    let name: String
    let value: String
}

// MARK: - SPDX Models

private struct ModelSPDXDocument: Codable {
    let spdxVersion: String
    let dataLicense: String
    let spdxId: String
    let name: String
    let documentNamespace: String
    let creationInfo: SPDXCreationInfo
    let packages: [ModelSPDXPackage]
    let relationships: [String]
}

private struct SPDXCreationInfo: Codable {
    let created: String
    let creators: [String]
    let licenseListVersion: String
}

private struct ModelSPDXPackage: Codable {
    let spdxId: String
    let name: String
    let downloadLocation: String
    let filesAnalyzed: Bool
    let licenseConcluded: String
    let licenseDeclared: String
    let copyrightText: String
    let checksums: [SPDXChecksum]
    let externalRefs: [SPDXExternalRef]
}

private struct SPDXChecksum: Codable {
    let algorithm: String
    let value: String
}

private struct SPDXExternalRef: Codable {
    let category: String
    let type: String
    let locator: String
}

// MARK: - Conversion Extensions

extension ExportedModel {
    init(from model: ModelInfo) {
        self.init(
            id: model.id,
            name: model.name,
            family: "", // Would need catalog lookup
            parameterCount: model.parameterCount.map { "\($0)" } ?? "",
            quantization: model.quantization ?? "",
            sizeMB: model.sizeMB,
            sha256: model.sha256 ?? "",
            isLocal: model.isLocal,
            isLoaded: model.isLoaded,
            contextLength: model.contextLength,
            supportsVision: model.supportsVision,
            supportsTools: model.supportsTools,
            supportsReasoning: model.supportsReasoning,
            downloadURL: model.downloadURL,
            approxRAMGB: model.sizeMB / 1024.0 * 1.2, // Rough estimate
            license: model.description ?? "",
            lastUsed: nil,
            benchmarkScores: nil
        )
    }
}

extension ExportedConversation {
    init(from conversation: Conversation) {
        self.init(
            id: conversation.id.uuidString,
            title: conversation.title,
            createdAt: conversation.createdAt,
            updatedAt: conversation.updatedAt,
            modelId: conversation.modelId,
            systemPrompt: conversation.systemPrompt,
            messages: conversation.messages.map(ExportedMessage.init),
            messageCount: conversation.messages.count,
            totalTokensIn: conversation.messages.compactMap { $0.tokensIn }.reduce(0, +),
            totalTokensOut: conversation.messages.compactMap { $0.tokensOut }.reduce(0, +)
        )
    }
}

extension ExportedMessage {
    init(from message: JARVISIdentity.Message) {
        self.init(
            id: message.id.uuidString,
            text: message.text,
            isUser: message.isUser,
            timestamp: message.timestamp,
            modelUsed: message.modelUsed,
            tokensIn: message.tokensIn,
            tokensOut: message.tokensOut,
            latencyMs: message.latencyMs,
            reasoning: nil,
            toolCalls: nil
        )
    }
}

@MainActor
extension ExportedSettings {
    convenience init(from settings: InferenceSettings) {
        self.init(
            systemPrompt: settings.systemPrompt,
            temperature: settings.temperature,
            topP: settings.topP,
            topK: settings.topK,
            minP: settings.minP,
            repeatPenalty: settings.repeatPenalty,
            maxTokens: settings.maxTokens,
            contextLength: settings.contextLength,
            enableThinking: settings.enableThinking,
            autoLoadOnLaunch: settings.autoLoadOnLaunch,
            defaultQuantization: "Q4_K_M",
            kvCacheType: "F16",
            voiceSettings: nil
        )
    }
}

extension ExportedBenchmark {
    init(from benchmark: BenchmarkResult) {
        self.init(
            id: benchmark.id.uuidString,
            modelId: benchmark.config.modelId,
            modelName: benchmark.config.modelName,
            quantization: benchmark.config.quantization ?? "",
            promptTokens: benchmark.runs.first?.promptTokens ?? 0,
            generationTokens: benchmark.runs.first?.generatedTokens ?? 0,
            promptProcessingTPS: benchmark.medianPromptTokensPerSecond,
            tokenGenerationTPS: benchmark.medianTokensPerSecond,
            peakMemoryMB: benchmark.peakMemoryMB,
            kvCacheSizeMB: 0, // Not in canonical
            timestamp: benchmark.startTime,
            deviceModel: UIDevice.current.modelIdentifier,
            iOSVersion: UIDevice.current.systemVersion,
            settings: BenchmarkSettings(
                gpuLayers: benchmark.config.gpuLayers,
                flashAttention: benchmark.config.flashAttention,
                kvCacheType: benchmark.config.kvCacheType,
                contextLength: benchmark.config.contextLength,
                batchSize: benchmark.config.batchSize,
                cpuThreads: benchmark.config.cpuThreads
            )
        )
    }
}

extension ExportedSystemInfo {
    init(from info: SystemInfo) {
        self.init(
            deviceModel: info.deviceModel,
            deviceName: info.deviceName,
            iOSVersion: info.iOSVersion,
            totalRAMGB: info.totalRAMGB,
            availableStorageGB: info.availableStorageGB,
            processorCount: info.processorCount,
            metalDevice: info.metalDevice,
            neuralEngineCores: info.neuralEngineCores,
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown",
            catalogVersion: info.catalogVersion
        )
    }
}

// MARK: - Missing Types (placeholder for compilation)

public struct ExporterModelInfo: Identifiable, Codable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let format: ModelInfo.ModelFormat
    public let sizeMB: Double
    public var isLocal: Bool
    public var isLoaded: Bool
    public var localURL: URL?
    public var downloadURL: String?
    public var contextLength: Int
    public var supportsVision: Bool
    public var supportsTools: Bool

    public init(
        id: String,
        name: String,
        format: ModelInfo.ModelFormat,
        sizeMB: Double,
        isLocal: Bool,
        isLoaded: Bool,
        localURL: URL?,
        downloadURL: String?,
        contextLength: Int,
        supportsVision: Bool,
        supportsTools: Bool
    ) {
        self.id = id
        self.name = name
        self.format = format
        self.sizeMB = sizeMB
        self.isLocal = isLocal
        self.isLoaded = isLoaded
        self.localURL = localURL
        self.downloadURL = downloadURL
        self.contextLength = contextLength
        self.supportsVision = supportsVision
        self.supportsTools = supportsTools
    }
}

public final class Conversation: Codable, Identifiable, @unchecked Sendable {
    public var id: UUID
    public var title: String
    public var createdAt: Date
    public var updatedAt: Date
    public var messages: [JARVISIdentity.Message] = []
    public var systemPrompt: String?
    public var connectionMode: String?
    public var modelId: String?
    
    public init(
        id: UUID = UUID(),
        title: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        messages: [JARVISIdentity.Message] = [],
        systemPrompt: String? = nil,
        connectionMode: String? = nil,
        modelId: String? = nil
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.messages = messages
        self.systemPrompt = systemPrompt
        self.connectionMode = connectionMode
        self.modelId = modelId
    }
    
    // Explicit Codable conformance
    private enum CodingKeys: String, CodingKey {
        case id, title, createdAt, updatedAt, messages, systemPrompt, connectionMode, modelId
    }
    
    public required init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.title = try container.decode(String.self, forKey: .title)
        self.createdAt = try container.decode(Date.self, forKey: .createdAt)
        self.updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        self.messages = try container.decode([JARVISIdentity.Message].self, forKey: .messages)
        self.systemPrompt = try container.decodeIfPresent(String.self, forKey: .systemPrompt)
        self.connectionMode = try container.decodeIfPresent(String.self, forKey: .connectionMode)
        self.modelId = try container.decodeIfPresent(String.self, forKey: .modelId)
    }
    
    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(messages, forKey: .messages)
        try container.encodeIfPresent(systemPrompt, forKey: .systemPrompt)
        try container.encodeIfPresent(connectionMode, forKey: .connectionMode)
        try container.encodeIfPresent(modelId, forKey: .modelId)
    }
}

public struct ExporterBenchmarkResult: Identifiable, Codable, Sendable {
    public let id: UUID
    public let modelId: String
    public let modelName: String
    public let quantization: String
    public let promptTokens: Int
    public let generationTokens: Int
    public let promptProcessingTPS: Double
    public let tokenGenerationTPS: Double
    public let peakMemoryMB: Double
    public let kvCacheSizeMB: Double
    public let timestamp: Date
    public let gpuLayers: Int
    public let flashAttention: Bool
    public let kvCacheType: String
    public let contextLength: Int
    public let batchSize: Int
    public let cpuThreads: Int
}

extension UIDevice {
    var modelIdentifier: String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let machineMirror = Mirror(reflecting: systemInfo.machine)
        return machineMirror.children.reduce("") { identifier, element in
            guard let value = element.value as? Int8, value != 0 else { return identifier }
            return identifier + String(UnicodeScalar(UInt8(value)))
        }
    }
}