//
//  ImportModelIntent.swift
//  JARVISApp
//
//  Import a GGUF model file from Files app or share sheet.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct ImportModelIntent: AppIntent {
    static let title: LocalizedStringResource = "Import JARVIS Model"
    static let description = IntentDescription(
        "Import a GGUF model file from the Files app, share sheet, or AirDrop.",
        categoryName: "Models",
        searchKeywords: ["import", "model", "gguf", "file", "add"]
    )

    @Parameter(title: "Model File", description: "GGUF model file to import (.gguf)")
    var modelFile: IntentFile

    @Parameter(title: "Auto Select", description: "Automatically select and load the imported model", default: true)
    var autoSelect: Bool

    @Parameter(title: "Model Name", description: "Optional custom name for the model")
    var customName: String?

    public init() {}

    public init(modelFile: IntentFile, autoSelect: Bool = true, customName: String? = nil) {
        self.modelFile = modelFile
        self.autoSelect = autoSelect
        self.customName = customName
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let modelManager = await MainActor.run { ModelManager.shared }
        let appState = await MainActor.run { AppState.shared }

        // Validate file extension
        guard modelFile.url.pathExtension.lowercased() == "gguf" else {
            throw IntentError("File must be a .gguf model file")
        }

        // Check file exists and is readable
        guard FileManager.default.fileExists(atPath: modelFile.url.path) else {
            throw IntentError("Model file not found")
        }

        // Check GGUF magic bytes
        guard await MainActor.run ({ ModelManager.hasGGUFMagic(at: modelFile.url) }) else {
            throw IntentError("Invalid GGUF file (missing magic bytes)")
        }

        // Import the model
        let importedModel = try await modelManager.importModel(from: modelFile.url)

        // Apply custom name if provided (would need model renaming support)
        // For now, the model keeps its filename-based name

        if autoSelect {
            await MainActor.run { appState.selectModel(importedModel) }
            // Model loading is triggered automatically via AppState subscription
        }

        let sizeMB = String(format: "%.1f", importedModel.sizeMB)
        return .result(
            value: "Imported \(importedModel.name) (\(sizeMB) MB)\(autoSelect ? " and selected" : "")",
            dialog: "Model imported successfully. \(autoSelect ? "Loading now." : "Ready to use.")",
            view: ImportModelResultView(model: importedModel, autoSelected: autoSelect)
        )
    }
}

/// Result view for model import
@available(iOS 16.0, *)
struct ImportModelResultView: View {
    let model: ModelInfo
    let autoSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "cpu.fill")
                    .foregroundColor(.cyan)
                Text("Model Imported")
                    .font(.headline)
                Spacer()
                if autoSelected {
                    Text("ACTIVE")
                        .font(.caption2.weight(.bold))
                        .foregroundColor(.green)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.green.opacity(0.2))
                        .cornerRadius(4)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                InfoRow(label: "Name", value: model.name)
                InfoRow(label: "ID", value: model.id)
                InfoRow(label: "Size", value: String(format: "%.1f MB", model.sizeMB))
                InfoRow(label: "Format", value: model.format.rawValue.uppercased())
                InfoRow(label: "Context", value: "\(model.contextLength) tokens")
                if model.supportsTools {
                    InfoRow(label: "Tools", value: "Supported ✓")
                }
                if model.supportsVision {
                    InfoRow(label: "Vision", value: "Supported ✓")
                }
            }

            if !autoSelected {
                Text("Select this model in Brain to start using it")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(.top, 4)
            }
        }
        .padding()
    }
}

@available(iOS 16.0, *)
struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.caption.monospaced())
        }
    }
}

/// Intent to download a model from the catalog
@available(iOS 16.0, *)
@preconcurrency
struct DownloadModelIntent: AppIntent {
    static let title: LocalizedStringResource = "Download JARVIS Model"
    static let description = IntentDescription("Download a model from the JARVIS model catalog")

    @Parameter(title: "Model", description: "Model to download from catalog")
    var model: JARVISModelEntity

    @Parameter(title: "Background", description: "Download in background (continues if app closes)", default: false)
    var background: Bool

    public init() {}

    public init(model: JARVISModelEntity, background: Bool = false) {
        self.model = model
        self.background = background
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let modelManager = await MainActor.run { ModelManager.shared }
        let appState = await MainActor.run { AppState.shared }

        // Find catalog model
        let catalogModel = ModelCatalog.models.first(where: { $0.id == model.id })
        guard let catalog = catalogModel else {
            throw IntentError("Model not found in catalog")
        }

        guard !catalog.isLocalOnly else {
            throw IntentError("This model is local-only and cannot be downloaded")
        }

        // Check if already downloading
        if await MainActor.run ({ modelManager.isDownloading(catalog) }) {
            throw IntentError("Model is already downloading")
        }

        // Check disk space
        let requiredMB = catalog.sizeMB + 100 // buffer
        let availableMB = await getAvailableDiskSpaceMB()
        if availableMB > 0 && availableMB < requiredMB {
            throw IntentError("Insufficient disk space. Need \(requiredMB) MB, have \(Int(availableMB)) MB")
        }

        // Start download
        do {
            let downloaded = try await modelManager.downloadCatalogModel(catalog, useBackgroundSession: background)

            return .result(
                value: "Downloaded \(downloaded.name) (\(String(format: "%.1f", downloaded.sizeMB)) MB)",
                dialog: "Download complete. Model ready to use.",
                view: DownloadModelResultView(model: downloaded, background: background)
            )
        } catch {
            throw IntentError("Download failed: \(error.localizedDescription)")
        }
    }

    private func getAvailableDiskSpaceMB() async -> Double {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        if let values = try? docs.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let capacity = values.volumeAvailableCapacityForImportantUsage {
            return Double(capacity) / 1_048_576
        }
        return -1
    }
}

@available(iOS 16.0, *)
struct DownloadModelResultView: View {
    let model: ModelInfo
    let background: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "arrow.down.circle.fill")
                    .foregroundColor(.green)
                Text("Download Complete")
                    .font(.headline)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 8) {
                InfoRow(label: "Name", value: model.name)
                InfoRow(label: "Size", value: String(format: "%.1f MB", model.sizeMB))
                InfoRow(label: "Format", value: model.format.rawValue.uppercased())
                if background {
                    InfoRow(label: "Mode", value: "Background")
                }
            }

            Text("Model is ready. Select it in Brain to start chatting.")
                .font(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 4)
        }
        .padding()
    }
}

@available(iOS 16.0, *)
struct InfoRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.caption)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.caption.monospaced())
        }
    }
}

/// Intent to delete a local model
@available(iOS 16.0, *)
@preconcurrency
struct DeleteModelIntent: AppIntent {
    static let title: LocalizedStringResource = "Delete JARVIS Model"
    static let description = IntentDescription("Delete a local GGUF model file")

    @Parameter(title: "Model", description: "Local model to delete")
    var model: JARVISModelEntity

    @Parameter(title: "Confirm", description: "Confirm deletion (cannot be undone)", default: false)
    var confirm: Bool

    public init() {}

    public init(model: JARVISModelEntity, confirm: Bool = false) {
        self.model = model
        self.confirm = confirm
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard confirm else {
            throw IntentError("Please confirm to delete the model")
        }

        let modelManager = await MainActor.run { ModelManager.shared }
        let appState = await MainActor.run { AppState.shared }

        guard let targetModel = await MainActor.run ({ modelManager.availableModels.first(where: { $0.id == model.id }) }) else {
            throw IntentError("Model not found")
        }

        guard targetModel.isLocal else {
            throw IntentError("Cannot delete remote/cloud models")
        }

        try await MainActor.run { try modelManager.deleteModel(targetModel) }

        return .result(
            value: "Deleted \(targetModel.name)",
            dialog: "Model deleted."
        )
    }
}
