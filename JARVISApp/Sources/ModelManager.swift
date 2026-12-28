import Foundation

/// Model management: download, import, load, and list GGUF/MLX models.
@MainActor
final class ModelManager: ObservableObject {
    static let shared = ModelManager()

    @Published var availableModels: [ModelInfo] = []
    @Published var downloadsInProgress: [String: Double] = [:] // modelId -> progress 0-1
    @Published var selectedModel: ModelInfo?

    private let modelsDirectory: URL

    private init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.modelsDirectory = docs.appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
        loadModelsFromDisk()
    }

    private func loadModelsFromDisk() {
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: modelsDirectory, includingPropertiesForKeys: nil) else { return }

        var models: [ModelInfo] = []
        for url in urls where url.pathExtension == "gguf" {
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
            let name = url.deletingPathExtension().lastPathComponent
            models.append(ModelInfo(
                id: name,
                name: name,
                format: .gguf,
                sizeMB: Double(size) / 1_048_576,
                isLocal: true,
                isLoaded: false,
                localURL: url,
                downloadURL: nil,
                contextLength: 4096,
                supportsVision: false,
                supportsTools: false
            ))
        }
        availableModels = models
    }

    func selectModel(_ model: ModelInfo) {
        selectedModel = model
    }

    /// Download a model from a URL.
    func downloadModel(from urlString: String, modelId: String) async throws {
        guard let url = URL(string: urlString) else { return }

        downloadsInProgress[modelId] = 0.0

        let (asyncBytes, response) = try await URLSession.shared.bytes(from: url)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode) else {
            throw ModelError.downloadFailed
        }

        let expectedLength = httpResponse.expectedContentLength
        let destinationURL = modelsDirectory.appendingPathComponent("\(modelId).gguf")

        try FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)

        // Create the file if it doesn't exist
        if !FileManager.default.fileExists(atPath: destinationURL.path) {
            FileManager.default.createFile(atPath: destinationURL.path, contents: nil)
        }

        var received: Int64 = 0
        let fileHandle = try FileHandle(forWritingTo: destinationURL)

        var buffer = Data()
        buffer.reserveCapacity(65536)
        for try await byte in asyncBytes {
            buffer.append(byte)
            if buffer.count >= 65536 {
                try fileHandle.write(contentsOf: buffer)
                received += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)
                if expectedLength > 0 {
                    let progress = Double(received) / Double(expectedLength)
                    await MainActor.run {
                        self.downloadsInProgress[modelId] = progress
                    }
                }
            }
        }
        if !buffer.isEmpty {
            try fileHandle.write(contentsOf: buffer)
            received += Int64(buffer.count)
            if expectedLength > 0 {
                let progress = Double(received) / Double(expectedLength)
                await MainActor.run {
                    self.downloadsInProgress[modelId] = progress
                }
            }
        }

        try fileHandle.close()

        await MainActor.run {
            self.downloadsInProgress.removeValue(forKey: modelId)
            self.loadModelsFromDisk()
        }
    }

    /// Import a model from the Files app (document picker URL).
    /// `url` comes from `.fileImporter` as a security-scoped URL; access must be
    /// started before reading and stopped afterwards. Copying runs off the main
    /// actor because GGUF files can be several gigabytes.
    func importModel(from url: URL) async throws {
        guard url.pathExtension.lowercased() == "gguf" else {
            throw ModelError.invalidModel
        }
        let destURL = modelsDirectory.appendingPathComponent(url.lastPathComponent)
        try await Task.detached(priority: .utility) {
            let didStart = url.startAccessingSecurityScopedResource()
            defer {
                if didStart { url.stopAccessingSecurityScopedResource() }
            }
            if FileManager.default.fileExists(atPath: destURL.path) {
                try FileManager.default.removeItem(at: destURL)
            }
            try FileManager.default.copyItem(at: url, to: destURL)
        }.value
        loadModelsFromDisk()
    }

    func deleteModel(_ model: ModelInfo) throws {
        guard let url = model.localURL else { return }
        try FileManager.default.removeItem(at: url)
        loadModelsFromDisk()
    }

    var localModels: [ModelInfo] {
        availableModels.filter { $0.isLocal }
    }

    var remoteModels: [ModelInfo] {
        availableModels.filter { !$0.isLocal }
    }
}

enum ModelError: Error, LocalizedError {
    case downloadFailed
    case importFailed
    case invalidModel

    var errorDescription: String? {
        switch self {
        case .downloadFailed: return "Model download failed"
        case .importFailed: return "Model import failed"
        case .invalidModel: return "Invalid model file"
        }
    }
}
