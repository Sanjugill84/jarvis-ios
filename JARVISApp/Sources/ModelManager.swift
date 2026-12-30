import Foundation

/// Model management: download, import, load, and list GGUF/MLX models.
@MainActor
final class ModelManager: ObservableObject {
    static let shared = ModelManager()

    @Published var availableModels: [ModelInfo] = []
    @Published var downloadsInProgress: [String: Double] = [:] // modelId -> progress 0-1
    @Published var selectedModel: ModelInfo?

    private let modelsDirectory: URL
    private var activeModelOperations: Set<String> = []

    private static let maximumModelFileSize: Int64 = 16 * 1_024 * 1_024 * 1_024
    private static let minimumFreeStorageReserve: Int64 = 512 * 1_024 * 1_024

    private func safeModelIdentifier(_ raw: String) throws -> String {
        let baseName = (raw as NSString).deletingPathExtension
        let allowed = CharacterSet(
            charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-"
        )
        let sanitized = String(
            baseName.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        ).trimmingCharacters(in: CharacterSet(charactersIn: ".-_"))

        guard !sanitized.isEmpty,
              sanitized.count <= 120,
              !sanitized.contains(".."),
              sanitized != ".",
              sanitized != ".." else {
            throw ModelError.invalidModelIdentifier
        }
        return sanitized
    }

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

    /// Download a GGUF model into a temporary file, verify it, then atomically install it.
    /// Interrupted or invalid downloads never overwrite the user's existing model.
    func downloadModel(from urlString: String, modelId: String) async throws {
        guard let url = URL(string: urlString),
              let scheme = url.scheme?.lowercased(),
              scheme == "https",
              url.host != nil,
              url.user == nil,
              url.password == nil,
              url.pathExtension.lowercased() == "gguf" else {
            throw ModelError.secureTransportRequired
        }

        let safeModelId = try safeModelIdentifier(modelId)
        guard activeModelOperations.insert(safeModelId).inserted else {
            throw ModelError.operationInProgress
        }
        defer { activeModelOperations.remove(safeModelId) }

        try FileManager.default.createDirectory(
            at: modelsDirectory,
            withIntermediateDirectories: true
        )
        let root = modelsDirectory.standardizedFileURL
        let destinationURL = root.appendingPathComponent("\(safeModelId).gguf").standardizedFileURL
        guard destinationURL.deletingLastPathComponent() == root else {
            throw ModelError.invalidModelIdentifier
        }

        let temporaryURL = root.appendingPathComponent(".download-\(UUID().uuidString).tmp")
        downloadsInProgress[safeModelId] = 0
        defer {
            downloadsInProgress.removeValue(forKey: safeModelId)
            try? FileManager.default.removeItem(at: temporaryURL)
        }

        let (asyncBytes, response) = try await URLSession.shared.bytes(from: url)
        guard let httpResponse = response as? HTTPURLResponse,
              (200...299).contains(httpResponse.statusCode),
              httpResponse.url?.scheme?.lowercased() == "https" else {
            throw ModelError.downloadFailed
        }

        let expectedLength = httpResponse.expectedContentLength
        let fileSystem = try FileManager.default.attributesOfFileSystem(forPath: root.path)
        guard let freeBytes = (fileSystem[.systemFreeSize] as? NSNumber)?.int64Value else {
            throw ModelError.insufficientStorage
        }
        let usableBytes = freeBytes - Self.minimumFreeStorageReserve
        let maximumAllowedBytes = min(Self.maximumModelFileSize, usableBytes)
        guard maximumAllowedBytes > 0,
              expectedLength <= 0 || expectedLength <= maximumAllowedBytes else {
            throw ModelError.insufficientStorage
        }

        guard FileManager.default.createFile(atPath: temporaryURL.path, contents: nil) else {
            throw ModelError.downloadFailed
        }

        let handle = try FileHandle(forWritingTo: temporaryURL)
        var received: Int64 = 0
        var buffer = Data()
        buffer.reserveCapacity(65_536)
        var lastProgressUpdate = Date.distantPast

        do {
            for try await byte in asyncBytes {
                try Task.checkCancellation()
                buffer.append(byte)
                if buffer.count >= 65_536 {
                    let nextReceived = received.addingReportingOverflow(Int64(buffer.count))
                    guard !nextReceived.overflow,
                          nextReceived.partialValue <= maximumAllowedBytes else {
                        throw ModelError.insufficientStorage
                    }
                    try handle.write(contentsOf: buffer)
                    received = nextReceived.partialValue
                    buffer.removeAll(keepingCapacity: true)

                    if expectedLength > 0, Date().timeIntervalSince(lastProgressUpdate) >= 0.25 {
                        downloadsInProgress[safeModelId] = min(
                            Double(received) / Double(expectedLength),
                            0.99
                        )
                        lastProgressUpdate = Date()
                    }
                }
            }
            if !buffer.isEmpty {
                let nextReceived = received.addingReportingOverflow(Int64(buffer.count))
                guard !nextReceived.overflow,
                      nextReceived.partialValue <= maximumAllowedBytes else {
                    throw ModelError.insufficientStorage
                }
                try handle.write(contentsOf: buffer)
                received = nextReceived.partialValue
            }
            try handle.close()
        } catch {
            try? handle.close()
            throw error
        }

        if expectedLength > 0, received != expectedLength {
            throw ModelError.downloadIncomplete
        }
        guard received >= 8,
              let fileHandle = try? FileHandle(forReadingFrom: temporaryURL) else {
            throw ModelError.invalidModel
        }
        defer { try? fileHandle.close() }
        let header = try fileHandle.read(upToCount: 8) ?? Data()
        guard header.count == 8,
              Data(header.prefix(4)) == Data("GGUF".utf8) else {
            throw ModelError.invalidModel
        }
        let version = header[4...7].enumerated().reduce(UInt32(0)) {
            $0 | (UInt32($1.element) << (UInt32($1.offset) * 8))
        }
        guard version == 2 || version == 3 else {
            throw ModelError.invalidModel
        }

        if FileManager.default.fileExists(atPath: destinationURL.path) {
            _ = try FileManager.default.replaceItemAt(
                destinationURL,
                withItemAt: temporaryURL,
                backupItemName: nil,
                options: [.usingNewMetadataOnly]
            )
        } else {
            try FileManager.default.moveItem(at: temporaryURL, to: destinationURL)
        }

        downloadsInProgress[safeModelId] = 1.0
        loadModelsFromDisk()
    }

    /// Import a model from the Files app (document picker URL).
    /// `url` comes from `.fileImporter` as a security-scoped URL; access must be
    /// started before reading and stopped afterwards. Copying runs off the main
    /// actor because GGUF files can be several gigabytes.
    func importModel(from url: URL) async throws {
        guard url.pathExtension.lowercased() == "gguf" else {
            throw ModelError.invalidModel
        }

        let safeModelId = try safeModelIdentifier(url.lastPathComponent)
        guard activeModelOperations.insert(safeModelId).inserted else {
            throw ModelError.operationInProgress
        }
        defer { activeModelOperations.remove(safeModelId) }

        try FileManager.default.createDirectory(
            at: modelsDirectory,
            withIntermediateDirectories: true
        )
        let root = modelsDirectory.standardizedFileURL
        let destinationURL = root.appendingPathComponent("\(safeModelId).gguf").standardizedFileURL
        guard destinationURL.deletingLastPathComponent() == root else {
            throw ModelError.invalidModelIdentifier
        }
        let temporaryURL = root.appendingPathComponent(".import-\(UUID().uuidString).tmp")
        let maximumFileSize = Self.maximumModelFileSize
        let minimumFreeStorageReserve = Self.minimumFreeStorageReserve

        try await Task.detached(priority: .utility) {
            let didStart = url.startAccessingSecurityScopedResource()
            defer {
                if didStart { url.stopAccessingSecurityScopedResource() }
                try? FileManager.default.removeItem(at: temporaryURL)
            }

            // Refuse before copying a multi-gigabyte source if the sandbox cannot
            // retain the new file plus a practical 512 MB OS/app storage reserve.
            let sourceAttributes = try FileManager.default.attributesOfItem(atPath: url.path)
            guard let sourceSize = (sourceAttributes[.size] as? NSNumber)?.int64Value,
                  sourceSize >= 8,
                  sourceSize <= maximumFileSize else {
                throw ModelError.invalidModel
            }
            let fileSystem = try FileManager.default.attributesOfFileSystem(forPath: root.path)
            guard let freeBytes = (fileSystem[.systemFreeSize] as? NSNumber)?.int64Value else {
                throw ModelError.insufficientStorage
            }
            let requiredBytes = sourceSize.addingReportingOverflow(minimumFreeStorageReserve)
            guard !requiredBytes.overflow, freeBytes >= requiredBytes.partialValue else {
                throw ModelError.insufficientStorage
            }

            try FileManager.default.copyItem(at: url, to: temporaryURL)
            let attributes = try FileManager.default.attributesOfItem(atPath: temporaryURL.path)
            guard let fileSize = (attributes[.size] as? NSNumber)?.int64Value,
                  fileSize == sourceSize,
                  fileSize >= 8,
                  fileSize <= maximumFileSize else {
                throw ModelError.invalidModel
            }

            let fileHandle = try FileHandle(forReadingFrom: temporaryURL)
            defer { try? fileHandle.close() }
            let header = try fileHandle.read(upToCount: 8) ?? Data()
            guard header.count == 8,
                  Data(header.prefix(4)) == Data("GGUF".utf8) else {
                throw ModelError.invalidModel
            }
            let version = header[4...7].enumerated().reduce(UInt32(0)) {
                $0 | (UInt32($1.element) << (UInt32($1.offset) * 8))
            }
            guard version == 2 || version == 3 else {
                throw ModelError.invalidModel
            }

            if FileManager.default.fileExists(atPath: destinationURL.path) {
                _ = try FileManager.default.replaceItemAt(
                    destinationURL,
                    withItemAt: temporaryURL,
                    backupItemName: nil,
                    options: [.usingNewMetadataOnly]
                )
            } else {
                try FileManager.default.moveItem(at: temporaryURL, to: destinationURL)
            }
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
    case operationInProgress
    case downloadIncomplete
    case secureTransportRequired
    case invalidModelIdentifier
    case insufficientStorage
    case importFailed
    case invalidModel

    var errorDescription: String? {
        switch self {
        case .downloadFailed: return "Model download failed or the server rejected the request."
        case .operationInProgress: return "An operation for this model is already in progress."
        case .downloadIncomplete: return "The downloaded model size does not match the server's declared file size."
        case .secureTransportRequired: return "Model downloads require an HTTPS URL to a .gguf file."
        case .invalidModelIdentifier: return "Model file name contains invalid or unsafe characters."
        case .insufficientStorage: return "There is not enough free iPhone storage to download or import this model safely."
        case .importFailed: return "Model import failed."
        case .invalidModel: return "The downloaded file is not a valid GGUF model."
        }
    }
}
