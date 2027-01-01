import Foundation
import SwiftUI

// Use ModelInfo.ModelFormat from InferenceEvents for local models
typealias LocalModelFormat = ModelInfo.ModelFormat

/// Model manager for local and remote model management
@MainActor
final class ModelManager: ObservableObject {
    static let shared = ModelManager()

    @Published var localModels: [LocalModel] = []
    var loadedModels: [LocalModel] { localModels }
    @Published var remoteModels: [RemoteModel] = []
    @Published var downloadsInProgress: [String: Double] = [:]
    @Published var downloadErrors: [String: String] = [:]

    static let remoteVMId = "jarvis-vm-remote"

    private init() {
        loadLocalModels()
        setupRemoteModels()
    }

    func loadLocalModels() {
        // Load from documents directory
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let modelsURL = documentsURL.appendingPathComponent("Models")

        do {
            let files = try FileManager.default.contentsOfDirectory(at: modelsURL, includingPropertiesForKeys: [.fileSizeKey])
            localModels = files
                .filter { $0.pathExtension.lowercased() == "gguf" }
                .compactMap { url in
                    try? LocalModel(url: url)
                }
        } catch {
            print("ModelManager: Failed to load local models: \(error)")
        }
    }

    func setupRemoteModels() {
        remoteModels = [
            RemoteModel(
                id: Self.remoteVMId,
                name: "JARVIS VM (Cloud)",
                description: "Remote inference via Tailscale REST API",
                endpoint: "https://jarvis-ec2.taildddc83.ts.net:8766",
                supportsStreaming: true,
                supportsTools: true,
                maxContextLength: 32768
            )
        ]
    }

    func localModel(forCatalogModel catalogModel: CatalogModel) -> LocalModel? {
        localModels.first { $0.name.contains(catalogModel.name) }
    }

    func isDownloading(_ catalogModel: CatalogModel) -> Bool {
        downloadsInProgress[catalogModel.id] != nil
    }

    func downloadCatalogModel(_ catalogModel: CatalogModel) async throws {
        downloadsInProgress[catalogModel.id] = 0.0
        downloadErrors[catalogModel.id] = nil

        // Simulate download progress
        for i in 1...10 {
            try await Task.sleep(nanoseconds: 500_000_000)
            downloadsInProgress[catalogModel.id] = Double(i) / 10.0
        }

        // In reality, would download from catalogModel.url
        // For now, create a placeholder local model
        let localModel = LocalModel(
            id: catalogModel.id,
            name: catalogModel.name,
            path: "models/\(catalogModel.name).gguf",
            sizeBytes: catalogModel.sizeBytes,
            format: .gguf,
            quantization: catalogModel.quantization
        )
        localModels.append(localModel)

        downloadsInProgress.removeValue(forKey: catalogModel.id)
    }

    func clearDownloadError(for id: String) {
        downloadErrors.removeValue(forKey: id)
    }

    func deleteModel(_ model: LocalModel) throws {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Models")
            .appendingPathComponent(model.path)
        try FileManager.default.removeItem(at: url)
        localModels.removeAll { $0.id == model.id }
    }

    func selectModel(_ model: LocalModel) {
        // This would be handled by AppState
    }
}

// MARK: - Model Types

struct LocalModel: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let path: String
    let sizeBytes: Int64
    let format: LocalModelFormat
    let quantization: String
    var lastUsed: Date?
    var isLoaded: Bool = false

    init(id: String = UUID().uuidString, name: String, path: String, sizeBytes: Int64, format: LocalModelFormat, quantization: String) {
        self.id = id
        self.name = name
        self.path = path
        self.sizeBytes = sizeBytes
        self.format = format
        self.quantization = quantization
    }

    init?(url: URL) {
        let name = url.deletingPathExtension().lastPathComponent
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        self.id = UUID().uuidString
        self.name = name
        self.path = url.lastPathComponent
        self.sizeBytes = Int64(size)
        self.format = .gguf
        self.quantization = "Unknown"
    }
    
    /// Full URL to the local model file
    var localURL: URL {
        let documentsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        return documentsURL.appendingPathComponent("Models").appendingPathComponent(path)
    }

    var formattedSize: String {
        let mb = Double(sizeBytes) / (1024 * 1024)
        if mb >= 1024 {
            return String(format: "%.2f GB", mb / 1024)
        }
        return String(format: "%.0f MB", mb)
    }

    var approxRAMGB: Double {
        Double(sizeBytes) / (1024 * 1024 * 1024) * 1.2 // Rough estimate
    }
    
    /// Convert to ModelInfo for inference
    func toModelInfo() -> ModelInfo {
        ModelInfo(
            id: id,
            name: name,
            format: format,
            sizeMB: Double(sizeBytes) / (1024 * 1024),
            isLocal: true,
            isLoaded: isLoaded,
            localURL: URL(fileURLWithPath: path),
            downloadURL: nil,
            contextLength: 4096,
            supportsVision: false,
            supportsTools: false,
            supportsReasoning: false,
            quantization: quantization,
            parameterCount: nil,
            architecture: nil,
            description: nil,
            hfRepo: nil,
            sha256: nil
        )
    }
}

struct RemoteModel: Identifiable, Codable, Hashable {
    let id: String
    let name: String
    let description: String
    let endpoint: String
    let supportsStreaming: Bool
    let supportsTools: Bool
    let maxContextLength: Int

    /// Convert to ModelInfo for inference calls.
    func toModelInfo() -> ModelInfo {
        ModelInfo(
            id: id,
            name: name,
            format: ModelInfo.ModelFormat.remote,
            sizeMB: 0,
            isLocal: false,
            isLoaded: false,
            localURL: nil,
            downloadURL: endpoint,
            contextLength: maxContextLength,
            supportsVision: false,
            supportsTools: supportsTools,
            supportsReasoning: false,
            quantization: nil,
            parameterCount: nil,
            architecture: nil,
            description: description,
            hfRepo: nil,
            sha256: nil
        )
    }
}

