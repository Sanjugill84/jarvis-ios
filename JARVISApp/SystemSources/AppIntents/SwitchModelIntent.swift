//
//  SwitchModelIntent.swift
//  JARVISApp
//
//  Switch model with optional quantization selection intent.
//

import Foundation
import AppIntents

@available(iOS 16.0, *)
@preconcurrency
struct SwitchModelIntent: AppIntent {
    static let title: LocalizedStringResource = "Switch JARVIS Model"
    static let description = IntentDescription(
        "Switch to a different AI model. Optionally specify quantization for local models.",
        categoryName: "Models",
        searchKeywords: ["model", "switch", "change", "quantization", "gguf"]
    )

    @Parameter(title: "Model", description: "The model to switch to")
    var model: JARVISModelEntity

    @Parameter(title: "Quantization", description: "Quantization level (e.g., Q4_K_M, Q8_0). Only applies to local GGUF models.")
    var quantization: String?

    @Parameter(title: "Auto Load", description: "Automatically load the model after switching", default: true)
    var autoLoad: Bool

    public init() {}

    public init(model: JARVISModelEntity, quantization: String? = nil, autoLoad: Bool = true) {
        self.model = model
        self.quantization = quantization
        self.autoLoad = autoLoad
    }

    public func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let modelManager = await MainActor.run { ModelManager.shared }
        let appState = await MainActor.run { AppState.shared }

        // Find the model in available models
        guard let targetModel = await MainActor.run ({ modelManager.availableModels.first(where: { $0.id == model.id }) }) else {
            throw IntentError("Model '\(model.name)' not found in available models")
        }

        // If quantization is specified and model is local, we'd need to handle that
        // For now, quantization selection would require re-downloading or having multiple versions
        if let quant = quantization, targetModel.isLocal {
            // Check if a version with this quantization exists
            // In practice, this would involve checking for multiple quantization files
        }

        // Select the model
        await MainActor.run { modelManager.selectModel(targetModel) }
        await MainActor.run { appState.currentModel = targetModel }

        if autoLoad && targetModel.isLocal {
            await MainActor.run { appState.inferenceManager.loadModel(targetModel) }
        }

        let status = targetModel.isLocal ? "Local" : "Remote"
        let quantInfo = quantization != nil ? " (\(quantization!))" : ""
        return .result(
            value: "Switched to \(targetModel.name) [\(status)]\(quantInfo)",
            dialog: "Switched to \(targetModel.name)"
        )
    }
}

/// Intent to list available models
@available(iOS 16.0, *)
@preconcurrency
struct ListModelsIntent: AppIntent {
    static let title: LocalizedStringResource = "List JARVIS Models"
    static let description = IntentDescription("Show all available models with their status")

    public init() {}

    public func perform() async throws -> some IntentResult & ReturnsValue<String> & ShowsSnippetView {
        let models = await MainActor.run { ModelManager.shared.availableModels }
        let currentId = await MainActor.run { ModelManager.shared.selectedModel?.id }

        var output = "Available JARVIS Models:\n\n"
        for model in models {
            let isCurrent = model.id == currentId ? " ★ CURRENT" : ""
            let status = model.isLoaded ? "✓ Loaded" : (model.isLocal ? "○ Local" : "☁ Remote")
            let size = model.isLocal ? " · \(String(format: "%.1f", model.sizeMB)) MB" : ""
            let tools = model.supportsTools ? " · Tools" : ""
            output += "\(model.name)\(isCurrent)\n  \(status)\(size)\(tools)\n  ID: \(model.id)\n\n"
        }

        return .result(
            value: output,
            dialog: "Found \(models.count) models",
            view: ListModelsView(models: models, currentId: currentId)
        )
    }
}

/// View for listing models
@available(iOS 16.0, *)
struct ListModelsView: View {
    let models: [ModelInfo]
    let currentId: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Available Models")
                .font(.headline)

            ForEach(models) { model in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(model.name)
                                .font(.subheadline.weight(.medium))
                            if model.id == currentId {
                                Text("CURRENT")
                                    .font(.caption2.weight(.bold))
                                    .foregroundColor(.cyan)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.cyan.opacity(0.2))
                                    .cornerRadius(4)
                            }
                        }
                        Text(model.isLocal ? "Local GGUF" : "Remote")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    if model.isLoaded {
                        Circle()
                            .fill(Color.green)
                            .frame(width: 8, height: 8)
                    }
                }
                .padding(.vertical, 4)
                if model.id != models.last?.id {
                    Divider()
                }
            }
        }
        .padding()
    }
}
