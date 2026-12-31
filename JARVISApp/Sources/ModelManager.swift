import Foundation
import Combine

/// Model management: download, import, verify, select, and list GGUF and remote models.
@MainActor
final class ModelManager: ObservableObject {
    static let shared = ModelManager()

    static let remoteVMId = "jarvis-vm"

    @Published var availableModels: [ModelInfo] = []
    @Published var downloadsInProgress: [String: Double] = [:] // modelId -> progress 0-1
    @Published var downloadErrors: [String: String] = [:]
    @Published var selectedModel: ModelInfo?

    private let modelsDirectory: URL
    private let defaults: UserDefaults
    private let selectedModelKey = "jarvis.selectedModelId"

    private init(defaults: UserDefaults = .standard) {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.modelsDirectory = docs.appendingPathComponent("Models", isDirectory: true)
        self.defaults = defaults
        try? FileManager.default.createDirectory(at: modelsDirectory, withIntermediateDirectories: true)
        loadModelsFromDisk()
        restoreSelection()
    }

    // MARK: - Model listing

    private func loadModelsFromDisk() {
        var localModels: [ModelInfo] = []
        if let urls = try? FileManager.default.contentsOfDirectory(
            at: modelsDirectory,
            includingPropertiesForKeys: [.fileSizeKey],
            options: [.skipsHiddenFiles]
        ) {
            for url in urls where url.pathExtension.lowercased() == "gguf" {
                localModels.append(makeLocalModelInfo(for: url))
            }
        }
        localModels.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        availableModels = localModels + [remoteVMModel]
    }

    private func makeLocalModelInfo(for url: URL) -> ModelInfo {
        let fileName = url.lastPathComponent
        let catalog = ModelCatalog.model(matchingFileName: fileName)
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        let fallbackName = url.deletingPathExtension().lastPathComponent
        return ModelInfo(
            id: catalog?.id ?? fallbackName,
            name: catalog?.name ?? fallbackName,
            format: .gguf,
            sizeMB: Double(size) / 1_048_576,
            isLocal: true,
            isLoaded: false,
            localURL: url,
            downloadURL: nil,
            contextLength: 4096,
            supportsVision: false,
            supportsTools: catalog?.supportsTools ?? true
        )
    }

    private var remoteVMModel: ModelInfo {
        ModelInfo(
            id: Self.remoteVMId,
            name: "JARVIS VM (Cloud)",
            format: .remote,
            sizeMB: 0,
            isLocal: false,
            isLoaded: false,
            localURL: nil,
            downloadURL: "https://jarvis-ec2.taildddc83.ts.net:8444/chat",
            contextLength: 4096,
            supportsVision: false,
            supportsTools: false
        )
    }

    private func restoreSelection() {
        let storedId = defaults.string(forKey: selectedModelKey)
        if let storedId, let stored = availableModels.first(where: { $0.id == storedId }) {
            selectedModel = stored
            return
        }

        // Prefer a downloaded local model (recommended 2B first), otherwise fall back
        // to the JARVIS VM cloud model so chat still works out of the box.
        let recommendedId = ModelCatalog.models.first(where: { $0.isRecommended })?.id
        let locals = localModels
        let fallback = locals.first(where: { $0.id == recommendedId }) ?? locals.first ?? remoteModels.first
        selectedModel = fallback
        if let fallback {
            defaults.set(fallback.id, forKey: selectedModelKey)
        }
    }

    private func reconcileSelectedModel() {
        guard let current = selectedModel else {
            restoreSelection()
            return
        }
        if let updated = availableModels.first(where: { $0.id == current.id }) {
            if updated != current {
                selectedModel = updated
            }
        } else {
            selectedModel = nil
            restoreSelection()
        }
    }

    /// Re-scan the Models directory and keep selection consistent.
    func refreshModels() {
        loadModelsFromDisk()
        reconcileSelectedModel()
    }

    func selectModel(_ model: ModelInfo) {
        if selectedModel != model {
            selectedModel = model
        } else {
            // Re-emit so observers can retry loading after a previous failure.
            selectedModel = model
        }
        defaults.set(model.id, forKey: selectedModelKey)
    }

    var localModels: [ModelInfo] {
        availableModels.filter { $0.isLocal }
    }

    var remoteModels: [ModelInfo] {
        availableModels.filter { !$0.isLocal }
    }

    func localModel(forCatalogModel catalogModel: CatalogModel) -> ModelInfo? {
        localModels.first { model in
            guard let path = model.localURL else { return false }
            return path.lastPathComponent.lowercased() == catalogModel.fileName.lowercased()
        }
    }

    func isDownloading(_ catalogModel: CatalogModel) -> Bool {
        downloadsInProgress[catalogModel.id] != nil
    }

    // MARK: - Catalog downloads

    @discardableResult
    func downloadCatalogModel(_ catalogModel: CatalogModel, useBackgroundSession: Bool = false) async throws -> ModelInfo {
        if downloadsInProgress[catalogModel.id] != nil {
            throw ModelError.downloadInProgress
        }
        guard let url = catalogModel.downloadURL else {
            throw ModelError.invalidDownloadURL
        }

        let requiredBytes = catalogModel.sizeBytes + 100 * 1_048_576
        let availableBytes = availableDiskBytes()
        if availableBytes > 0 && availableBytes < requiredBytes {
            let error = ModelDownloadError.insufficientDiskSpace(
                requiredMB: requiredBytes / 1_048_576,
                availableMB: availableBytes / 1_048_576
            )
            downloadErrors[catalogModel.id] = error.localizedDescription
            throw error
        }

        let destination = modelsDirectory.appendingPathComponent(catalogModel.fileName)
        downloadsInProgress[catalogModel.id] = 0.0
        downloadErrors[catalogModel.id] = nil

        let bgIdentifier = useBackgroundSession ? "com.sanju.jarvis.agi.model-download.\(catalogModel.id)" : nil
        let config = DownloadConfig(
            url: url,
            destination: destination,
            expectedBytes: catalogModel.sizeBytes,
            expectedSHA256: catalogModel.sha256,
            useBackgroundSession: useBackgroundSession,
            backgroundIdentifier: bgIdentifier
        )

        do {
            _ = try await ModelDownloader.download(
                with: config,
                onProgress: { [weak self] progress in
                    Task { @MainActor [weak self] in
                        guard let self, self.downloadsInProgress[catalogModel.id] != nil else { return }
                        self.downloadsInProgress[catalogModel.id] = progress
                    }
                }
            )

            downloadsInProgress[catalogModel.id] = nil
            loadModelsFromDisk()
            reconcileSelectedModel()
            guard let downloaded = availableModels.first(where: {
                $0.localURL?.standardizedFileURL.path == destination.standardizedFileURL.path
            }) else {
                throw ModelError.importFailed
            }
            selectModel(downloaded)
            return downloaded
        } catch {
            downloadsInProgress[catalogModel.id] = nil
            downloadErrors[catalogModel.id] = error.localizedDescription
            loadModelsFromDisk()
            reconcileSelectedModel()
            throw error
        }
    }

    func clearDownloadError(for catalogId: String) {
        downloadErrors[catalogId] = nil
    }

    /// Legacy download entry point retained for compatibility with older views.
    /// New code should use `downloadCatalogModel(_:)` so SHA-256 and size are verified.
    func downloadModel(from urlString: String, modelId: String) async throws {
        guard let url = URL(string: urlString) else {
            throw ModelError.invalidDownloadURL
        }
        let safeName = (modelId as NSString).lastPathComponent
        let fileName = safeName.lowercased().hasSuffix(".gguf") ? safeName : "\(safeName).gguf"
        let destination = modelsDirectory.appendingPathComponent(fileName)

        downloadsInProgress[modelId] = 0.0
        downloadErrors[modelId] = nil
        do {
            _ = try await ModelDownloader.download(
                from: url,
                to: destination,
                expectedBytes: 0,
                expectedSHA256: "",
                onProgress: { [weak self] progress in
                    Task { @MainActor [weak self] in
                        guard let self, self.downloadsInProgress[modelId] != nil else { return }
                        self.downloadsInProgress[modelId] = progress
                    }
                }
            )
            downloadsInProgress[modelId] = nil
            loadModelsFromDisk()
            reconcileSelectedModel()
            if let downloaded = availableModels.first(where: {
                $0.localURL?.standardizedFileURL.path == destination.standardizedFileURL.path
            }) {
                selectModel(downloaded)
            }
        } catch {
            downloadsInProgress[modelId] = nil
            downloadErrors[modelId] = error.localizedDescription
            loadModelsFromDisk()
            reconcileSelectedModel()
            throw error
        }
    }

    // MARK: - Import from Files / share sheet

    /// Import a GGUF model from the Files app (document picker / share sheet URL).
    /// `url` may be a security-scoped URL; access is started and stopped around the copy.
    /// The file is staged, validated for GGUF magic bytes, then moved into place.
    @discardableResult
    func importModel(from url: URL) async throws -> ModelInfo {
        guard url.pathExtension.lowercased() == "gguf" else {
            throw ModelError.invalidModel
        }

        let destURL = modelsDirectory.appendingPathComponent(url.lastPathComponent)
        let samePath = url.standardizedFileURL.path == destURL.standardizedFileURL.path

        if !samePath {
            let stagingURL = destURL.appendingPathExtension("part")
            try await Task.detached(priority: .utility) { [stagingURL, destURL] in
                let didStart = url.startAccessingSecurityScopedResource()
                defer {
                    if didStart { url.stopAccessingSecurityScopedResource() }
                }
                let manager = FileManager.default
                try? manager.removeItem(at: stagingURL)
                try manager.copyItem(at: url, to: stagingURL)

                guard ModelManager.hasGGUFMagic(at: stagingURL) else {
                    try? manager.removeItem(at: stagingURL)
                    throw ModelError.invalidModel
                }

                if manager.fileExists(atPath: destURL.path) {
                    try manager.removeItem(at: destURL)
                }
                try manager.moveItem(at: stagingURL, to: destURL)
            }.value
        } else {
            guard ModelManager.hasGGUFMagic(at: destURL) else {
                throw ModelError.invalidModel
            }
        }

        loadModelsFromDisk()
        reconcileSelectedModel()
        guard let imported = availableModels.first(where: {
            $0.localURL?.standardizedFileURL.path == destURL.standardizedFileURL.path
        }) else {
            throw ModelError.importFailed
        }
        selectModel(imported)
        return imported
    }

    // MARK: - Deletion

    func deleteModel(_ model: ModelInfo) throws {
        guard model.isLocal, let url = model.localURL else {
            throw ModelError.cannotDeleteRemoteModel
        }
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
        try? FileManager.default.removeItem(at: url.appendingPathExtension("part"))
        loadModelsFromDisk()
        reconcileSelectedModel()
    }

    // MARK: - Helpers

    private func availableDiskBytes() -> Int64 {
        guard let values = try? modelsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let capacity = values.volumeAvailableCapacityForImportantUsage else {
            return -1
        }
        return Int64(capacity)
    }

    nonisolated private static func hasGGUFMagic(at url: URL) -> Bool {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: 4), data.count == 4 else { return false }
        return data == Data([0x47, 0x47, 0x55, 0x46]) // "GGUF"
    }
}

enum ModelError: Error, LocalizedError {
    case downloadFailed
    case downloadInProgress
    case invalidDownloadURL
    case importFailed
    case invalidModel
    case cannotDeleteRemoteModel

    var errorDescription: String? {
        switch self {
        case .downloadFailed:
            return "Model download failed."
        case .downloadInProgress:
            return "This model is already downloading."
        case .invalidDownloadURL:
            return "The model download URL is invalid."
        case .importFailed:
            return "Could not import the model file."
        case .invalidModel:
            return "Invalid model file. Only valid .gguf files can be imported."
        case .cannotDeleteRemoteModel:
            return "The JARVIS VM cloud model is built in and cannot be deleted."
        }
    }
}
